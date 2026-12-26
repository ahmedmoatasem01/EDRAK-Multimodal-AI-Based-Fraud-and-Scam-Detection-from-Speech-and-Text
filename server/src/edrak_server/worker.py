"""The engine at work: it takes the messages of each chat one after the other, in their order.

What still has to be checked stands in the database (`events.analysed_at` is empty). So nothing is lost when the server
stops: when it starts again, it goes on with the oldest one (rule L6). A message is delivered without waiting for this.

What is said in a call is different: its words are in memory only, and come provisional before they are final (rule L9).
Provisional words are tried on what is stored, and only the decision is kept, when it raises the level. The final words
start from the same place again, so nothing of a word that was heard wrongly stays.
"""

import asyncio
import logging
import uuid
from collections.abc import Awaitable, Callable, Sequence
from contextlib import suppress
from dataclasses import dataclass, field, replace
from datetime import UTC, datetime, timedelta
from typing import Any

from edrak_ai.interfaces import Transcript
from edrak_ai.releases import BadRelease
from sqlalchemy import Select, func, select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import DataError, IntegrityError, SQLAlchemyError
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.engine import phone_view
from edrak_server.engine.card_builder import Contact, Prepared, Said, card_id_of
from edrak_server.engine.masking import Tail
from edrak_server.engine.reference.edrak_floor import RANK, RECENT_LINK_S
from edrak_server.engine.releases import InUse, Releases, active_id, put_into_use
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
_RELEASE_EVERY_S = 3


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


@dataclass(frozen=True)
class Spoken:
    """What the listener heard of one stretch of speech so far. Raw, in memory only."""

    call_id: uuid.UUID
    speaker: uuid.UUID
    segment_id: str
    final: bool
    transcript: Transcript = field(repr=False)
    start_at: datetime
    end_at: datetime


@dataclass
class _Growing:
    """A stretch of speech whose final words are not here yet."""

    event_id: uuid.UUID = field(default_factory=uuid.uuid4)
    # Null: nothing of it is stored.
    seq: int | None = None
    # The words that raised the level, and what each person was told because of them.
    said: Said | None = field(default=None, repr=False)
    decisions: dict[uuid.UUID, dict] = field(default_factory=dict)
    loud: set[uuid.UUID] = field(default_factory=set)


@dataclass
class _InCall:
    conversation_id: uuid.UUID
    # The end of what each person said last: a number can go on in their next words.
    tails: dict[uuid.UUID, Tail | None] = field(default_factory=dict, repr=False)
    growing: dict[str, _Growing] = field(default_factory=dict)


# The last words can come a little after the end of the call.
LAST_WORDS_S = 10
# More words than this waiting for the engine are too late to help. The oldest go.
_MOST_SPEECH = 200


