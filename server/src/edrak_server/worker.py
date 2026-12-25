"""The engine at work: it takes the messages of each chat one after the other, in their order.

What still has to be checked stands in the database (`events.analysed_at` is empty). So nothing is lost when the server
stops: when it starts again, it goes on with the oldest one (rule L6). A message is delivered without waiting for this.
"""

import asyncio
import logging
import uuid
from collections.abc import Awaitable, Callable, Sequence
from contextlib import suppress
from dataclasses import dataclass, replace
from datetime import UTC, datetime, timedelta
from typing import Any

from edrak_ai.interfaces import Transcript
from edrak_ai.registry import Slots
from sqlalchemy import Select, func, select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import DataError, IntegrityError, SQLAlchemyError
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.engine import phone_view
from edrak_server.engine.card_builder import Contact, Said
from edrak_server.engine.reference.edrak_floor import RECENT_LINK_S
from edrak_server.engine.releases import put_into_use
from edrak_server.engine.session import Engine, Outcome, Person
from edrak_server.engine.state import VERSION, PersonState, UnknownState
from edrak_server.logging import log
from edrak_server.services.notes import Notes
from edrak_server.services.queue import Queue
from edrak_server.services.sites import Facts, Question, Sites

# After an error, for example when the database is away.
_AGAIN_AFTER_S = 5
# How often it looks whether something ended by itself. The shortest time in the rules is 48 hours.
_LOOK_EVERY_S = 30


# A model that takes longer than this counts as broken.
_ENGINE_S = 20
# So many messages that broke the engine, one after the other, mean that it does not work at all.
_BROKEN = 3
# When the engine could not end something, it tries again after this.
_NOT_AT_ONCE = timedelta(hours=1)


class EngineBroken(Exception):
    """The engine failed, not the database."""


# The note, its event and its sound. None: nobody heard it.
Hear = Callable[[uuid.UUID, uuid.UUID, bytes], Awaitable[Sequence[Transcript] | None]]


@dataclass(frozen=True)
class News:
    """A new decision waits in the queue of this person. [loud]: it is a warning with a sound."""

    account_id: uuid.UUID
    conversation_id: uuid.UUID
    event_id: uuid.UUID
    loud: bool


