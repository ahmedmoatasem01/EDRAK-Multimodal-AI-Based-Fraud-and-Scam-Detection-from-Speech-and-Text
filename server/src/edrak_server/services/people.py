"""The people that somebody knows: search, contacts, blocks and the chat of two people.

Whoever is blocked must not find out (rule R8). So for them the person who blocked them cannot be found any more, with
the same answer as for an address without an account. If the two know each other already, nothing changes for them.
"""

import uuid
from datetime import datetime

from sqlalchemy import ColumnElement, Row, Select, and_, delete, exists, or_, select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker
from sqlalchemy.orm import aliased

from edrak_server.db import models as m
from edrak_server.errors import ApiError
from edrak_server.services.tokens import Who

# A fixed number, so that the same tap that is sent twice becomes one row.
_BLOCKED_FROM_WARNING = uuid.UUID("6f2f0c9e-6f0b-4f0e-9d55-6b8a2f4d6a11")


def _not_found() -> ApiError:
    return ApiError(404, "not_found")


class People:
    def __init__(self, sessions: async_sessionmaker[AsyncSession]) -> None:
        self._sessions = sessions

    async def find(self, me: Who, email: str) -> dict:
        async with self._sessions() as db:
            found = await db.scalar(_open_to(me).where(m.AccountRow.email == email))
            if found is None:
                raise _not_found()
            return {
                "account_id": found.account_id,
                "display_name": found.display_name,
                "verified_business": found.verified_business,
            }

    async def contacts(self, me: Who) -> list[dict]:
        async with self._sessions() as db:
            return [_shown(row) for row in await db.execute(_contacts_of(me).order_by(m.AccountRow.account_id))]

    async def save(self, me: Who, other: uuid.UUID, name: str) -> dict:
        async with self._sessions.begin() as db:
            await self._know(db, me, other)
            return await self._rename(db, me, other, name)

    async def rename(self, me: Who, other: uuid.UUID, name: str) -> dict:
        async with self._sessions.begin() as db:
            return await self._rename(db, me, other, name)

    async def remove(self, me: Who, other: uuid.UUID) -> dict:
        """The person is no longer saved. The chat stays, and so does a block."""
        async with self._sessions.begin() as db:
            return await self._rename(db, me, other, None)

    async def _rename(self, db: AsyncSession, me: Who, other: uuid.UUID, name: str | None) -> dict:
        await db.execute(
            update(m.Contact)
            .where(m.Contact.owner_account_id == me.account_id, m.Contact.contact_account_id == other)
            .values(saved_name=name)
        )
        row = (await db.execute(_contacts_of(me).where(m.AccountRow.account_id == other))).one_or_none()
        if row is None:
            raise _not_found()
        return _shown(row)

    async def block(self, me: Who, other: uuid.UUID, card: tuple[str, int] | None, now: datetime) -> list[str]:
        """Gives back the files of voice notes that nobody gets any more."""
        async with self._sessions.begin() as db:
            await self._know(db, me, other)
            await db.execute(
                insert(m.Block)
                .values(blocker_id=me.account_id, blocked_id=other, created_at=now)
                .on_conflict_do_nothing()
            )
            files = await _drop_what_waits(db, me, other)
            if card is not None:
                await _remember_the_warning(db, me, other, card, now)
            return files

    async def unblock(self, me: Who, other: uuid.UUID) -> None:
        async with self._sessions.begin() as db:
            await db.execute(delete(m.Block).where(m.Block.blocker_id == me.account_id, m.Block.blocked_id == other))

    async def conversations(self, me: Who) -> list[dict]:
        async with self._sessions() as db:
            return [dict(row) for row in (await db.execute(_chats_of(me))).mappings()]

    async def is_in(self, me: Who, conversation_id: uuid.UUID) -> None:
        """Raises an [ApiError] for a chat that is not one of [me]."""
        mine = exists().where(
            m.ConversationMember.conversation_id == conversation_id, m.ConversationMember.account_id == me.account_id
        )
        async with self._sessions() as db:
            if not await db.scalar(select(mine)):
                raise _not_found()

    async def open_conversation(self, me: Who, other: uuid.UUID, now: datetime) -> dict:
        async with self._sessions.begin() as db:
            await self._know(db, me, other)
            first, second = sorted((me.account_id, other))
            new = uuid.uuid4()
            made = await db.scalar(
                insert(m.Conversation)
                .values(conversation_id=new, account_a_id=first, account_b_id=second, created_at=now)
                .on_conflict_do_nothing(index_elements=["account_a_id", "account_b_id"])
                .returning(m.Conversation.conversation_id)
            )
            if made is not None:
                db.add_all(m.ConversationMember(conversation_id=new, account_id=one) for one in (first, second))
                await db.flush()
            chat = _chats_of(me).where(m.AccountRow.account_id == other)
            return dict((await db.execute(chat)).mappings().one())

    async def _know(self, db: AsyncSession, me: Who, other: uuid.UUID) -> None:
        """Makes sure that [other] is among the people of [me]. Somebody who may not be found is not added."""
        mine = select(m.Contact.contact_id).where(
            m.Contact.owner_account_id == me.account_id, m.Contact.contact_account_id == other
        )
        if await db.scalar(mine) is not None:
            return
        if await db.scalar(_open_to(me).where(m.AccountRow.account_id == other)) is None:
            raise _not_found()
        await db.execute(
            insert(m.Contact)
            .values(contact_id=uuid.uuid4(), owner_account_id=me.account_id, contact_account_id=other)
            .on_conflict_do_nothing()
        )