class Worker:
    def __init__(
        self,
        sessions: async_sessionmaker[AsyncSession],
        queue: Queue,
        notes: Notes,
        releases: Releases,
        engine_for: Callable[[InUse], Engine],
        *,
        now: Callable[[], datetime],
        hear: Hear,
        sites: Sites,
        tell: Callable[[News], None],
        changed: Callable[[], None] = lambda: None,
        with_rules: bool = False,
    ) -> None:
        """[engine_for] makes the engine of a release.
        [hear] gives the words of a voice note. [sites] knows more about links, a little later. [changed]: see
        [works]. [with_rules]: only in development."""
        self._sessions, self._queue, self._notes = sessions, queue, notes
        self._releases, self._engine_for = releases, engine_for
        # Its own release, until it knows which one is active.
        self._engine = engine_for(releases.own)
        self._taken = False
        self._hear, self._sites = hear, sites
        self._now, self._tell, self._with_rules = now, tell, with_rules
        self._changed = changed
        self._broken = 0
        self._ready = asyncio.Event()
        self._always: list[asyncio.Task[None]] = []
        # One task for each chat in which something waits. True: something came while it worked.
        self._chats: dict[uuid.UUID, asyncio.Task[None]] = {}
        self._more: set[uuid.UUID] = set()
        self._asking: set[asyncio.Task[None]] = set()
        self._speech: dict[uuid.UUID, list[Spoken]] = {}
        self._calls: dict[uuid.UUID, _InCall] = {}
        self._ending: set[asyncio.Task[None]] = set()

    @property
    def works(self) -> bool:
        """Messages are really checked now (rule R10)."""
        return self._ready.is_set() and self._broken < _BROKEN

    @property
    def in_use(self) -> InUse:
        """The release that decides now."""
        return self._engine.in_use

    def _count(self, broken: int) -> None:
        before, self._broken = self.works, broken
        if self.works != before:
            self._changed()

    # --- Start and end ---
    def start(self) -> None:
        self._always = [
            asyncio.create_task(one) for one in (self._prepare(), self._watch_the_time(), self._watch_the_release())
        ]

    async def close(self) -> None:
        """Stops at once. What is not finished is done again after the next start."""
        tasks = [*self._always, *self._chats.values(), *self._asking, *self._ending]
        for one in tasks:
            one.cancel()
        for one in tasks:
            with suppress(asyncio.CancelledError):
                await one

    async def _prepare(self) -> None:
        async def work() -> None:
            await self.take_the_active_release()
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

    # --- Releases ---
    async def take_the_active_release(self) -> None:
        """When the server starts. A release that is not there or was changed is not used: then this program goes on
        with its own one, and the phones see that these are only basic checks. Raises [BadRelease] when this server must
        not check with a stand-in."""
        if self._taken:
            return
        active, using = await active_id(self._sessions), self._releases.own
        if active in self._releases.folders():
            try:
                using = await asyncio.to_thread(self._releases.find, active)
            except BadRelease as error:
                log("release_not_used", level=logging.ERROR, error=error, release_id=active)
                if self._releases.only_real_text:
                    raise
        elif active not in (None, using.release_id):
            # It can be the own release of an older program.
            log("release_not_there", level=logging.WARNING, release_id=active)
        self._use(self._releases.allowed(using))
        # The team can choose another one in the meantime. Then [look_at_the_release] takes that one.
        await put_into_use(self._sessions, using, self._now(), instead_of=active)
        self._taken = True

    def _use(self, one: InUse) -> None:
        """From the next message on. What is being checked now ends with the old one, and says so."""
        self._engine = self._engine_for(one)
        self._broken = 0
        self._changed()

    async def _watch_the_release(self) -> None:
        await self._ready.wait()
        while True:
            await asyncio.sleep(_RELEASE_EVERY_S)
            await _until_it_works(self.look_at_the_release)

    async def look_at_the_release(self) -> None:
        """The team chose another one (`edrak_server.cli release`)."""
        active = await active_id(self._sessions)
        if active is None or active == self.in_use.release_id:
            return
        try:
            # It takes a while. The old one goes on in the meantime.
            self._use(await asyncio.to_thread(self._releases.find, active))
            log("release_changed", release_id=active)
        except BadRelease as error:
            log("release_not_used", level=logging.ERROR, error=error, release_id=active)
            # The database says what is really used.
            await put_into_use(self._sessions, self.in_use, self._now(), instead_of=active)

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
        while True:
            oldest = await self._oldest(conversation_id)
            if oldest is None:
                if spoken := self._speech.get(conversation_id):
                    await self._speak(conversation_id, spoken)
                    continue
                self._speech.pop(conversation_id, None)
                break
            # A sound is heard before the transaction, because that takes long.
            heard = None if oldest.note_id is None else await self._listen(oldest)
            done = await self._next(oldest, heard)
            for one in done.told:
                self._tell(one)
            await self._notes.remove(done.files)
            self._look_up(oldest.event_id, conversation_id, done.questions)
            if oldest.channel == "call_ended" and oldest.call_id is not None:
                self._ends(oldest.call_id)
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
            await alone_in(db, conversation_id)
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
        content = await self._content(db, event)

        async def other() -> Person | None:
            # Without content it is dropped, or the other person blocked the sender in the meantime. Then only the
            # sender gets a decision, as for any message of their own (rule R8).
            return await _person(db, event.conversation_id, other_id, sender_id) if content else None

        said = Said(
            event_id=event.event_id,
            conversation_id=event.conversation_id,
            seq=event.seq,
            channel=event.channel,
            sender=sender_id,
            occurred_at=event.occurred_at,
            text=(content or {}).get("text", ""),
            call_id=event.call_id,
            note_id=event.note_id,
            part=1 if event.note_id else None,
        )
        if event.note_id is not None:
            parts = [_part(said, n, one) for n, one in enumerate(heard, 1)] if heard else [said]
            sender = await _person(db, event.conversation_id, sender_id, other_id)
            return await _run(self._engine.analyse_note, parts, sender, await other(), now=now), []

        async def check(sender: Person) -> tuple[Prepared, list[Outcome]]:
            return await _run(self._engine.analyse, said, sender, await other(), now=now)

        ready, outcomes = await self._answering(db, event.conversation_id, sender_id, other_id, now, check)
        # Nobody asks about a link that never reaches anybody.
        return outcomes, [Question.about(link) for link in ready.links] if content else []

    async def _content(self, db: AsyncSession, event: m.Event) -> dict | None:
        """What waits for the other person. None: it reaches nobody. The start and the end of a call hold nothing."""
        if event.dropped:
            return None
        return {"text": ""} if event.call_id else await self._queue.content(db, event.event_id)

    async def _not_checked(self, db: AsyncSession, event: m.Event, now: datetime) -> list[Outcome]:
        """The same people as in [_check], without a look at the message."""
        chat = await db.get_one(m.Conversation, event.conversation_id)
        me = event.sender_account_id
        other = chat.account_b_id if chat.account_a_id == me else chat.account_a_id
        waits = await self._content(db, event)
        said = Said(
            event_id=event.event_id,
            conversation_id=event.conversation_id,
            seq=event.seq,
            channel=event.channel,
            sender=me,
            occurred_at=event.occurred_at,
            call_id=event.call_id,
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
            seq = 1 + await _last_number(db, event.conversation_id, viewer, last)
            body = last.body if last else None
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
            db.add(m.S1Output(**key, release_id=one.release_id, body=one.s1_output))
        await self._save_decision(db, whose, event.event_id, one, now)

    # --- What is said in a call (rule L9) ---
    def heard_in_call(self, conversation_id: uuid.UUID, spoken: Spoken) -> None:
        """Only the newest words of each stretch count, so a slow engine does not fall behind."""
        waiting = self._speech.setdefault(conversation_id, [])
        place = next((n for n, one in enumerate(waiting) if one.segment_id == spoken.segment_id), None)
        if place is None:
            waiting.append(spoken)
            del waiting[:-_MOST_SPEECH]
        elif not waiting[place].final:
            waiting[place] = spoken
        self.wake(conversation_id)

    async def _speak(self, conversation_id: uuid.UUID, waiting: list[Spoken]) -> None:
        one = waiting.pop(0)
        memory = self._calls.setdefault(one.call_id, _InCall(conversation_id))
        grows = memory.growing.setdefault(one.segment_id, _Growing())
        try:
            try:
                told = await self._try_speech(one, memory, grows)
                self._count(broken=0)
            except Exception as error:
                if _comes_back(error):
                    raise
                ids = {"call_id": one.call_id, "conversation_id": conversation_id}
                log("engine_broken", level=logging.ERROR, error=error.__cause__ or error, **ids)
                self._count(broken=self._broken + 1)
                # Something of it is stored already: then that stays.
                told = await self._try_speech(one, memory, grows, broken=True) if one.final and not grows.seq else []
        except Exception:
            if not any(later.segment_id == one.segment_id for later in waiting):
                waiting.insert(0, one)
            raise
        if one.final:
            memory.growing.pop(one.segment_id, None)
        for news in told:
            self._tell(news)

    async def _try_speech(self, one: Spoken, memory: _InCall, grows: _Growing, *, broken: bool = False) -> list[News]:
        conversation_id = memory.conversation_id
        async with self._sessions.begin() as db:
            await alone_in(db, conversation_id)
            now = self._now()
            call = await db.get(m.Call, one.call_id)
            if call is None:
                # One of the two deleted their account in the meantime.
                return []
            other_id = call.callee_id if call.caller_id == one.speaker else call.caller_id
            chat = await db.get_one(m.Conversation, conversation_id)
            said = Said(
                event_id=grows.event_id,
                conversation_id=conversation_id,
                seq=grows.seq or chat.last_seq + 1,
                channel="call_segment",
                sender=one.speaker,
                # By the clock of the listener. It can be a little wrong.
                occurred_at=min(one.end_at, now),
                call_id=one.call_id,
                **_since_the_start(one, call.connected_at or one.start_at),
            )
            tail = None
            if broken:
                event = _event_of(said, now)
                outcomes = await self._not_checked(db, event, now)
            else:
                how = {
                    "now": now,
                    "tail": memory.tails.get(one.speaker),
                    "revisions": await _revisions(db, grows.event_id, (one.speaker, other_id)),
                    "provisional": not one.final,
                }

                async def hear(sender: Person) -> tuple[Prepared, list[Outcome]]:
                    other = await _person(db, conversation_id, other_id, one.speaker)
                    return await _run(self._engine.hear, said, sender, other, **how)

                prepared, outcomes = await self._answering(db, conversation_id, one.speaker, other_id, now, hear)
                tail = prepared.masked.tail
            if not one.final:
                outcomes = [
                    replace(it, state=None)
                    for it in outcomes
                    if _rises(it, await _last(db, conversation_id, it.viewer), grows)
                ]
            seq = grows.seq
            if outcomes and seq is None:
                seq = await self._store_event(db, said, outcomes, now)
            for it in outcomes:
                last = await _last(db, conversation_id, it.viewer) if it.viewer in grows.loud else None
                if last is not None and RANK[it.decision["level"]] <= RANK[last.level]:
                    # The warning about these words was heard already.
                    it.decision["ui"] |= {"sound": False, "vibrate": False, "full_screen": False}
                await self._save(db, _event_of(said, now), it, now)
                if one.final and it.viewer in grows.decisions:
                    await _forget_requests(db, it, grows.decisions[it.viewer], now)
        # It is saved.
        grows.seq = seq
        if one.final:
            memory.tails[one.speaker] = tail
        elif outcomes:
            grows.said = said
        news = _news(conversation_id, grows.event_id, outcomes)
        if not one.final:
            grows.decisions |= {it.viewer: it.decision for it in outcomes}
            grows.loud |= {it.account_id for it in news if it.loud}
        return news

    async def _store_event(self, db: AsyncSession, said: Said, outcomes: Sequence[Outcome], now: datetime) -> int:
        """Only now it gets its number: of most provisional words nothing is kept."""
        mine = m.Conversation.conversation_id == said.conversation_id
        chat = await db.scalar(select(m.Conversation).where(mine).with_for_update().execution_options(**_FRESH))
        chat.last_seq += 1
        for one in outcomes:
            one.card["seq"] = chat.last_seq
        event = _event_of(said, now)
        event.seq = chat.last_seq
        db.add(event)
        await db.flush()
        return chat.last_seq

    async def _answering(
        self,
        db: AsyncSession,
        conversation_id: uuid.UUID,
        me: uuid.UUID,
        them: uuid.UUID,
        now: datetime,
        check: Callable[[Person], Awaitable[tuple[Prepared, list[Outcome]]]],
    ) -> tuple[Prepared, list[Outcome]]:
        """Checks what [me] says or writes. The other person can be in the middle of asking for a code, in words that
        are not final yet. A number that answers them is hidden and counts, and with it their words stay."""
        grows = self._holds(conversation_id, me)
        if grows is not None:
            memory = self._memory_of(grows)
            person, _ = await self._with_the_words(db, memory, grows, me, now)
            found = await check(person)
            if found[0].masked.masks:
                return found
        return await check(await _person(db, conversation_id, me, them))

    def _memory_of(self, grows: _Growing) -> _InCall:
        return next(one for one in self._calls.values() if any(grows is it for it in one.growing.values()))

    def _holds(self, conversation_id: uuid.UUID, viewer: uuid.UUID) -> _Growing | None:
        """Words that are not final yet, and because of which this person sees a warning now."""
        found = [
            grows
            for memory in self._calls.values()
            if memory.conversation_id == conversation_id
            for grows in memory.growing.values()
            if viewer in grows.decisions
        ]
        return max(found, key=lambda grows: RANK[grows.decisions[viewer]["level"]], default=None)

    def _ends(self, call_id: uuid.UUID) -> None:
        async def later() -> None:
            # The engine can still be at work on the last words.
            await asyncio.sleep(LAST_WORDS_S + _ENGINE_S)
            await self.settle(call_id)

        task = asyncio.create_task(later())
        self._ending.add(task)
        task.add_done_callback(self._ending.discard)

    async def settle(self, call_id: uuid.UUID) -> None:
        """The call is over. A warning whose final words never came stays as it is: whoever saw it must not see it go
        away because the connection broke."""
        memory = self._calls.pop(call_id, None)
        for grows in memory.growing.values() if memory else ():
            if grows.said is not None:
                await _until_it_works(lambda grows=grows: self._keep(memory, grows), call_id=call_id)

    async def _keep(self, memory: _InCall, grows: _Growing) -> None:
        try:
            async with self._sessions.begin() as db:
                await alone_in(db, memory.conversation_id)
                now = self._now()
                if await db.get(m.Conversation, memory.conversation_id) is None:
                    return
                for me in grows.decisions:
                    _, outcome = await self._with_the_words(db, memory, grows, me, now)
                    whose = {"conversation_id": memory.conversation_id, "viewer_account_id": me}
                    await _save_state(db, whose, outcome)
        except Exception as error:
            if _comes_back(error):
                raise
            log("engine_broken", level=logging.ERROR, error=error.__cause__ or error)

    async def _with_the_words(
        self, db: AsyncSession, memory: _InCall, grows: _Growing, me: uuid.UUID, now: datetime
    ) -> tuple[Person, Outcome]:
        """This person as if the words that raised the level were final."""
        them = grows.said.sender
        person = await _person(db, memory.conversation_id, me, them)
        _, outcomes = await _run(
            self._engine.hear,
            grows.said,
            await _person(db, memory.conversation_id, them, me),
            person,
            now=now,
            tail=memory.tails.get(them),
            revisions=await _revisions(db, grows.event_id, (them, me)),
            provisional=True,
        )
        outcome = next(one for one in outcomes if one.viewer == me)
        person.state.previous = outcome.card
        return person, outcome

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
            await alone_in(db, conversation_id)
            now = self._now()
            chat = await db.get(m.Conversation, conversation_id)
            if chat is None:
                # One of the two deleted their account in the meantime.
                return []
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
        holds = self._holds(whose["conversation_id"], one.viewer)
        if holds is not None and holds.event_id != event_id:
            # Somebody is still speaking, and their words raised the level. Nothing else takes it back before they end.
            before = holds.decisions[one.viewer]
            if RANK[before["level"]] > RANK[decision["level"]]:
                decision |= {name: before[name] for name in ("level", "slots", "reason", "help")}
        db.add(
            m.DecisionRow(
                **whose,
                card_id=decision["card_id"],
                revision=decision["revision"],
                decision_seq=one.decision_seq,
                decided_at=now,
                release_id=one.release_id,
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
            text=self._engine.text(decision),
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
            await alone_in(db, conversation_id)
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
        await alone_in(db, conversation_id)

        def did_it(person: Person, **when: Any) -> Outcome | None:
            return self._engine.already_did_it(person, slot_id, **when)

        if await self._by_itself(db, conversation_id, me, now, did_it) is not None:
            return True
        return await self._did_it_while_they_speak(db, conversation_id, me, slot_id, now)

    async def _did_it_while_they_speak(
        self, db: AsyncSession, conversation_id: uuid.UUID, me: uuid.UUID, slot_id: str | None, now: datetime
    ) -> bool:
        """The request stands only in words that are not final yet. Whoever says that they did it is sure of it."""
        grows = self._holds(conversation_id, me)
        shown = grows.decisions[me]["slots"] if grows else []
        asked = next((one for one in shown if slot_id in (None, one["slot_id"])), None)
        if asked is None:
            return False
        person, outcome = await self._with_the_words(db, self._memory_of(grows), grows, me, now)
        what = asked["action"], asked["object_type"]
        slot = next((one for one in person.state.tracker.slots if (one["action"], one["object_type"]) == what), None)
        if slot is None:
            return False
        revision = await _next_revision(db, outcome.card["card_id"])
        one = await _run(self._engine.already_did_it, person, slot["slot_id"], now=now, revision=revision)
        if one is None:
            return False
        whose = {"conversation_id": conversation_id, "viewer_account_id": me}
        await self._save_decision(db, whose, grows.event_id, one, now)
        return True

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
            text=self._engine.text(row.body),
            by_itself=row.checked is None,
            with_rules=self._with_rules,
        )


# What another transaction changed in the meantime.
_FRESH = {"populate_existing": True}


def _event_of(said: Said, now: datetime) -> m.Event:
    """The row of what was said in a call. The engine is finished with it when it is stored."""
    return m.Event(
        event_id=said.event_id,
        conversation_id=said.conversation_id,
        seq=said.seq,
        channel=said.channel,
        sender_account_id=said.sender,
        call_id=said.call_id,
        occurred_at=said.occurred_at,
        received_at=now,
        analysed_at=now,
        dropped=False,
    )


def _since_the_start(one: Spoken, start: datetime) -> dict[str, Any]:
    """The words with times that count from the start of the call."""
    words = one.transcript.words
    begin = max(0.0, (one.start_at - start).total_seconds())
    move = begin - words[0].start_s if words else 0.0
    moved = tuple(replace(w, start_s=max(0.0, w.start_s + move), end_s=max(0.0, w.end_s + move)) for w in words)
    end = max(begin, (one.end_at - start).total_seconds())
    return {"transcript": replace(one.transcript, words=moved), "segment": (begin, end)}


async def _revisions(db: AsyncSession, event_id: uuid.UUID, people: Sequence[uuid.UUID]) -> dict[uuid.UUID, int]:
    return {one: await _next_revision(db, card_id_of(event_id, one)) for one in people}


def _rises(one: Outcome, last: m.DecisionRow | None, grows: _Growing) -> bool:
    """Whether provisional words tell this person something new: a higher level, or another request with a sound."""
    level = one.decision["level"]
    if RANK[level] > RANK[last.level if last else "SAFE"]:
        return True
    return one.decision["ui"]["sound"] and one.viewer not in grows.loud and RANK[level] >= RANK["WARN"]


async def _forget_requests(db: AsyncSession, one: Outcome, before: dict, now: datetime) -> None:
    """The final words do not ask for this any more: it was heard wrongly."""
    there = {slot["slot_id"] for slot in one.state.tracker.slots} if one.state else set()
    gone = {slot["slot_id"] for slot in before["slots"]} - there
    if gone:
        mine = (
            m.Slot.conversation_id == uuid.UUID(one.card["conversation_id"]),
            m.Slot.viewer_account_id == one.viewer,
            m.Slot.slot_id.in_(gone),
        )
        await db.execute(update(m.Slot).where(*mine).values(status="dropped", level="SAFE", closed_at=now))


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


async def alone_in(db: AsyncSession, conversation_id: uuid.UUID) -> None:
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


async def _last_number(db: AsyncSession, conversation_id: uuid.UUID, me: uuid.UUID, last: m.DecisionRow | None) -> int:
    """After 90 quiet days the decisions are gone, and only their last number is left. After a backup was put back, this
    number is far above the decisions that are there."""
    member = await db.get_one(m.ConversationMember, (conversation_id, me), **_FRESH)
    return max(member.decision_seq, last.decision_seq if last else 0)


async def _person(db: AsyncSession, conversation_id: uuid.UUID, me: uuid.UUID, other: uuid.UUID) -> Person:
    """What is stored for [me], and [other] as [me] knows them."""
    saved = await db.get(m.EngineState, (conversation_id, me))
    state = PersonState.from_json(saved.state, saved.version) if saved else PersonState()
    # A decision that was made while nobody could read the state counts too.
    last = await _last(db, conversation_id, me)
    state.decision_seq = max(state.decision_seq, await _last_number(db, conversation_id, me, last))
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