@dataclass(frozen=True)
class Done:
    """One event is finished: who gets a decision, and which sound files nobody needs any more."""

    told: Sequence[News]
    files: Sequence[str]
    # What others may know about its links.
    questions: Sequence[Question] = ()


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
        hear: Hear,
        sites: Sites,
        tell: Callable[[News], None],
        changed: Callable[[], None] = lambda: None,
        with_rules: bool = False,
    ) -> None:
        """[hear] gives the words of a voice note. [sites] knows more about links, a little later. [changed]: see
        [works]. [with_rules]: only in development."""
        self._sessions, self._queue, self._notes = sessions, queue, notes
        self._engine, self._slots = engine, slots
        self._hear, self._sites = hear, sites
        self._now, self._tell, self._with_rules = now, tell, with_rules
        self._changed = changed
        self._broken = 0
        self._release_id = ""
        self._ready = asyncio.Event()
        self._always: list[asyncio.Task[None]] = []
        # One task for each chat in which something waits. True: something came while it worked.
        self._chats: dict[uuid.UUID, asyncio.Task[None]] = {}
        self._more: set[uuid.UUID] = set()
        self._asking: set[asyncio.Task[None]] = set()

    @property
    def works(self) -> bool:
        """Messages are really checked now (rule R10)."""
        return self._ready.is_set() and self._broken < _BROKEN

    def _count(self, broken: int) -> None:
        before, self._broken = self.works, broken
        if self.works != before:
            self._changed()

    # --- Start and end ---
    def start(self) -> None:
        self._always = [asyncio.create_task(one) for one in (self._prepare(), self._watch_the_time())]

    async def close(self) -> None:
        """Stops at once. What is not finished is done again after the next start."""
        tasks = [*self._always, *self._chats.values(), *self._asking]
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
                unknown = await _not_looked_up(db, self._now()) if self._sites.asks else []
            self._ready.set()
            self._changed()
            for chat in waiting:
                self.wake(chat)
            for event_id, chat, questions in unknown:
                self._look_up(event_id, chat, questions)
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
        while working := [*self._chats.values(), *self._asking]:
            await asyncio.wait(working)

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
        while (oldest := await self._oldest(conversation_id)) is not None:
            # A sound is heard before the transaction, because that takes long.
            heard = None if oldest.note_id is None else await self._listen(oldest)
            done = await self._next(oldest, heard)
            for one in done.told:
                self._tell(one)
            await self._notes.remove(done.files)
            self._look_up(oldest.event_id, conversation_id, done.questions)
        for one in await self._end(conversation_id):
            self._tell(one)

    async def _oldest(self, conversation_id: uuid.UUID) -> m.Event | None:
        """The oldest event that is not checked yet."""
        async with self._sessions() as db:
            return await db.scalar(_oldest_of(conversation_id))

    async def _listen(self, event: m.Event) -> Sequence[Transcript] | None:
        """The words of a voice note, part by part. None: nobody heard it."""
        if event.dropped or event.note_id is None:
            return None
        sound = await self._notes.for_the_engine(event.event_id)
        return None if sound is None else await self._hear(event.note_id, event.event_id, sound)

    async def _next(self, oldest: m.Event, heard: Sequence[Transcript] | None) -> Done:
        """Checks this event and saves everything about it in one transaction (rule L6). When the engine fails, the
        decision says that this message is not checked."""
        try:
            done = await self._try(oldest, heard)
            self._count(broken=0)
            return done
        except Exception as error:
            if _comes_back(error):
                raise
            log("engine_broken", level=logging.ERROR, error=error.__cause__ or error, event_id=oldest.event_id)
            self._count(broken=self._broken + 1)
            return await self._try(oldest, None, broken=True)

    async def _try(self, oldest: m.Event, heard: Sequence[Transcript] | None, *, broken: bool = False) -> Done:
        conversation_id = oldest.conversation_id
        async with self._sessions.begin() as db:
            await _alone(db, conversation_id)
            event = await db.scalar(_oldest_of(conversation_id))
            if event is None or event.event_id != oldest.event_id:
                # Another server was faster.
                return Done([], [])
            now = self._now()
            if broken:
                outcomes, questions = await self._not_checked(db, event, now), []
            else:
                outcomes, questions = await self._check(db, event, heard, now)
            for outcome in outcomes:
                await self._save(db, event, outcome, now)
            await self._queue.analysed(db, event.event_id, now)
            files = await self._notes.analysed(db, event.event_id) if event.note_id else []
        return Done(_news(conversation_id, event.event_id, outcomes), files, questions)

    async def _check(
        self, db: AsyncSession, event: m.Event, heard: Sequence[Transcript] | None, now: datetime
    ) -> tuple[list[Outcome], list[Question]]:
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
        if event.note_id is not None:
            parts = [_part(said, n, one) for n, one in enumerate(heard, 1)] if heard else [said]
            return await _run(self._engine.analyse_note, parts, sender, other, now=now), []
        ready, outcomes = await _run(self._engine.analyse, said, sender, other, now=now)
        # Nobody asks about a link that never reaches anybody.
        return outcomes, [Question.about(link) for link in ready.links] if other else []

    async def _not_checked(self, db: AsyncSession, event: m.Event, now: datetime) -> list[Outcome]:
        """The same people as in [_check], without a look at the message."""
        chat = await db.get_one(m.Conversation, event.conversation_id)
        me = event.sender_account_id
        other = chat.account_b_id if chat.account_a_id == me else chat.account_a_id
        waits = None if event.dropped else await self._queue.content(db, event.event_id)
        said = Said(
            event_id=event.event_id,
            conversation_id=event.conversation_id,
            seq=event.seq,
            channel=event.channel,
            sender=me,
            occurred_at=event.occurred_at,
            note_id=event.note_id,
            part=1 if event.note_id else None,
        )
        outcomes = []
        for viewer, them in ((me, other), (other, me)) if waits else ((me, other),):
            saved = await db.get(m.EngineState, (event.conversation_id, viewer))
            try:
                person, readable = await _person(db, event.conversation_id, viewer, them), True
            except (UnknownState, KeyError, TypeError, ValueError, AttributeError):
                contact = await _contact(db, viewer, them)
                person, readable = Person(viewer, PersonState(), contact), saved is None
            last = await _last(db, event.conversation_id, viewer)
            body, seq = (last.body, last.decision_seq + 1) if last else (None, 1)
            outcomes.append(self._engine.not_checked(person, said, body, decision_seq=seq, readable=readable, now=now))
        return outcomes

    async def _save(self, db: AsyncSession, event: m.Event, one: Outcome, now: datetime) -> None:
        """Everything of one person: card, output, requests, decision, state, and the item for the phone."""
        key = {"card_id": one.card["card_id"], "revision": one.card["revision"]}
        whose = {"conversation_id": event.conversation_id, "viewer_account_id": one.viewer}
        db.add(m.Card(**key, **whose, event_id=event.event_id, body=one.card, places=one.places, created_at=now))
        # The tables have no relations in this program, so the order is given here.
        await db.flush()
        if one.s1_output is not None:
            db.add(m.S1Output(**key, release_id=self._release_id, body=one.s1_output))
        await self._save_decision(db, whose, event.event_id, one, now)

    # --- What comes in later about its links (rule L4) ---
    def _look_up(self, event_id: uuid.UUID, conversation_id: uuid.UUID, questions: Sequence[Question]) -> None:
        if any(self._sites.open(one) for one in questions):
            task = asyncio.create_task(self._late(event_id, conversation_id, questions))
            self._asking.add(task)
            task.add_done_callback(self._asking.discard)

    async def _late(self, event_id: uuid.UUID, conversation_id: uuid.UUID, questions: Sequence[Question]) -> None:
        await self._sites.ask(questions)
        facts = [self._sites.known(one) for one in questions]

        async def work() -> None:
            try:
                told = await self._add_facts(event_id, conversation_id, facts)
            except Exception as error:
                if _comes_back(error):
                    raise
                # The first decision stays.
                log("engine_broken", level=logging.ERROR, error=error.__cause__ or error, event_id=event_id)
                return
            for one in told:
                self._tell(one)

        await _until_it_works(work, conversation_id=conversation_id)

    async def _add_facts(self, event_id: uuid.UUID, conversation_id: uuid.UUID, facts: Sequence[Facts]) -> list[News]:
        """Gives back who gets a new decision."""
        told = []
        async with self._sessions.begin() as db:
            await _alone(db, conversation_id)
            now = self._now()
            chat = await db.get_one(m.Conversation, conversation_id)
            for me, other in ((chat.account_a_id, chat.account_b_id), (chat.account_b_id, chat.account_a_id)):
                mine = (m.Card.event_id == event_id, m.Card.viewer_account_id == me)
                card = await db.scalar(select(m.Card).where(*mine).order_by(m.Card.revision.desc()).limit(1))
                if card is None:
                    continue
                checked = await db.scalar(
                    select(m.DecisionRow.checked)
                    .where(m.DecisionRow.card_id == card.card_id, m.DecisionRow.checked.is_not(None))
                    .order_by(m.DecisionRow.revision.desc())
                    .limit(1)
                )
                one = await _run(
                    self._engine.late_facts,
                    await _person(db, conversation_id, me, other),
                    card.body,
                    card.places,
                    facts,
                    checked=bool(checked),
                    now=now,
                    revision=await _next_revision(db, card.card_id),
                )
                if one is None:
                    continue
                whose = {"conversation_id": conversation_id, "viewer_account_id": me}
                key = {"card_id": card.card_id, "revision": one.card["revision"], "event_id": event_id}
                db.add(m.Card(**key, **whose, body=one.card, places=one.places, created_at=now))
                await db.flush()
                await self._save_decision(db, whose, event_id, one, now)
                told += _news(conversation_id, event_id, [one])
        return told

    async def _save_decision(
        self, db: AsyncSession, whose: dict, event_id: uuid.UUID, one: Outcome, now: datetime
    ) -> None:
        decision = one.decision
        db.add(
            m.DecisionRow(
                **whose,
                card_id=decision["card_id"],
                revision=decision["revision"],
                decision_seq=one.decision_seq,
                decided_at=now,
                release_id=self._release_id,
                level=decision["level"],
                checked=None if one.by_itself else decision["checked"],
                body=decision,
            )
        )
        await _save_requests(db, whose, one)
        if one.state is not None:
            await _save_state(db, whose, one)
        content = phone_view.item(
            one.card,
            one.places,
            decision,
            one.decision_seq,
            event_id,
            now,
            by_itself=one.by_itself,
            with_rules=self._with_rules,
        )
        self._queue.put(db, one.viewer, "decision", content, now, event_id)
        await db.flush()

    # --- What ends by itself (rule L5) ---
    async def _watch_the_time(self) -> None:
        await self._ready.wait()
        while True:
            await _until_it_works(self.look_at_the_time)
            await asyncio.sleep(_LOOK_EVERY_S)

    async def look_at_the_time(self) -> None:
        """Wakes the chats in which something is over."""
        over = select(m.EngineState.conversation_id).where(m.EngineState.next_end_at <= self._now()).distinct()
        async with self._sessions() as db:
            chats = list(await db.scalars(over))
        for chat in chats:
            self.wake(chat)

    async def _end(self, conversation_id: uuid.UUID) -> Sequence[News]:
        """Ends what is over in this chat. Gives back who gets a decision."""
        told: list[News] = []
        async with self._sessions.begin() as db:
            await _alone(db, conversation_id)
            now = self._now()
            over = select(m.EngineState.viewer_account_id).where(
                m.EngineState.conversation_id == conversation_id, m.EngineState.next_end_at <= now
            )
            for me in list(await db.scalars(over)):
                try:
                    ended = await self._by_itself(db, conversation_id, me, now, self._engine.time_passes)
                except Exception as error:
                    if _comes_back(error):
                        raise
                    log(
                        "engine_broken",
                        level=logging.ERROR,
                        error=error.__cause__ or error,
                        conversation_id=conversation_id,
                    )
                    await _look_again(db, conversation_id, me, now + _NOT_AT_ONCE)
                    continue
                if ended:
                    told.append(ended)
                else:
                    # Its card is deleted already (rule R9 or 90 days). There is nothing left to say.
                    await _look_again(db, conversation_id, me, None)
        return told

    async def already_did_it(
        self, db: AsyncSession, conversation_id: uuid.UUID, me: uuid.UUID, slot_id: str | None, now: datetime
    ) -> bool:
        """The person says so. It is saved together with what they said. True: there is a new decision."""
        await _alone(db, conversation_id)

        def did_it(person: Person, **when: Any) -> Outcome | None:
            return self._engine.already_did_it(person, slot_id, **when)

        return await self._by_itself(db, conversation_id, me, now, did_it) is not None

    async def _by_itself(
        self,
        db: AsyncSession,
        conversation_id: uuid.UUID,
        me: uuid.UUID,
        now: datetime,
        work: Callable[..., Outcome | None],
    ) -> News | None:
        """A decision without a message, by time or by the person. It belongs to the last card. None: there is none."""
        chat = await db.get_one(m.Conversation, conversation_id)
        other = chat.account_b_id if chat.account_a_id == me else chat.account_a_id
        person = await _person(db, conversation_id, me, other)
        last = person.state.previous
        event_id = last and await db.scalar(select(m.Card.event_id).where(m.Card.card_id == last["card_id"]).limit(1))
        if last is None or event_id is None:
            return None
        revision = await _next_revision(db, last["card_id"])
        one = await _run(work, person, now=now, revision=revision)
        if one is None:
            return None
        whose = {"conversation_id": conversation_id, "viewer_account_id": me}
        await self._save_decision(db, whose, event_id, one, now)
        return _news(conversation_id, event_id, [one])[0]

    async def newest(self, me: uuid.UUID, conversation_id: uuid.UUID) -> dict | None:
        """The newest decision of this person in this chat, after a look at the time. None: there is none."""
        for one in await self._end(conversation_id):
            self._tell(one)
        async with self._sessions() as db:
            row = await db.scalar(
                select(m.DecisionRow)
                .where(m.DecisionRow.conversation_id == conversation_id, m.DecisionRow.viewer_account_id == me)
                .order_by(m.DecisionRow.decision_seq.desc())
                .limit(1)
            )
            # A decision by time has no card of its own, so its card is the one before it.
            card = row and await db.scalar(
                select(m.Card)
                .where(m.Card.card_id == row.card_id, m.Card.revision <= row.revision)
                .order_by(m.Card.revision.desc())
                .limit(1)
            )
        if row is None or card is None:
            return None
        return phone_view.item(
            card.body,
            card.places,
            row.body,
            row.decision_seq,
            card.event_id,
            row.decided_at,
            by_itself=row.checked is None,
            with_rules=self._with_rules,
        )