def _open_to(me: Who) -> Select[tuple[m.AccountRow]]:
    """The accounts that [me] may find. One query for every reason, so the time tells nothing either."""
    return select(m.AccountRow).where(
        m.AccountRow.account_id != me.account_id,
        m.AccountRow.status == "active",
        m.AccountRow.consent_at.is_not(None),
        m.AccountRow.display_name != "",
        ~exists().where(m.Block.blocker_id == m.AccountRow.account_id, m.Block.blocked_id == me.account_id),
    )


def _chat_with(me: Who) -> ColumnElement[bool]:
    """The condition for the conversation of [me] and the account of the row."""
    chat, other = m.Conversation, m.AccountRow.account_id
    return or_(
        and_(chat.account_a_id == me.account_id, chat.account_b_id == other),
        and_(chat.account_b_id == me.account_id, chat.account_a_id == other),
    )


def _contacts_of(me: Who) -> Select:
    blocked = exists().where(m.Block.blocker_id == me.account_id, m.Block.blocked_id == m.AccountRow.account_id)
    return (
        select(m.AccountRow, m.Contact.saved_name, m.Conversation.conversation_id, blocked.label("blocked"))
        .join(m.Contact, m.Contact.contact_account_id == m.AccountRow.account_id)
        .outerjoin(m.Conversation, _chat_with(me))
        .where(m.Contact.owner_account_id == me.account_id)
    )


def _chats_of(me: Who) -> Select:
    """How far the other person got. A chat that somebody else only opened, without writing, is not in the list."""
    theirs = aliased(m.ConversationMember)
    return (
        select(
            m.Conversation.conversation_id,
            m.AccountRow.account_id,
            theirs.delivered_seq.label("delivered_up_to"),
            theirs.read_seq.label("read_up_to"),
        )
        .select_from(m.Contact)
        .join(m.AccountRow, m.AccountRow.account_id == m.Contact.contact_account_id)
        .join(m.Conversation, _chat_with(me))
        .join(
            theirs,
            and_(
                theirs.conversation_id == m.Conversation.conversation_id, theirs.account_id == m.AccountRow.account_id
            ),
        )
        .where(m.Contact.owner_account_id == me.account_id)
        .order_by(m.Conversation.created_at)
    )


async def _drop_what_waits(db: AsyncSession, me: Who, blocked: uuid.UUID) -> list[str]:
    """Rule R8. Whoever sends in this moment waits for the lock, and then finds the block."""
    first, second = sorted((me.account_id, blocked))
    pair = (m.Conversation.account_a_id == first, m.Conversation.account_b_id == second)
    await db.execute(select(m.Conversation.conversation_id).where(*pair).with_for_update())
    chat = select(m.Conversation.conversation_id).where(*pair)
    theirs = select(m.Event.event_id).where(m.Event.sender_account_id == blocked, m.Event.conversation_id.in_(chat))
    await db.execute(
        delete(m.QueueItem).where(
            m.QueueItem.recipient_account_id == me.account_id,
            m.QueueItem.kind == "message",
            m.QueueItem.event_id.in_(theirs),
        )
    )
    notes = delete(m.VoiceNote).where(m.VoiceNote.event_id.in_(theirs))
    return list(await db.scalars(notes.returning(m.VoiceNote.file_ref)))


async def _remember_the_warning(
    db: AsyncSession, me: Who, other: uuid.UUID, card: tuple[str, int], now: datetime
) -> None:
    """Rule R8: the block came from a warning. Only from a warning that this person got about that chat."""
    card_id, revision = card
    row = await db.scalar(
        select(m.DecisionRow.card_id)
        .join(m.Conversation, m.Conversation.conversation_id == m.DecisionRow.conversation_id)
        .where(
            m.DecisionRow.card_id == card_id,
            m.DecisionRow.revision == revision,
            m.DecisionRow.viewer_account_id == me.account_id,
            or_(m.Conversation.account_a_id == other, m.Conversation.account_b_id == other),
        )
    )
    if row is None:
        return
    await db.execute(
        insert(m.Feedback)
        .values(
            feedback_id=uuid.uuid4(),
            client_id=uuid.uuid5(_BLOCKED_FROM_WARNING, f"{card_id}:{revision}"),
            viewer_account_id=me.account_id,
            card_id=card_id,
            revision=revision,
            kind="block_contact",
            at=now,
        )
        .on_conflict_do_nothing()
    )


def _shown(row: Row) -> dict:
    account: m.AccountRow = row.AccountRow
    return {
        "account_id": account.account_id,
        "display_name": account.display_name,
        "saved_name": row.saved_name,
        "verified_business": account.verified_business,
        "official_domains": account.official_domains if account.verified_business else [],
        "blocked": row.blocked,
        "conversation_id": row.conversation_id,
    }
