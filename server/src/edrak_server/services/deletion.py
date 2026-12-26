"""Deleting an account (rule R9). Step 1, closing it, happens at once in [Profiles] and [Team]. This is the rest: once
an hour everything of the closed accounts goes, each account in one transaction.

A table that is forgotten here stops the deletion with an error, because no row goes away by itself with an account.
"""

import logging
import uuid
from collections.abc import Awaitable, Callable
from datetime import datetime

from sqlalchemy import delete, or_, select, tuple_
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.logging import log
from edrak_server.services import crypto
from edrak_server.services.notes import Notes
from edrak_server.services.queue import Queue
from edrak_server.worker import alone_in


class Deletion:
    def __init__(
        self,
        sessions: async_sessionmaker[AsyncSession],
        settings: Settings,
        queue: Queue,
        notes: Notes,
        end_calls: Callable[[uuid.UUID], Awaitable[None]],
        tell: Callable[[uuid.UUID], None],
    ) -> None:
        """[tell]: something new waits in the queue of this account."""
        self._sessions, self._settings = sessions, settings
        self._queue, self._notes = queue, notes
        self._end_calls, self._tell = end_calls, tell

    async def run(self, now: datetime) -> None:
        """Every account that was closed for ever. One that fails is tried again in an hour, and the others go on."""
        try:
            async with self._sessions() as db:
                closed = select(m.AccountRow.account_id).where(m.AccountRow.status == "deleting")
                accounts = list(await db.scalars(closed))
        except Exception as error:
            log("accounts_not_deleted", level=logging.ERROR, error=error)
            return
        done = 0
        for account_id in accounts:
            try:
                await self._delete(account_id, now)
                done += 1
            except Exception as error:
                log("account_not_deleted", level=logging.ERROR, error=error, account_id=account_id)
        if done:
            log("accounts_deleted", count=done)

    async def _delete(self, account_id: uuid.UUID, now: datetime) -> None:
        await self._end_calls(account_id)
        async with self._sessions.begin() as db:
            found = await self._everything_of(db, account_id)
            if found is None:
                return
            files, others = found
            hashed = account_hash(self._settings, account_id)
            await db.execute(insert(m.DeletedAccount).values(account_hash=hashed, done_at=now).on_conflict_do_nothing())
            for other in others:
                self._queue.put(db, other, "contact.gone", {"account_id": str(account_id)}, now)
        # A file whose row is gone is found by the next cleaning if this does not work.
        await self._notes.remove(files)
        for other in others:
            self._tell(other)

    async def _everything_of(self, db: AsyncSession, me: uuid.UUID) -> tuple[list[str], list[uuid.UUID]] | None:
        """In the order of rule R9. Gives back the files of voice notes, and whose phones should hear of it."""
        mine = or_(m.Conversation.account_a_id == me, m.Conversation.account_b_id == me)
        chats = list(
            await db.scalars(
                select(m.Conversation.conversation_id).where(mine).order_by(m.Conversation.conversation_id)
            )
        )
        for chat in chats:
            # The engine may be at work in it.
            await alone_in(db, chat)
        await db.execute(select(m.Conversation.conversation_id).where(mine).with_for_update())
        # The account last, as everybody else does. Otherwise this and the engine could wait for each other for ever.
        account = await db.scalar(select(m.AccountRow).where(m.AccountRow.account_id == me).with_for_update())
        if account is None or account.status != "deleting":
            return None

        others = await _who_knows(db, me, chats)

        of_chats = select(m.DecisionRow.card_id).where(m.DecisionRow.conversation_id.in_(chats))
        await db.execute(
            delete(m.Feedback).where(or_(m.Feedback.viewer_account_id == me, m.Feedback.card_id.in_(of_chats)))
        )
        await db.execute(delete(m.DecisionRow).where(m.DecisionRow.conversation_id.in_(chats)))
        cards = select(m.Card.card_id, m.Card.revision).where(m.Card.conversation_id.in_(chats))
        await db.execute(delete(m.S1Output).where(tuple_(m.S1Output.card_id, m.S1Output.revision).in_(cards)))
        for table in (m.Slot, m.Card, m.EngineState):
            await db.execute(delete(table).where(table.conversation_id.in_(chats)))

        events = select(m.Event.event_id).where(m.Event.conversation_id.in_(chats))
        waits = or_(m.QueueItem.recipient_account_id == me, m.QueueItem.event_id.in_(events))
        await db.execute(delete(m.QueueItem).where(waits))
        await self._queue.forget_calls(db, others, chats)
        files = list(
            await db.scalars(
                delete(m.VoiceNote).where(m.VoiceNote.event_id.in_(events)).returning(m.VoiceNote.file_ref)
            )
        )
        reports = or_(
            m.AccountReport.reporter_id == me,
            m.AccountReport.reported_id == me,
            m.AccountReport.conversation_id.in_(chats),
        )
        await db.execute(delete(m.AccountReport).where(reports))
        await db.execute(delete(m.Event).where(m.Event.conversation_id.in_(chats)))
        await db.execute(delete(m.Call).where(m.Call.conversation_id.in_(chats)))
        actions = or_(m.SandboxAction.account_id == me, m.SandboxAction.conversation_id.in_(chats))
        await db.execute(delete(m.SandboxAction).where(actions))
        await db.execute(delete(m.ConversationMember).where(m.ConversationMember.conversation_id.in_(chats)))
        await db.execute(delete(m.Conversation).where(m.Conversation.conversation_id.in_(chats)))

        for table, one, other in (
            (m.Contact, m.Contact.owner_account_id, m.Contact.contact_account_id),
            (m.Block, m.Block.blocker_id, m.Block.blocked_id),
        ):
            await db.execute(delete(table).where(or_(one == me, other == me)))
        await db.execute(delete(m.Session).where(m.Session.account_id == me))
        await db.execute(delete(m.Device).where(m.Device.account_id == me))
        await db.execute(delete(m.Invite).where(m.Invite.used_by == me))
        await db.execute(delete(m.EmailCode).where(m.EmailCode.email == account.email))
        await db.execute(delete(m.AccountRow).where(m.AccountRow.account_id == me))
        return files, others


def account_hash(settings: Settings, account_id: uuid.UUID) -> bytes:
    """The only thing that stays of an account, for 30 days."""
    return crypto.keyed_hash(settings.hash_key, "account", str(account_id))


async def _who_knows(db: AsyncSession, me: uuid.UUID, chats: list[uuid.UUID]) -> list[uuid.UUID]:
    """Everybody who has this person in their list or a chat with them."""
    lists = select(m.Contact.owner_account_id).where(m.Contact.contact_account_id == me)
    members = select(m.ConversationMember.account_id).where(m.ConversationMember.conversation_id.in_(chats))
    here = m.AccountRow.status != "deleting"
    either = or_(m.AccountRow.account_id.in_(lists), m.AccountRow.account_id.in_(members))
    return list(await db.scalars(select(m.AccountRow.account_id).where(here, either, m.AccountRow.account_id != me)))