def _news(conversation_id: uuid.UUID, event_id: uuid.UUID, outcomes: Sequence[Outcome]) -> list[News]:
    """Once for each person, also when a voice note has several parts."""
    loud: dict[uuid.UUID, bool] = {}
    for one in outcomes:
        warns = one.decision["level"] in ("WARN", "HELP_NOW") and one.decision["ui"]["sound"]
        loud[one.viewer] = loud.get(one.viewer, False) or warns
    return [News(viewer, conversation_id, event_id, warns) for viewer, warns in loud.items()]


async def _run(work: Callable[..., Any], *args: Any, **more: Any) -> Any:
    """The engine, not in this loop: a real model takes its time, and the other phones must not wait for it."""
    try:
        async with asyncio.timeout(_ENGINE_S):
            return await asyncio.to_thread(work, *args, **more)
    except Exception as error:
        raise EngineBroken from error


def _comes_back(error: Exception) -> bool:
    """Whether the same work can succeed a little later: the database is away, or somebody else was in it."""
    if isinstance(error, SQLAlchemyError):
        return not isinstance(error, (DataError, IntegrityError))
    return isinstance(error, OSError)


def _oldest_of(conversation_id: uuid.UUID) -> Select[tuple[m.Event]]:
    waiting = (m.Event.conversation_id == conversation_id, m.Event.analysed_at.is_(None))
    return select(m.Event).where(*waiting).order_by(m.Event.seq).limit(1)


