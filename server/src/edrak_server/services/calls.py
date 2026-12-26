"""Calls (rule R2): `ringing → answered → connecting → connected → ended`.

The caller has accepted the notice before it rings, the other person after answering. Only then does the room open, and
the server alone decides when a call is connected: when both phones are in the room.

Every call gets an end. A phone can say so. Otherwise the clock does it, or LiveKit, which knows who is in the room. The
messages of LiveKit only make the server look there, so one that is lost or late changes nothing. After a restart the
server goes on with the calls that it finds open.

The listener goes in when the room opens and out when the call ends. The call never waits for it: without it the call
goes on, and the phones show "Not checked" (rule R10).

The engine hears when a call begins and when it ends, whatever ended it (rule L8).
"""

import asyncio
import logging
import uuid
from collections.abc import Callable, Coroutine
from dataclasses import dataclass, field
from datetime import datetime, timedelta
from typing import Literal

from sqlalchemy import and_, exists, or_, select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.errors import ApiError
from edrak_server.logging import log
from edrak_server.services.listeners import Listeners
from edrak_server.services.live import Live
from edrak_server.services.livekit import NoRooms, Rooms
from edrak_server.services.messages import know
from edrak_server.services.push import RING_S, Push, Pushes
from edrak_server.services.queue import Queue
from edrak_server.services.tokens import Tokens
from edrak_server.worker import LAST_WORDS_S, Worker

Reason = Literal["hung_up", "declined", "notice_declined", "missed", "busy", "cancelled", "failed"]

_RING_TIME = timedelta(seconds=RING_S)
# To read the notice after answering.
_NOTICE_TIME = timedelta(seconds=60)
# Until both phones are in the room.
_CONNECT_TIME = timedelta(seconds=30)
# Somebody without a network has so long to come back.
_LOST_TIME = timedelta(seconds=20)
# How often the server looks into the room without a message of LiveKit.
_LOOK_EVERY = timedelta(seconds=5)

_ROOM_IS_OPEN = ("connecting", "connected")
# The other person did not take part, and hears of it.
_MISSED = ("missed", "busy", "cancelled")


@dataclass
class _Running:
    """What the server keeps in mind about an open call. All of it can be found again after a restart."""

    state: str
    since: datetime
    look_at: datetime
    # The person who is called has blocked the caller. Nothing may show it: the caller hears it ring.
    hidden: bool
    conversation_id: uuid.UUID
    people: tuple[uuid.UUID, uuid.UUID]
    # Since when nobody checks what they say. Null while the listener hears both, and before they talk.
    unchecked_since: datetime | None = None
    # Since when one of the two is not in the room.
    alone_since: datetime | None = None
    # One look after the other. Or a slow answer of LiveKit would count more than a newer one.
    one_look: asyncio.Lock = field(default_factory=asyncio.Lock)


