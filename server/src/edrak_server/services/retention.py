"""How long every table is kept (section 7 of the plan). Once an hour everything that is older goes.

Each step is a transaction of its own, so one that fails does not stop the others.
"""

import logging
from collections.abc import Awaitable, Callable
from datetime import datetime, timedelta

from sqlalchemy import CursorResult, and_, delete, exists, func, select, tuple_, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.logging import log
from edrak_server.services.notes import Notes
from edrak_server.services.queue import Queue

# What the engine found, and that something was said. Also requests after they closed, and reports after they closed.
KEPT = timedelta(days=90)
CODES_KEPT = timedelta(days=1)
SESSIONS_KEPT = timedelta(days=30)
# As long as the oldest backup, because the hash is only there to repeat a deletion (rule R9).
DELETED_KEPT = timedelta(days=30)
COMMANDS_KEPT = timedelta(days=365)

Step = Callable[[AsyncSession, datetime], Awaitable[int]]


class Retention:
    def __init__(self, sessions: async_sessionmaker[AsyncSession], queue: Queue, notes: Notes) -> None:
        self._sessions, self._queue, self._notes = sessions, queue, notes

    async def clean(self, now: datetime) -> None:
        async def in_database(step: Step) -> int:
            async with self._sessions.begin() as db:
                return await step(db, now)

        await _try("queue", lambda: self._queue.forget_old(now))
        await _try("notes", lambda: self._notes.clean(now))
        for name, step in STEPS.items():
            await _try(name, lambda step=step: in_database(step))


async def _try(name: str, work: Callable[[], Awaitable[int]]) -> None:
    try:
        if count := await work():
            log(f"{name}_cleaned", count=count)
    except Exception as error:
        # In an hour it is tried again.
        log(f"{name}_not_cleaned", level=logging.ERROR, error=error)


async def _codes(db: AsyncSession, now: datetime) -> int:
    return _count(await db.execute(delete(m.EmailCode).where(m.EmailCode.created_at <= now - CODES_KEPT)))


async def _invites(db: AsyncSession, now: datetime) -> int:
    """90 days after use. One that nobody used counts from its end."""
    since = func.coalesce(m.Invite.used_at, m.Invite.expires_at)
    return _count(await db.execute(delete(m.Invite).where(since <= now - KEPT)))


async def _sessions(db: AsyncSession, now: datetime) -> int:
    """One that was ended says for 30 days why. A phone that comes later hears "expired"."""
    over = func.coalesce(m.Session.revoked_at + SESSIONS_KEPT, m.Session.expires_at) <= now
    return _count(await db.execute(delete(m.Session).where(over)))


async def _devices(db: AsyncSession, _: datetime) -> int:
    """Only the active phone is kept. An old one stays as long as its last session, which says why it was signed out."""
    session = exists().where(m.Session.account_id == m.Device.account_id, m.Session.device_id == m.Device.device_id)
    return _count(await db.execute(delete(m.Device).where(~m.Device.active, ~session)))


async def _decisions(db: AsyncSession, now: datetime) -> int:
    """The numbers of the decisions of a chat never start again, because the phone keeps the one with the highest. So
    the last number stays when the decisions go."""
    old = m.DecisionRow.decided_at <= now - KEPT
    last = (
        select(
            m.DecisionRow.conversation_id,
            m.DecisionRow.viewer_account_id,
            func.max(m.DecisionRow.decision_seq).label("number"),
        )
        .where(old)
        .group_by(m.DecisionRow.conversation_id, m.DecisionRow.viewer_account_id)
        .subquery()
    )
    await db.execute(
        update(m.ConversationMember)
        .where(
            m.ConversationMember.conversation_id == last.c.conversation_id,
            m.ConversationMember.account_id == last.c.viewer_account_id,
            m.ConversationMember.decision_seq < last.c.number,
        )
        .values(decision_seq=last.c.number)
        .execution_options(synchronize_session=False)
    )
    return _count(await db.execute(delete(m.DecisionRow).where(old)))


async def _feedback(db: AsyncSession, _: datetime) -> int:
    """It goes with its decision. Its own time comes from the clock of the phone, which can be wrong."""
    decision = exists().where(
        m.DecisionRow.card_id == m.Feedback.card_id, m.DecisionRow.revision == m.Feedback.revision
    )
    return _count(await db.execute(delete(m.Feedback).where(~decision)))


async def _cards(db: AsyncSession, now: datetime) -> int:
    old = select(m.Card.card_id, m.Card.revision).where(m.Card.created_at <= now - KEPT)
    await db.execute(delete(m.S1Output).where(tuple_(m.S1Output.card_id, m.S1Output.revision).in_(old)))
    return _count(await db.execute(delete(m.Card).where(m.Card.created_at <= now - KEPT)))


async def _states(db: AsyncSession, now: datetime) -> int:
    """With the state its requests go as well: a new state counts them from the start."""
    gone = await db.execute(
        delete(m.EngineState)
        .where(m.EngineState.last_event_at <= now - KEPT)
        .returning(m.EngineState.conversation_id, m.EngineState.viewer_account_id)
    )
    whose = [tuple(one) for one in gone]
    if whose:
        await db.execute(delete(m.Slot).where(tuple_(m.Slot.conversation_id, m.Slot.viewer_account_id).in_(whose)))
    return len(whose)


async def _slots(db: AsyncSession, now: datetime) -> int:
    return _count(await db.execute(delete(m.Slot).where(m.Slot.closed_at <= now - KEPT)))


async def _reports(db: AsyncSession, now: datetime) -> int:
    return _count(await db.execute(delete(m.AccountReport).where(m.AccountReport.closed_at <= now - KEPT)))


async def _events(db: AsyncSession, now: datetime) -> int:
    """A report that is still open loses its event: of that message nothing is there any more."""
    old = m.Event.received_at <= now - KEPT
    needed = [exists().where(table.event_id == m.Event.event_id) for table in (m.QueueItem, m.VoiceNote, m.Card)]
    goes = and_(old, *(~one for one in needed))
    await db.execute(
        update(m.AccountReport)
        .where(m.AccountReport.event_id.in_(select(m.Event.event_id).where(goes)))
        .values(event_id=None)
        .execution_options(synchronize_session=False)
    )
    return _count(await db.execute(delete(m.Event).where(goes)))


async def _calls(db: AsyncSession, now: datetime) -> int:
    event = exists().where(m.Event.call_id == m.Call.call_id)
    return _count(await db.execute(delete(m.Call).where(m.Call.ended_at <= now - KEPT, ~event)))


async def _deleted(db: AsyncSession, now: datetime) -> int:
    return _count(await db.execute(delete(m.DeletedAccount).where(m.DeletedAccount.done_at <= now - DELETED_KEPT)))


async def _commands(db: AsyncSession, now: datetime) -> int:
    return _count(await db.execute(delete(m.AdminAction).where(m.AdminAction.at <= now - COMMANDS_KEPT)))


def _count(done: CursorResult) -> int:
    return done.rowcount


# In this order: what points to a row goes before that row.
STEPS: dict[str, Step] = {
    "codes": _codes,
    "invites": _invites,
    "sessions": _sessions,
    "devices": _devices,
    "decisions": _decisions,
    "feedback": _feedback,
    "cards": _cards,
    "states": _states,
    "slots": _slots,
    "reports": _reports,
    "events": _events,
    "calls": _calls,
    "deleted": _deleted,
    "commands": _commands,
}