async def _not_looked_up(db: AsyncSession, now: datetime) -> list[tuple[uuid.UUID, uuid.UUID, list[Question]]]:
    """Links whose site was not looked up when the server stopped. After 24 hours no rule asks for it any more. Their
    addresses are gone, so only the age can still be asked."""
    waiting = {"links": [{"lookups": {"domain_age": "pending"}}]}
    rows = await db.scalars(
        select(m.Card).where(m.Card.created_at > now - timedelta(seconds=RECENT_LINK_S), m.Card.body.contains(waiting))
    )
    found = {
        row.event_id: (row.conversation_id, [Question(one["registered_domain"]) for one in row.body["links"]])
        for row in rows
    }
    return [(event_id, chat, questions) for event_id, (chat, questions) in found.items()]


def _part(note: Said, number: int, heard: Transcript) -> Said:
    """One part of a voice note. Its times count from the start of the note."""
    words = heard.words
    segment = (words[0].start_s, max(words[0].start_s, words[-1].end_s)) if words else (0.0, 0.0)
    return replace(note, part=number, transcript=heard, segment=segment)


async def _alone(db: AsyncSession, conversation_id: uuid.UUID) -> None:
    """Only one looks at a chat, until the end of the transaction: also when two servers run for a moment, as when a
    new one starts."""
    await db.execute(select(func.pg_advisory_xact_lock(func.hashtextextended(str(conversation_id), 0))))