class Calls:
    def __init__(
        self,
        sessions: async_sessionmaker[AsyncSession],
        rooms: Rooms,
        queue: Queue,
        live: Live,
        pushes: Pushes,
        tokens: Tokens,
        listeners: Listeners,
        worker: Worker | None,
        now: Callable[[], datetime],
    ) -> None:
        self._sessions = sessions
        self._rooms = rooms
        self._queue = queue
        self._live = live
        self._pushes = pushes
        self._tokens = tokens
        self._listeners = listeners
        self._worker = worker
        self._now = now
        self._running: dict[uuid.UUID, _Running] = {}
        # What waits for the phone of somebody who missed a call, until the end of the call is saved.
        self._missed: dict[uuid.UUID, uuid.UUID] = {}
        self._jobs: set[asyncio.Task[None]] = set()
        # The last words of a call can come after its end.
        self._just_over: dict[uuid.UUID, tuple[_Running, datetime]] = {}

    # --- What the phones ask for ---

    async def start(self, me: uuid.UUID, client_id: uuid.UUID, conversation_id: uuid.UUID) -> m.Call:
        """The caller has accepted the notice. The same [client_id] again gives the same call."""
        now = self._now()
        ended: list[m.Call] = []
        async with self._sessions.begin() as db:
            known = await db.scalar(select(m.Call).where(m.Call.caller_id == me, m.Call.client_id == client_id))
            if known is not None:
                return known
            chat = await db.get(m.Conversation, conversation_id)
            if chat is None or me not in (chat.account_a_id, chat.account_b_id):
                raise ApiError(404, "not_found")
            other = chat.account_b_id if chat.account_a_id == me else chat.account_a_id
            # Two calls with one of these people never start at the same moment. Always in one order, so that nobody
            # waits for ever.
            both = (
                select(m.AccountRow).where(m.AccountRow.account_id.in_((me, other))).order_by(m.AccountRow.account_id)
            )
            accounts = {one.account_id: one for one in await db.scalars(both.with_for_update(key_share=True))}
            if accounts[other].status not in ("active", "suspended"):
                raise ApiError(410, "account_gone")
            if await _has_blocked(db, me, other):
                raise ApiError(403, "not_allowed")

            # A phone that starts a call is in no other one. What it forgot to end is over.
            for old in await db.scalars(_open().where(_talks(me)).with_for_update()):
                await self._end(db, old, _by_hand(old, me), now)
                ended.append(old)
            call = m.Call(
                call_id=uuid.uuid4(),
                conversation_id=conversation_id,
                client_id=client_id,
                caller_id=me,
                callee_id=other,
                state="ringing",
                created_at=now,
                notice_caller_at=now,
                unchecked_s=0,
            )
            db.add(call)
            await db.flush()
            await know(db, me, other, now)
            hidden = await _has_blocked(db, other, me)
            if not hidden:
                await know(db, other, me, now)
                # Whoever hears a phone ring is busy too. A hidden call rings nowhere.
                unknown = [call.call_id, *(one for one, running in self._running.items() if running.hidden)]
                if await db.scalar(select(_open().where(_in_call(other), m.Call.call_id.not_in(unknown)).exists())):
                    await self._end(db, call, "busy", now)
                    ended.append(call)
        for one in ended:
            self._after(one)
        if call.state == "ringing":
            self._running[call.call_id] = _Running(
                "ringing", now, now + _RING_TIME, hidden, conversation_id, (me, other)
            )
            self._tell(call)
            if not hidden:
                self._ring(call)
        return call

    async def answer(self, me: uuid.UUID, call_id: uuid.UUID) -> str:
        def change(call: m.Call) -> None:
            if call.state == "ringing" and call.callee_id == me:
                call.state = "answered"

        return (await self._change(me, call_id, change)).state

    async def notice(self, me: uuid.UUID, call_id: uuid.UUID, accept: bool) -> str:
        """The person who was called has read the notice. After a yes the room is open before anybody hears of it."""
        opened = False
        if accept:
            call = await self.read(me, call_id)
            if call.state == "answered" and call.callee_id == me:
                try:
                    await self._rooms.open(call_id)
                    opened = True
                except NoRooms as error:
                    log("no_room", level=logging.ERROR, error=error, call_id=call_id)

        def change(call: m.Call) -> Reason | None:
            if call.state != "answered" or call.callee_id != me:
                return None
            if not accept:
                return "notice_declined"
            if not opened:
                return "failed"
            call.state, call.notice_callee_at = "connecting", self._now()
            return None

        call = await self._change(me, call_id, change)
        if opened and call.state not in _ROOM_IS_OPEN:
            await self._rooms.close(call_id)
        return call.state

    async def leave(self, me: uuid.UUID, call_id: uuid.UUID) -> str:
        """`/cancel` and `/end`. What it means follows from who says it and when, so a phone that does not
        know yet that the other one has answered still ends the call."""
        return (await self._change(me, call_id, lambda call: _by_hand(call, me))).state

    async def end_all(self, me: uuid.UUID) -> None:
        """Somebody whose account is closed is in no call any more."""
        async with self._sessions() as db:
            mine = list(await db.scalars(select(m.Call.call_id).where(m.Call.state != "ended", _in_call(me))))
        for call_id in mine:
            await self.leave(me, call_id)

    async def decline(self, me: uuid.UUID, call_id: uuid.UUID) -> str:
        """Only before both have accepted. A phone that a push has woken can do this and nothing else."""

        def change(call: m.Call) -> Reason | None:
            return _by_hand(call, me) if call.callee_id == me and call.state not in _ROOM_IS_OPEN else None

        return (await self._change(me, call_id, change)).state

    async def token(self, me: uuid.UUID, call_id: uuid.UUID) -> str:
        """The way into the room, only for the two people of this call, and only while it runs."""
        call = await self.read(me, call_id)
        if call.state not in _ROOM_IS_OPEN:
            raise ApiError(409, "not_now")
        return self._rooms.phone_token(call_id, me)

    async def read(self, me: uuid.UUID, call_id: uuid.UUID) -> m.Call:
        async with self._sessions() as db:
            return await _mine(db, me, call_id)

    async def now_for(self, me: uuid.UUID) -> dict | None:
        """For a phone that connects while it is in a call, or while it rings. Whoever calls knows that it rings."""
        async with self._sessions() as db:
            call = await db.scalar(_open().where(_in_call(me)).order_by(m.Call.created_at.desc()).limit(1))
        if call is None or (call.state == "ringing" and (call.caller_id == me or self._is_hidden(call))):
            return None
        return self._message(call)

    # --- The listener ---

    def listener_came(self) -> None:
        for call_id, one in self._running.items():
            self._invite(call_id, one)

    def heard(self, call_id: uuid.UUID) -> None:
        """The listener began to hear this call, or stopped. Both phones show it."""
        if call_id in self._running:
            self._later(self._heard(call_id))

    async def _heard(self, call_id: uuid.UUID) -> None:
        def count(call: m.Call) -> None:
            if call.state == "connected":
                self._count(call, self._now())

        try:
            call = await self._change(None, call_id, count)
        except ApiError:
            return
        if call.state == "connected":
            self._tell(call)

    def chat_of(self, call_id: uuid.UUID, speaker: uuid.UUID) -> uuid.UUID | None:
        """Where the words of this person belong. None: they are not in this call, or it is over."""
        one = self._running.get(call_id) or self._just_over.get(call_id, (None,))[0]
        return one.conversation_id if one and speaker in one.people and one.state in _ROOM_IS_OPEN else None

    def _count(self, call: m.Call, now: datetime) -> None:
        """The seconds in which nobody checked."""
        running = self._running.get(call.call_id)
        if running is None:
            return
        if not self._listeners.hears_call(call.call_id):
            running.unchecked_since = running.unchecked_since or now
        elif running.unchecked_since is not None:
            call.unchecked_s += max(0.0, (now - running.unchecked_since).total_seconds())
            running.unchecked_since = None

    def _invite(self, call_id: uuid.UUID, one: _Running) -> None:
        """Only after both have accepted, and only where it does not listen yet. One time too many does no harm."""
        if one.state in _ROOM_IS_OPEN and self._listeners.hears_calls and not self._listeners.hears_call(call_id):
            self._later(self._listeners.join(call_id, one.people))

    def _later(self, work: Coroutine[None, None, None]) -> None:
        job = asyncio.create_task(work)
        self._jobs.add(job)
        job.add_done_callback(self._jobs.discard)

    # --- The clock and LiveKit ---

    async def run(self) -> None:
        """Until the server stops."""
        await self._again()
        while True:
            await asyncio.sleep(1)
            await self.look_at_all()

    async def _again(self) -> None:
        """After a restart. What rang for too long is over at once. The others have the full time again."""
        now = self._now()
        while True:
            try:
                async with self._sessions() as db:
                    blocked = exists().where(
                        m.Block.blocker_id == m.Call.callee_id, m.Block.blocked_id == m.Call.caller_id
                    )
                    found = await db.execute(select(m.Call, blocked).where(m.Call.state != "ended"))
                    for call, hidden in found:
                        rings = call.state == "ringing"
                        since = call.created_at if rings else now
                        people = (call.caller_id, call.callee_id)
                        one = _Running(call.state, since, now, rings and hidden, call.conversation_id, people)
                        one.unchecked_since = now if call.state == "connected" else None
                        self._running.setdefault(call.call_id, one)
                return
            except Exception as error:
                log("calls_not_read", level=logging.ERROR, error=error)
                await asyncio.sleep(5)

    async def look_at_all(self) -> None:
        now = self._now()
        self._just_over = {one: over for one, over in self._just_over.items() if over[1] > now}
        for call_id in [call_id for call_id, one in self._running.items() if one.look_at <= now]:
            try:
                await self.look(call_id)
            except ApiError:
                # It is not there any more: its account was deleted.
                self._running.pop(call_id, None)
            except Exception as error:
                # The database is away. It is tried again in a second.
                log("call_not_checked", level=logging.ERROR, error=error, call_id=call_id)

    async def look(self, call_id: uuid.UUID) -> None:
        """Whether this call goes on. Also after each message of LiveKit about it."""
        call = self._running.get(call_id)
        if call is None:
            return
        async with call.one_look:
            # It may have ended while this look waited.
            if self._running.get(call_id) is call:
                await self._look(call_id, call)

    async def _look(self, call_id: uuid.UUID, call: _Running) -> None:
        now = self._now()
        age = now - call.since
        if call.state == "ringing":
            if age >= _RING_TIME:
                await self._over(call_id, "ringing", "missed", now)
        elif call.state == "answered":
            if age >= _NOTICE_TIME:
                await self._over(call_id, "answered", "failed", now)
        else:
            await self._look_into_the_room(call_id, call, now)

    async def _over(self, call_id: uuid.UUID, state: str, why: Reason, at: datetime) -> None:
        """Unless a phone was faster, and the call is not in this [state] any more."""
        await self._change(None, call_id, lambda call: why if call.state == state else None, at)

    async def _look_into_the_room(self, call_id: uuid.UUID, seen: _Running, now: datetime) -> None:
        state = seen.state
        if await self._is_closed(seen.people):
            await self._over(call_id, state, "hung_up", now)
            return
        try:
            inside = len(await self._rooms.inside(call_id))
        except NoRooms:
            inside = 0
        seen.look_at = now + _LOOK_EVERY
        self._invite(call_id, seen)
        if inside >= 2:
            seen.alone_since = None
            if state == "connecting":

                def connect(call: m.Call) -> None:
                    if call.state == "connecting":
                        call.state, call.connected_at = "connected", now
                        self._count(call, now)

                await self._change(None, call_id, connect, begins=True)
        elif state == "connecting":
            seen.look_at = min(seen.look_at, seen.since + _CONNECT_TIME)
            if now >= seen.since + _CONNECT_TIME:
                await self._over(call_id, state, "failed", now)
        else:
            seen.alone_since = since = seen.alone_since or now
            seen.look_at = min(seen.look_at, since + _LOST_TIME)
            if now >= since + _LOST_TIME:
                # It was over when the sound stopped, not when nobody waited any more.
                await self._over(call_id, state, "failed", since)

    async def _is_closed(self, people: tuple[uuid.UUID, uuid.UUID]) -> bool:
        """The team can close an account in the middle of a call, with a program of its own."""
        async with self._sessions() as db:
            closed = m.AccountRow.account_id.in_(people), m.AccountRow.status != "active"
            return bool(await db.scalar(select(exists().where(*closed))))

    # --- What all of them share ---

    async def _change(
        self,
        me: uuid.UUID | None,
        call_id: uuid.UUID,
        change: Callable[[m.Call], Reason | None],
        at: datetime | None = None,
        begins: bool = False,
    ) -> m.Call:
        """[change] moves an open call on, or gives back why it ends. A call that is over stays as it is."""
        async with self._sessions.begin() as db:
            call = await _mine(db, me, call_id, lock=True)
            before = call.state
            if before == "ended":
                return call
            why = change(call)
            if why is not None:
                await self._end(db, call, why, at or self._now())
            elif begins and call.state != before:
                await self._tell_the_engine(db, call, "call_started", call.connected_at)
        if call.state != before:
            self._after(call)
        return call

    async def _tell_the_engine(self, db: AsyncSession, call: m.Call, what: str, at: datetime) -> None:
        mine = m.Conversation.conversation_id == call.conversation_id
        chat = await db.scalar(select(m.Conversation).where(mine).with_for_update())
        chat.last_seq += 1
        now = self._now()
        db.add(
            m.Event(
                event_id=uuid.uuid4(),
                conversation_id=call.conversation_id,
                seq=chat.last_seq,
                channel=what,
                sender_account_id=call.caller_id,
                call_id=call.call_id,
                occurred_at=at,
                received_at=now,
                analysed_at=None if self._worker else now,
                dropped=False,
            )
        )

    async def _end(self, db: AsyncSession, call: m.Call, why: Reason, at: datetime) -> None:
        call.state, call.end_reason, call.ended_at = "ended", why, at
        running = self._running.get(call.call_id)
        if running is not None and running.unchecked_since is not None:
            call.unchecked_s += max(0.0, (at - running.unchecked_since).total_seconds())
        talked = max(0.0, (at - call.connected_at).total_seconds()) if call.connected_at else 0.0
        content = {
            "call_id": str(call.call_id),
            "conversation_id": str(call.conversation_id),
            "from": str(call.caller_id),
            "started_at": call.created_at.timestamp(),
            "duration_s": talked,
            "end_reason": why,
        }

        async def put(who: uuid.UUID) -> uuid.UUID:
            # Only the person who was warned hears of it.
            mine = content | {"warned": call.connected_at is not None and await _was_warned(db, call.call_id, who)}
            return self._queue.put(db, who, "call", mine, self._now())

        if call.connected_at is not None:
            await self._tell_the_engine(db, call, "call_ended", at)
        await put(call.caller_id)
        if not self._is_hidden(call):
            item = await put(call.callee_id)
            if why in _MISSED:
                self._missed[call.call_id] = item

    def _after(self, call: m.Call) -> None:
        """It is saved. Now the others hear of it."""
        self._tell(call)
        if call.connected_at is not None and self._worker is not None:
            self._worker.wake(call.conversation_id)
        if call.state != "ended":
            if running := self._running.get(call.call_id):
                now = self._now()
                running.state, running.since = call.state, now
                running.look_at = now + (_NOTICE_TIME if call.state == "answered" else _LOOK_EVERY)
                if call.state == "connecting":
                    self._invite(call.call_id, running)
            return
        for account_id in (call.caller_id, call.callee_id):
            self._live.news_for(account_id)
        if item := self._missed.pop(call.call_id, None):
            self._pushes.missed_call(call.callee_id, call.conversation_id, item)
        running = self._running.pop(call.call_id, None)
        if running is not None:
            self._just_over[call.call_id] = running, self._now() + timedelta(seconds=LAST_WORDS_S)
        if call.notice_callee_at is not None:
            self._later(self._listeners.leave_call(call.call_id))
            self._later(self._rooms.close(call.call_id))

    def _tell(self, call: m.Call) -> None:
        self._live.send(call.caller_id, self._message(call))
        if not self._is_hidden(call):
            self._live.send(call.callee_id, self._message(call))

    def _ring(self, call: m.Call) -> None:
        """Also a phone that is closed."""
        token = self._tokens.ring_token(call.callee_id, call.call_id, self._now())
        push = Push("EDRAK call", "call", call.conversation_id, call.call_id, token)

        def rings() -> bool:
            running = self._running.get(call.call_id)
            return running is not None and running.state == "ringing"

        self._pushes.ring(call.callee_id, push, rings)

    def _is_hidden(self, call: m.Call) -> bool:
        running = self._running.get(call.call_id)
        return running is not None and running.hidden

    def _message(self, call: m.Call) -> dict:
        message = {
            "type": "call",
            "call_id": str(call.call_id),
            "conversation_id": str(call.conversation_id),
            "state": call.state,
            # Now, not in general (rule R10). Whether a real model checks stands in `parts`.
            "checked": call.state == "connected" and self._listeners.hears_call(call.call_id),
        }
        return message | {"end_reason": call.end_reason} if call.state == "ended" else message


