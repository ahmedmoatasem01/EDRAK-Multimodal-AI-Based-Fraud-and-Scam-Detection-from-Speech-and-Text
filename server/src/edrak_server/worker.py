"""The engine at work: it takes the messages of each chat one after the other, in their order.

What still has to be checked stands in the database (`events.analysed_at` is empty). So nothing is lost when the server
stops: when it starts again, it goes on with the oldest one (rule L6). A message is delivered without waiting for this.
"""

import asyncio
import logging
import uuid
from collections.abc import Awaitable, Callable, Sequence
from contextlib import suppress
from dataclasses import dataclass
from datetime import UTC, datetime

from edrak_ai.registry import Slots
from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.engine import phone_view
from edrak_server.engine.card_builder import Contact, Said
from edrak_server.engine.releases import put_into_use
from edrak_server.engine.session import Engine, Outcome, Person
from edrak_server.engine.state import VERSION, PersonState
from edrak_server.logging import log
from edrak_server.services.notes import Notes
from edrak_server.services.queue import Queue

# After an error, for example when the database is away.
_AGAIN_AFTER_S = 5


@dataclass(frozen=True)
class Done:
    """One event is finished: who gets a decision, and which sound files nobody needs any more."""

    told: Sequence[uuid.UUID]
    files: Sequence[str]


class Worker:
    def __init__(
        self,
        sessions: async_sessionmaker[AsyncSession],
        queue: Queue,
        notes: Notes,
        engine: Engine,
        slots: Slots,
        *,
        now: Callable[[], datetime],
        tell: Callable[[uuid.UUID], None],
        with_rules: bool = False,
    ) -> None:
        """[tell]: something new waits in the queue of this account. [with_rules]: only in development."""
        self._sessions, self._queue, self._notes = sessions, queue, notes
        self._engine, self._slots = engine, slots
        self._now, self._tell, self._with_rules = now, tell, with_rules
        self._release_id = ""
        self._ready = asyncio.Event()
        self._start: asyncio.Task[None] | None = None
        # One task for each chat in which something waits. True: something came while it worked.
        self._chats: dict[uuid.UUID, asyncio.Task[None]] = {}
        self._more: set[uuid.UUID] = set()

    # --- Start and end ---
    def start(self) -> None:
        self._start = asyncio.create_task(self._prepare())

    async def close(self) -> None:
        """Stops at once. What is not finished is done again after the next start."""
        tasks = [one for one in (self._start, *self._chats.values()) if one is not None]
        for one in tasks:
            one.cancel()
        for one in tasks:
            with suppress(asyncio.CancelledError):
                await one

    async def _prepare(self) -> None:
        async def work() -> None:
            self._release_id = await put_into_use(self._sessions, self._slots, self._now())
            async with self._sessions() as db:
                open_chats = select(m.Event.conversation_id).where(m.Event.analysed_at.is_(None)).distinct()
                waiting = list(await db.scalars(open_chats))
            self._ready.set()
            for chat in waiting:
                self.wake(chat)
            log("engine_ready", count=len(waiting))

        await _until_it_works(work)

    # --- One chat after the other, one event after the other ---
    def wake(self, conversation_id: uuid.UUID) -> None:
        """Something new in this chat is stored."""
        if conversation_id in self._chats:
            self._more.add(conversation_id)
            return
        self._chats[conversation_id] = asyncio.create_task(self._work_off(conversation_id))

    async def idle(self) -> None:
        """Until nothing waits any more. For tests."""
        await self._ready.wait()
        while self._chats:
            await asyncio.wait(list(self._chats.values()))

    async def _work_off(self, conversation_id: uuid.UUID) -> None:
        try:
            await self._ready.wait()
            while True:
                self._more.discard(conversation_id)
                await _until_it_works(lambda: self._all(conversation_id), conversation_id=conversation_id)
                if conversation_id not in self._more:
                    return
        finally:
            del self._chats[conversation_id]

    async def _all(self, conversation_id: uuid.UUID) -> None:
        while (done := await self._next(conversation_id)) is not None:
            for account_id in done.told:
                self._tell(account_id)
            await self._notes.remove(done.files)

    async def _next(self, conversation_id: uuid.UUID) -> Done | None:
        """The oldest event that is not checked yet, in one transaction (rule L6). None: there is none."""
        async with self._sessions.begin() as db:
            # Two servers for a moment, as when a new one starts, must not check the same event twice.
            await db.execute(select(func.pg_advisory_xact_lock(func.hashtextextended(str(conversation_id), 0))))
            event = await db.scalar(
                select(m.Event)
                .where(m.Event.conversation_id == conversation_id, m.Event.analysed_at.is_(None))
                .order_by(m.Event.seq)
                .limit(1)
            )
            if event is None:
                return None
            now = self._now()
            outcomes = await self._check(db, event, now)
            for outcome in outcomes:
                await self._save(db, event, outcome, now)
            await self._queue.analysed(db, event.event_id, now)
            files = await self._notes.analysed(db, event.event_id) if event.note_id else []
        return Done([one.viewer for one in outcomes], files)

    async def _check(self, db: AsyncSession, event: m.Event, now: datetime) -> list[Outcome]:
        chat = await db.get_one(m.Conversation, event.conversation_id)
        sender_id = event.sender_account_id
        other_id = chat.account_b_id if chat.account_a_id == sender_id else chat.account_a_id
        content = None if event.dropped else await self._queue.content(db, event.event_id)
        sender = await _person(db, event.conversation_id, sender_id, other_id)
        # Without content it is dropped, or the other person blocked the sender in the meantime. Then only the sender
        # gets a decision, as for any message of their own (rule R8).
        other = await _person(db, event.conversation_id, other_id, sender_id) if content else None
        said = Said(
            event_id=event.event_id,
            conversation_id=event.conversation_id,
            seq=event.seq,
            channel=event.channel,
            sender=sender_id,
            occurred_at=event.occurred_at,
            text=(content or {}).get("text", ""),
            note_id=event.note_id,
            part=1 if event.note_id else None,
        )
        # Not in this loop: a real model takes its time, and the other phones must not wait for it.
        _, outcomes = await asyncio.to_thread(self._engine.analyse, said, sender, other, now=now)
        return outcomes

    async def _save(self, db: AsyncSession, event: m.Event, one: Outcome, now: datetime) -> None:
        """Everything of one person: card, output, requests, decision, state, and the item for the phone."""
        key = {"card_id": one.card["card_id"], "revision": one.card["revision"]}
        whose = {"conversation_id": event.conversation_id, "viewer_account_id": one.viewer}
        db.add(m.Card(**key, **whose, event_id=event.event_id, body=one.card, places=one.places, created_at=now))
        # The tables have no relations in this program, so the order is given here.
        await db.flush()
        db.add(m.S1Output(**key, release_id=self._release_id, body=one.s1_output))
        db.add(
            m.DecisionRow(
                **key,
                **whose,
                decision_seq=one.decision_seq,
                decided_at=now,
                release_id=self._release_id,
                level=one.decision["level"],
                checked=one.decision["checked"],
                body=one.decision,
            )
        )
        await save_requests(db, whose, one)
        await save_state(db, whose, one.state, one.next_end_at, event.occurred_at)
        content = phone_view.item(one, event.event_id, now, with_rules=self._with_rules)
        self._queue.put(db, one.viewer, "decision", content, now, event.event_id)
        await db.flush()