async def _look_again(db: AsyncSession, conversation_id: uuid.UUID, me: uuid.UUID, at: datetime | None) -> None:
    mine = (m.EngineState.conversation_id == conversation_id, m.EngineState.viewer_account_id == me)
    await db.execute(update(m.EngineState).where(*mine).values(next_end_at=at))


async def _next_revision(db: AsyncSession, card_id: str) -> int:
    last = await db.scalar(select(func.max(m.DecisionRow.revision)).where(m.DecisionRow.card_id == card_id))
    return 0 if last is None else last + 1


async def _save_requests(db: AsyncSession, whose: dict, one: Outcome) -> None:
    for slot in one.requests:
        values = {
            "action": slot["action"],
            "object_type": slot["object_type"],
            "status": slot["status"],
            "level": slot["level"],
            "body": slot,
            "closed_at": None if slot["status"] == "pending" else datetime.fromtimestamp(slot["status_at"], UTC),
        }
        new = insert(m.Slot).values(**whose, slot_id=slot["slot_id"], **values)
        same = ["conversation_id", "viewer_account_id", "slot_id"]
        await db.execute(new.on_conflict_do_update(index_elements=same, set_=values))


async def _save_state(db: AsyncSession, whose: dict, one: Outcome) -> None:
    values = {"state": one.state.to_json(), "version": VERSION, "next_end_at": one.next_end_at}
    now = datetime.fromtimestamp(one.card["occurred_at"], UTC)
    # When something ends by itself, nobody said anything.
    later = values if one.by_itself or one.late else values | {"last_event_at": now}
    new = insert(m.EngineState).values(**whose, **values, last_event_at=now)
    same = ["conversation_id", "viewer_account_id"]
    await db.execute(new.on_conflict_do_update(index_elements=same, set_=later))


