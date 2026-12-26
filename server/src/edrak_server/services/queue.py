"""What waits for a phone. The only place where the server keeps the content of a message, and always encrypted.

An item goes out in the order in which it came, again after every break, until the phone says that it saved it. The
content of a message is deleted when that has happened and the engine is finished with it, whichever comes last.
"""

import json
import logging
import uuid
from datetime import datetime, timedelta
from typing import Literal

from cryptography.exceptions import InvalidTag
from sqlalchemy import delete, exists, func, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.logging import log
from edrak_server.services.keys import QueueKeys
from edrak_server.services.notes import NewNote
from edrak_server.services.ticks import Status, move

Kind = Literal["message", "decision", "call", "contact.gone"]


class Queue:
    def __init__(self, sessions: async_sessionmaker[AsyncSession], settings: Settings, keys: QueueKeys) -> None:
        self._sessions, self._keys = sessions, keys
        self._time = timedelta(days=settings.queue_days)

    def put(
        self,
        db: AsyncSession,
        recipient: uuid.UUID,
        kind: Kind,
        content: dict,
        now: datetime,
        event_id: uuid.UUID | None = None,
    ) -> uuid.UUID:
        """In the transaction of the caller. [content] is the item of Appendix C, but without its type, kind and id."""
        item_id = uuid.uuid4()
        key_id, payload = self._keys.close(json.dumps(content).encode(), _place(item_id, recipient, kind))
        db.add(
            m.QueueItem(
                item_id=item_id,
                recipient_account_id=recipient,
                event_id=event_id,
                kind=kind,
                payload=payload,
                key_id=key_id,
                created_at=now,
                expires_at=now + self._time,
            )
        )
        return item_id

    def note(self, note: NewNote, event_id: uuid.UUID, now: datetime) -> m.VoiceNote:
        """The sound waits as long as the item that tells of it."""
        return m.VoiceNote(
            note_id=note.note_id,
            event_id=event_id,
            file_ref=note.file_ref,
            duration_s=note.duration_s,
            sha256=note.sha256,
            expires_at=now + self._time,
        )

    def read(self, item: m.QueueItem) -> dict:
        """As the phone gets it."""
        place = _place(item.item_id, item.recipient_account_id, item.kind)
        content = json.loads(self._keys.open(item.key_id, item.payload, place))
        return {"type": "item", "kind": item.kind, "item_id": str(item.item_id)} | content

    async def waiting(
        self, me: uuid.UUID, without: set[uuid.UUID], most: int, now: datetime
    ) -> list[tuple[uuid.UUID, dict | None]]:
        """The next items for [me], oldest first. None instead of an item that cannot be opened.

        It asks for what is not on its way yet, and not for what comes after a certain position: of two messages that
        are written at the same moment, the one with the lower position can be stored a little later.
        """
        items = (
            select(m.QueueItem)
            .where(
                m.QueueItem.recipient_account_id == me,
                m.QueueItem.delivered_at.is_(None),
                m.QueueItem.expires_at > now,
                # Closed with a key that this server does not have. It may come back.
                m.QueueItem.key_id.in_(self._keys.known),
                m.QueueItem.item_id.not_in(without),
            )
            .order_by(m.QueueItem.position)
            .limit(most)
        )
        async with self._sessions() as db:
            return [(item.item_id, self._try(item)) for item in await db.scalars(items)]

    def _try(self, item: m.QueueItem) -> dict | None:
        try:
            return self.read(item)
        except InvalidTag as error:
            log("item_unreadable", level=logging.ERROR, error=error, account_id=item.recipient_account_id)
            return None

    async def saved(self, me: uuid.UUID, items: list[uuid.UUID], now: datetime) -> list[Status]:
        """The phone has them. Only its own, and a second time changes nothing. Gives back the ticks that changed."""
        mine = (m.QueueItem.item_id.in_(items), m.QueueItem.recipient_account_id == me)
        new = (*mine, m.QueueItem.delivered_at.is_(None))
        async with self._sessions.begin() as db:
            # In one order, so that two of these never wait for each other.
            await db.execute(select(m.QueueItem.item_id).where(*mine).order_by(m.QueueItem.position).with_for_update())
            furthest = await db.execute(
                select(m.Event.conversation_id, func.max(m.Event.seq))
                .join(m.QueueItem, m.QueueItem.event_id == m.Event.event_id)
                .where(*new, m.QueueItem.kind == "message")
                .group_by(m.Event.conversation_id)
                .order_by(m.Event.conversation_id)
            )
            ticks = [await move(db, me, chat, delivered=seq) for chat, seq in furthest.all()]
            await db.execute(update(m.QueueItem).where(*new).values(delivered_at=now))
            finished = exists().where(m.Event.event_id == m.QueueItem.event_id, m.Event.analysed_at.is_not(None))
            await db.execute(delete(m.QueueItem).where(*mine, or_(m.QueueItem.kind != "message", finished)))
            return [one for one in ticks if one is not None]

    async def forget_calls(self, db: AsyncSession, people: list[uuid.UUID], chats: list[uuid.UUID]) -> None:
        """What waits for [people] about calls in [chats]. Only the content says in which chat a call was."""
        waiting = select(m.QueueItem).where(m.QueueItem.kind == "call", m.QueueItem.recipient_account_id.in_(people))
        whose = {str(one) for one in chats}
        for item in list(await db.scalars(waiting)):
            if (content := self._try(item)) and content["conversation_id"] in whose:
                await db.delete(item)
        await db.flush()

    async def content(self, db: AsyncSession, event_id: uuid.UUID) -> dict | None:
        """The message itself, for the engine. None when it waits no more, or cannot be opened."""
        mine = (m.QueueItem.event_id == event_id, m.QueueItem.kind == "message")
        item = await db.scalar(select(m.QueueItem).where(*mine))
        return None if item is None else self._try(item)

    async def analysed(self, db: AsyncSession, event_id: uuid.UUID, now: datetime) -> None:
        """The engine is finished with this message. In the transaction in which its results are saved (rule L6).

        A voice note needs [Notes.analysed] too.
        """
        await db.execute(update(m.Event).where(m.Event.event_id == event_id).values(analysed_at=now))
        mine = (m.QueueItem.event_id == event_id, m.QueueItem.kind == "message")
        # Waits for a phone that says at this moment that it has the message. Otherwise neither of the two deletes it.
        await db.execute(select(m.QueueItem.item_id).where(*mine).with_for_update())
        await db.execute(delete(m.QueueItem).where(*mine, m.QueueItem.delivered_at.is_not(None)))

    async def forget_old(self, now: datetime) -> int:
        """What nobody fetched in time. Gives back how many."""
        async with self._sessions.begin() as db:
            gone = await db.execute(delete(m.QueueItem).where(m.QueueItem.expires_at <= now))
            return gone.rowcount


def _place(item_id: uuid.UUID, recipient: uuid.UUID, kind: str) -> bytes:
    """A row that is copied to another person does not open."""
    return item_id.bytes + recipient.bytes + kind.encode()