async def save_requests(db: AsyncSession, whose: dict, one: Outcome) -> None:
    for slot in one.requests:
        closed = None if slot["status"] == "pending" else datetime.fromtimestamp(slot["status_at"], UTC)
        values = {
            "action": slot["action"],
            "object_type": slot["object_type"],
            "status": slot["status"],
            "level": slot["level"],
            "body": slot,
            "closed_at": closed,
        }
        new = insert(m.Slot).values(**whose, slot_id=slot["slot_id"], **values)
        same = ["conversation_id", "viewer_account_id", "slot_id"]
        await db.execute(new.on_conflict_do_update(index_elements=same, set_=values))


async def save_state(
    db: AsyncSession, whose: dict, state: PersonState, next_end_at: datetime | None, last_event_at: datetime | None
) -> None:
    values = {"state": state.to_json(), "version": VERSION, "next_end_at": next_end_at}
    if last_event_at is not None:
        values["last_event_at"] = last_event_at
    new = insert(m.EngineState).values(**whose, **values)
    await db.execute(new.on_conflict_do_update(index_elements=["conversation_id", "viewer_account_id"], set_=values))


async def _person(db: AsyncSession, conversation_id: uuid.UUID, me: uuid.UUID, other: uuid.UUID) -> Person:
    """What is stored for [me], and [other] as [me] knows them."""
    saved = await db.get(m.EngineState, (conversation_id, me))
    state = PersonState.from_json(saved.state, saved.version) if saved else PersonState()
    account = await db.get_one(m.AccountRow, other)
    known = await db.scalar(
        select(m.Contact).where(m.Contact.owner_account_id == me, m.Contact.contact_account_id == other)
    )
    names = select(m.Contact.saved_name).where(
        m.Contact.owner_account_id == me, m.Contact.contact_account_id != other, m.Contact.saved_name.is_not(None)
    )
    contact = Contact(
        display_name=account.display_name,
        verified_business=account.verified_business,
        official_domains=tuple(account.official_domains),
        saved_name=known.saved_name if known else None,
        first_message_at=known.first_message_at if known else None,
        other_saved_names=tuple(await db.scalars(names)),
    )
    return Person(me, state, contact)


async def _until_it_works(work: Callable[[], Awaitable[None]], **ids: uuid.UUID) -> None:
    while True:
        try:
            await work()
            return
        except Exception as error:
            log("engine_failed", level=logging.ERROR, error=error, **ids)
            await asyncio.sleep(_AGAIN_AFTER_S)
