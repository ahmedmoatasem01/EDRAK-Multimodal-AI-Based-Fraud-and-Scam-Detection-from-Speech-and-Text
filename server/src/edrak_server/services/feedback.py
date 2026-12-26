"""What people tell us about a warning: seen, dismissed, already done, a false alarm, a missed scam, a block.

Only ids and the time are stored. Nothing learns from it by itself: every row is quarantined (contract I8).
"""

import logging
import uuid
from collections.abc import Callable
from datetime import datetime

from sqlalchemy import exists, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.logging import log
from edrak_server.worker import EngineBroken, Worker


class UnknownDecision(Exception):
    """This person never got such a decision, or it is deleted already."""


class Feedbacks:
    def __init__(
        self, sessions: async_sessionmaker[AsyncSession], worker: Worker | None, tell: Callable[[uuid.UUID], None]
    ) -> None:
        """[tell]: something new waits in the queue of this account."""
        self._sessions, self._worker, self._tell = sessions, worker, tell

    async def save(
        self,
        me: uuid.UUID,
        *,
        client_id: uuid.UUID,
        card_id: str,
        revision: int,
        slot_id: str | None,
        kind: str,
        at: datetime,
        now: datetime,
    ) -> None:
        """Once for each [client_id], because the phone sends it again until it hears that it is saved."""
        told = False
        async with self._sessions.begin() as db:
            row = await db.scalar(
                select(m.DecisionRow).where(
                    m.DecisionRow.card_id == card_id,
                    m.DecisionRow.revision == revision,
                    m.DecisionRow.viewer_account_id == me,
                )
            )
            # The ids come from the phone. Nothing is stored that is not an id of ours.
            if row is None or not await _knows(db, row.conversation_id, me, slot_id):
                raise UnknownDecision
            saved = await db.scalar(
                insert(m.Feedback)
                .values(
                    feedback_id=uuid.uuid4(),
                    client_id=client_id,
                    viewer_account_id=me,
                    card_id=card_id,
                    revision=revision,
                    slot_id=slot_id,
                    kind=kind,
                    at=at,
                )
                .on_conflict_do_nothing()
                .returning(m.Feedback.feedback_id)
            )
            if saved is None:
                return
            if kind == "displayed" and row.displayed_at is None:
                row.displayed_at = at
            if kind == "already_did_it" and self._worker is not None:
                try:
                    async with db.begin_nested():
                        told = await self._worker.already_did_it(db, row.conversation_id, me, slot_id, now)
                except EngineBroken as error:
                    # What the person said is saved. Their phone shows the steps of Help now by itself.
                    why, chat = error.__cause__, row.conversation_id
                    log("engine_broken", level=logging.ERROR, error=why, conversation_id=chat)
        if told:
            self._tell(me)


async def _knows(db: AsyncSession, conversation_id: uuid.UUID, me: uuid.UUID, slot_id: str | None) -> bool:
    if slot_id is None:
        return True
    mine = (m.Slot.conversation_id == conversation_id, m.Slot.viewer_account_id == me, m.Slot.slot_id == slot_id)
    return bool(await db.scalar(select(exists().where(*mine))))
