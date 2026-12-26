"""Reports about a person, and about a scam message that was never checked (task 8.5).

Only ids and a reason from a fixed list are kept, no word of the chat. The team reads them with its command `reports`.
"""

import uuid
from datetime import datetime

from sqlalchemy import exists, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.errors import ApiError
from edrak_server.logging import log


class Reports:
    def __init__(self, sessions: async_sessionmaker[AsyncSession]) -> None:
        self._sessions = sessions

    async def person(
        self, me: uuid.UUID, client_id: uuid.UUID, other: uuid.UUID, reason: str, now: datetime
    ) -> uuid.UUID:
        """Only somebody among the people of [me]. For everybody else the answer is as if there were no such account."""
        async with self._sessions.begin() as db:
            mine = exists().where(m.Contact.owner_account_id == me, m.Contact.contact_account_id == other)
            if not await db.scalar(select(mine)):
                raise ApiError(404, "not_found")
            return await _save(db, me, client_id, now, reported_id=other, kind="person", reason=reason)

    async def missed_scam(
        self, me: uuid.UUID, client_id: uuid.UUID, chat: uuid.UUID, event_id: uuid.UUID, now: datetime
    ) -> uuid.UUID:
        """Only a message that somebody else sent to [me]."""
        async with self._sessions.begin() as db:
            sender = await db.scalar(
                select(m.Event.sender_account_id)
                .join(m.ConversationMember, m.ConversationMember.conversation_id == m.Event.conversation_id)
                .where(
                    m.Event.event_id == event_id,
                    m.Event.conversation_id == chat,
                    m.ConversationMember.account_id == me,
                    m.Event.sender_account_id != me,
                )
            )
            if sender is None:
                raise ApiError(404, "not_found")
            about = {"reported_id": sender, "conversation_id": chat, "event_id": event_id}
            return await _save(db, me, client_id, now, kind="missed_scam", reason="scam", **about)


async def _save(db: AsyncSession, me: uuid.UUID, client_id: uuid.UUID, now: datetime, **what: object) -> uuid.UUID:
    """Once for each [client_id], because a phone without an answer sends it again."""
    row = insert(m.AccountReport).values(report_id=uuid.uuid4(), client_id=client_id, reporter_id=me, at=now, **what)
    saved = await db.scalar(row.on_conflict_do_nothing().returning(m.AccountReport.report_id))
    if saved is not None:
        log("report_saved", report_id=saved)
        return saved
    before = (m.AccountReport.reporter_id == me, m.AccountReport.client_id == client_id)
    return (await db.scalars(select(m.AccountReport.report_id).where(*before))).one()