async def _last(db: AsyncSession, conversation_id: uuid.UUID, me: uuid.UUID) -> m.DecisionRow | None:
    mine = (m.DecisionRow.conversation_id == conversation_id, m.DecisionRow.viewer_account_id == me)
    return await db.scalar(select(m.DecisionRow).where(*mine).order_by(m.DecisionRow.decision_seq.desc()).limit(1))


async def _person(db: AsyncSession, conversation_id: uuid.UUID, me: uuid.UUID, other: uuid.UUID) -> Person:
    """What is stored for [me], and [other] as [me] knows them."""
    saved = await db.get(m.EngineState, (conversation_id, me))
    state = PersonState.from_json(saved.state, saved.version) if saved else PersonState()
    # A decision that was made while nobody could read the state counts too.
    last = await _last(db, conversation_id, me)
    state.decision_seq = max(state.decision_seq, last.decision_seq if last else 0)
    return Person(me, state, await _contact(db, me, other))


async def _contact(db: AsyncSession, me: uuid.UUID, other: uuid.UUID) -> Contact:
    account = await db.get_one(m.AccountRow, other)
    known = await db.scalar(
        select(m.Contact).where(m.Contact.owner_account_id == me, m.Contact.contact_account_id == other)
    )
    names = select(m.Contact.saved_name).where(
        m.Contact.owner_account_id == me, m.Contact.contact_account_id != other, m.Contact.saved_name.is_not(None)
    )
    return Contact(
        display_name=account.display_name,
        verified_business=account.verified_business,
        official_domains=tuple(account.official_domains),
        saved_name=known.saved_name if known else None,
        first_message_at=known.first_message_at if known else None,
        other_saved_names=tuple(await db.scalars(names)),
    )


async def _until_it_works(work: Callable[[], Awaitable[None]], **ids: uuid.UUID) -> None:
    while True:
        try:
            await work()
            return
        except Exception as error:
            log("engine_failed", level=logging.ERROR, error=error, **ids)
            await asyncio.sleep(_AGAIN_AFTER_S)