def _by_hand(call: m.Call, me: uuid.UUID) -> Reason:
    """One of the two ends it."""
    if call.state in _ROOM_IS_OPEN:
        return "hung_up"
    if call.caller_id == me:
        return "cancelled"
    return "declined" if call.state == "ringing" else "notice_declined"


def _open():
    return select(m.Call).where(m.Call.state != "ended")


def _in_call(account_id: uuid.UUID):
    return or_(m.Call.caller_id == account_id, m.Call.callee_id == account_id)


def _talks(account_id: uuid.UUID):
    """Not when it only rings there."""
    return or_(m.Call.caller_id == account_id, and_(m.Call.callee_id == account_id, m.Call.state != "ringing"))


async def _was_warned(db: AsyncSession, call_id: uuid.UUID, who: uuid.UUID) -> bool:
    """During this call."""
    seen = (
        select(m.DecisionRow.card_id)
        .join(m.Card, and_(m.Card.card_id == m.DecisionRow.card_id, m.Card.revision == m.DecisionRow.revision))
        .join(m.Event, m.Event.event_id == m.Card.event_id)
        .where(m.Event.call_id == call_id, m.Card.viewer_account_id == who, m.DecisionRow.level != "SAFE")
        .where(m.DecisionRow.level != "CAUTION")
    )
    return bool(await db.scalar(select(seen.exists())))


async def _mine(db: AsyncSession, me: uuid.UUID | None, call_id: uuid.UUID, *, lock: bool = False) -> m.Call:
    """Somebody else's call is the same as no call. Without [me] the server itself asks."""
    question = select(m.Call).where(m.Call.call_id == call_id)
    if me is not None:
        question = question.where(_in_call(me))
    call = await db.scalar(question.with_for_update() if lock else question)
    if call is None:
        raise ApiError(404, "not_found")
    return call


async def _has_blocked(db: AsyncSession, who: uuid.UUID, whom: uuid.UUID) -> bool:
    return bool(await db.scalar(select(exists().where(m.Block.blocker_id == who, m.Block.blocked_id == whom))))
