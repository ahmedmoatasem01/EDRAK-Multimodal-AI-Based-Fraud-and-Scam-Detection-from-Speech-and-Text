"""Sending a message. The table `events` says that something was said, and only the queue says what."""

import uuid
from dataclasses import dataclass
from datetime import datetime
from typing import Literal

from sqlalchemy import exists, func, or_, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.services.notes import NewNote
from edrak_server.services.queue import Queue
from edrak_server.services.tokens import Who

MAX_LETTERS = 4000

RejectCode = Literal["too_long", "not_your_chat", "account_gone", "suspended", "slow_down", "bad_request"]


class Refused(Exception):
    """This message will not go out, also not when it is sent again."""

    def __init__(self, code: RejectCode) -> None:
        super().__init__(code)
        self.code = code


@dataclass(frozen=True)
class Accepted:
    event_id: uuid.UUID
    seq: int
    at: datetime
    # Whose phone gets it now. Nobody, when it was sent before or when it is dropped.
    to: uuid.UUID | None = None
    note_id: uuid.UUID | None = None


class Messages:
    def __init__(self, sessions: async_sessionmaker[AsyncSession], queue: Queue, *, checked: bool) -> None:
        """[checked]: an engine looks at every message and calls [Queue.analysed]. Without it nothing waits for that."""
        self._sessions = sessions
        self._queue = queue
        self._checked = checked

    async def send(
        self, me: Who, client_id: uuid.UUID, conversation_id: uuid.UUID, text: str, now: datetime
    ) -> Accepted:
        """The same [client_id] again gives the same answer and creates nothing. Raises [Refused]."""
        return await self._send(me, client_id, conversation_id, {"text": text}, None, now)

    async def send_note(
        self, me: Who, client_id: uuid.UUID, conversation_id: uuid.UUID, note: NewNote, now: datetime
    ) -> Accepted:
        """The same for a voice note. Its file is only needed when the answer says whose phone gets it."""
        said = {"note": {"note_id": str(note.note_id), "duration_s": note.duration_s}}
        return await self._send(me, client_id, conversation_id, said, note, now)

    async def _send(
        self,
        me: Who,
        client_id: uuid.UUID,
        conversation_id: uuid.UUID,
        said: dict,
        note: NewNote | None,
        now: datetime,
    ) -> Accepted:
        channel = "voice_note" if note else "chat"
        async with self._sessions.begin() as db:
            # Whoever writes in the same chat waits here. So the numbers have no gaps, and the queue has their order.
            chat = await db.scalar(
                select(m.Conversation)
                .where(
                    m.Conversation.conversation_id == conversation_id,
                    or_(m.Conversation.account_a_id == me.account_id, m.Conversation.account_b_id == me.account_id),
                )
                .with_for_update()
            )
            before = await db.scalar(
                select(m.Event).where(
                    m.Event.sender_account_id == me.account_id, m.Event.client_id == client_id, m.Event.part.is_(None)
                )
            )
            if before is not None:
                if (before.note_id is None) != (note is None):
                    raise Refused("bad_request")
                return Accepted(before.event_id, before.seq, before.occurred_at, note_id=before.note_id)
            if chat is None:
                raise Refused("not_your_chat")
            other = chat.account_b_id if chat.account_a_id == me.account_id else chat.account_a_id
            _check(await _states(db, me.account_id, other), me.account_id, other)

            blocked = bool(
                await db.scalar(
                    select(exists().where(m.Block.blocker_id == other, m.Block.blocked_id == me.account_id))
                )
            )
            chat.last_seq += 1
            event = m.Event(
                event_id=uuid.uuid4(),
                conversation_id=conversation_id,
                seq=chat.last_seq,
                channel=channel,
                sender_account_id=me.account_id,
                client_id=client_id,
                note_id=note.note_id if note else None,
                occurred_at=now,
                received_at=now,
                analysed_at=None if self._checked else now,
                dropped=blocked,
            )
            db.add(event)
            await db.flush()
            await _know(db, me.account_id, other, now)
            if not blocked:
                await _know(db, other, me.account_id, now)
                content = {
                    "event_id": str(event.event_id),
                    "conversation_id": str(conversation_id),
                    "seq": event.seq,
                    "from": str(me.account_id),
                    "channel": channel,
                    **said,
                    "sent_at": now.timestamp(),
                }
                self._queue.put(db, other, "message", content, now, event.event_id)
                if note is not None:
                    db.add(self._queue.note(note, event.event_id, now))
            return Accepted(event.event_id, event.seq, now, None if blocked else other, event.note_id)


def plain_text(text: str) -> str:
    """Raises [Refused] for something that is no message."""
    if len(text) > MAX_LETTERS:
        raise Refused("too_long")
    try:
        # Half of an emoji is no letter, and no phone could show it.
        text.encode()
    except UnicodeEncodeError as error:
        raise Refused("bad_request") from error
    if not text.strip():
        raise Refused("bad_request")
    return text


async def _states(db: AsyncSession, *accounts: uuid.UUID) -> dict[uuid.UUID, str]:
    rows = await db.execute(
        select(m.AccountRow.account_id, m.AccountRow.status).where(m.AccountRow.account_id.in_(accounts))
    )
    return {account_id: status for account_id, status in rows}


def _check(states: dict[uuid.UUID, str], me: uuid.UUID, other: uuid.UUID) -> None:
    # The commands of the team are another program, so a live connection can be a little behind.
    if states.get(me) != "active":
        raise Refused("suspended")
    # Whoever is suspended gets it later: a suspension can be a mistake.
    if states.get(other) not in ("active", "suspended"):
        raise Refused("account_gone")


async def _know(db: AsyncSession, owner: uuid.UUID, other: uuid.UUID, now: datetime) -> None:
    """From the first message on they are in each other's list, not saved. It also says since when they write."""
    new = insert(m.Contact).values(
        contact_id=uuid.uuid4(), owner_account_id=owner, contact_account_id=other, first_message_at=now
    )
    await db.execute(
        new.on_conflict_do_update(
            index_elements=["owner_account_id", "contact_account_id"],
            set_={"first_message_at": func.coalesce(m.Contact.first_message_at, new.excluded.first_message_at)},
        )
    )
