"""How far each person got in a chat: what their phone saved, and what they read. The other person sees it as ticks.

Two numbers for each person and chat are stored, so the ticks are right also after a long break. They never go back.
"""

import uuid
from dataclasses import dataclass

from sqlalchemy import exists, func, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m


@dataclass(frozen=True)
class Status:
    """For the person [to]: how far the other one got."""

    to: uuid.UUID
    conversation_id: uuid.UUID
    delivered: int
    read: int

    def message(self) -> dict:
        return status(self.conversation_id, self.delivered, self.read)


def status(conversation_id: uuid.UUID, delivered: int, read: int) -> dict:
    return {
        "type": "status",
        "conversation_id": str(conversation_id),
        "delivered_up_to": delivered,
        "read_up_to": read,
    }


async def move(
    db: AsyncSession, me: uuid.UUID, conversation_id: uuid.UUID, *, delivered: int = 0, read: int = 0
) -> Status | None:
    """None when nothing changed, or when it is not a chat of [me]."""
    chat = await db.get(m.Conversation, conversation_id)
    if chat is None or me not in (chat.account_a_id, chat.account_b_id):
        return None
    # Nobody has read what was never written.
    read = min(read, chat.last_seq)
    delivered = max(delivered, read)
    mine = m.ConversationMember
    row = (
        await db.execute(
            update(mine)
            .where(
                mine.conversation_id == conversation_id,
                mine.account_id == me,
                or_(mine.delivered_seq < delivered, mine.read_seq < read),
            )
            .values(
                delivered_seq=func.greatest(mine.delivered_seq, delivered), read_seq=func.greatest(mine.read_seq, read)
            )
            .returning(mine.delivered_seq, mine.read_seq)
        )
    ).one_or_none()
    if row is None:
        return None
    other = chat.account_b_id if chat.account_a_id == me else chat.account_a_id
    return Status(other, conversation_id, row.delivered_seq, row.read_seq)


class Ticks:
    def __init__(self, sessions: async_sessionmaker[AsyncSession]) -> None:
        self._sessions = sessions

    async def read(self, me: uuid.UUID, conversation_id: uuid.UUID, up_to: int) -> Status | None:
        async with self._sessions.begin() as db:
            return await move(db, me, conversation_id, read=up_to)

    async def hears_typing(self, me: uuid.UUID, conversation_id: uuid.UUID) -> uuid.UUID | None:
        """Who may see that [me] writes. Nobody when one of the two blocked the other: then nothing arrives either."""
        chat = m.Conversation
        blocked = exists().where(
            or_(
                (m.Block.blocker_id == chat.account_a_id) & (m.Block.blocked_id == chat.account_b_id),
                (m.Block.blocker_id == chat.account_b_id) & (m.Block.blocked_id == chat.account_a_id),
            )
        )
        pair = select(chat.account_a_id, chat.account_b_id).where(
            chat.conversation_id == conversation_id, or_(chat.account_a_id == me, chat.account_b_id == me), ~blocked
        )
        async with self._sessions() as db:
            row = (await db.execute(pair)).one_or_none()
        if row is None:
            return None
        return row.account_b_id if row.account_a_id == me else row.account_a_id
