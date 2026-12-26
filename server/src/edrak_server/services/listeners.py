"""The program that listens (Appendix C, "Listener"). It connects from outside, so it can run where the speech model is.

It gets the sound of a voice note from memory and answers with words. Into a call it goes by itself, with a token that
opens only this one room, and says every 3 seconds which calls it hears. Its words are raw, so nothing here logs or
stores them: they go to the engine, which masks them first.
"""

import asyncio
import uuid
from collections.abc import Awaitable, Callable, Iterable, Sequence
from dataclasses import dataclass, field

from edrak_ai.interfaces import Transcript

from edrak_server.logging import log
from edrak_server.services.livekit import Rooms


@dataclass
class _Waiting:
    parts: dict[int, Transcript] = field(default_factory=dict, repr=False)
    answer: asyncio.Future[int | None] = field(default_factory=lambda: asyncio.get_running_loop().create_future())


class Listener:
    """One connection of it."""

    def __init__(
        self,
        send: Callable[[dict, bytes | None], Awaitable[None]],
        *,
        recogniser: str | None,
        live: bool,
        notes: bool,
        host: str = "",
    ) -> None:
        """[send] sends a message, and right behind it the sound, if there is one. [host]: the name under which it
        found the server."""
        self.recogniser = recogniser
        # Without a speech model it can hear nothing, whatever it says.
        self.live, self.notes = live and recogniser is not None, notes and recogniser is not None
        self.host = host
        # The calls in which it hears both people, as it said last.
        self.calls: frozenset[uuid.UUID] = frozenset()
        self._send = send
        self._one_at_a_time = asyncio.Lock()
        self._waiting: dict[uuid.UUID, _Waiting] = {}
        self.replaced = asyncio.Event()

    async def tell(self, message: dict) -> None:
        async with self._one_at_a_time:
            await self._send(message, None)

    async def hear(self, note_id: uuid.UUID, event_id: uuid.UUID, sound: bytes) -> Sequence[Transcript] | None:
        """The words of each part. None: it could not."""
        waiting = self._waiting[note_id] = _Waiting()
        try:
            async with self._one_at_a_time:
                await self._send({"type": "note.check", "note_id": str(note_id), "event_id": str(event_id)}, sound)
            count = await waiting.answer
        finally:
            del self._waiting[note_id]
        if not count or sorted(waiting.parts) != list(range(1, count + 1)):
            # Also when a part is missing: a note is checked as a whole, or it is not checked.
            return None
        return [waiting.parts[n] for n in range(1, count + 1)]

    def part(self, note_id: uuid.UUID, part: int, transcript: Transcript) -> None:
        waiting = self._waiting.get(note_id)
        if waiting is not None:
            waiting.parts[part] = transcript

    def done(self, note_id: uuid.UUID, parts: int | None) -> None:
        """[parts] is None when it failed."""
        waiting = self._waiting.get(note_id)
        if waiting is not None and not waiting.answer.done():
            waiting.answer.set_result(parts)

    def gone(self) -> None:
        for note_id in list(self._waiting):
            self.done(note_id, None)


class Listeners:
    """The one that is connected now. A new one takes the place of the old one."""

    def __init__(
        self,
        wait_s: float,
        rooms: Rooms,
        *,
        changed: Callable[[], None] = lambda: None,
        came: Callable[[], None] = lambda: None,
        heard: Callable[[uuid.UUID], None] = lambda _: None,
    ) -> None:
        """[changed]: another one is here, or none. [came]: it wants to know in which calls people talk. [heard]: it
        began to hear this call, or stopped."""
        self._wait_s = wait_s
        self._rooms = rooms
        self._changed, self._came, self._heard = changed, came, heard
        self._here: Listener | None = None
        # The folder of the release in use, and its speech model.
        self.release_id: str | None = None
        self._speech: dict | None = None

    @property
    def hears_notes(self) -> bool:
        return self._here is not None and self._here.notes

    @property
    def recogniser(self) -> str | None:
        """The speech model that hears now."""
        return self._here.recogniser if self._here is not None else None

    @property
    def hears_calls(self) -> bool:
        return self._here is not None and self._here.live

    def hears_call(self, call_id: uuid.UUID) -> bool:
        """Both people of this call, now."""
        return self._here is not None and call_id in self._here.calls

    def use(self, release_id: str | None, speech: dict | None) -> None:
        """Another speech model: the listener comes again and gets to know its release. Calls go on, and show "Not
        checked" until it hears again. With the same one it goes on listening."""
        self.release_id = release_id
        if speech != self._speech:
            self._speech = speech
            if self._here is not None:
                self._here.replaced.set()

    def enter(self, one: Listener) -> None:
        before, self._here = self._here, one
        self._changed()
        if before is not None:
            before.gone()
            before.replaced.set()
            self._tell_of(before.calls)
        self._came()

    def leave(self, one: Listener) -> None:
        one.gone()
        if self._here is one:
            self._here = None
            self._changed()
            self._tell_of(one.calls)

    def beat(self, one: Listener, calls: Iterable[uuid.UUID]) -> None:
        now = frozenset(calls) if one.live else frozenset()
        before, one.calls = one.calls, now
        if self._here is one:
            self._tell_of(before ^ now)

    def _tell_of(self, calls: Iterable[uuid.UUID]) -> None:
        for call_id in calls:
            self._heard(call_id)

    async def join(self, call_id: uuid.UUID, people: Iterable[uuid.UUID]) -> None:
        """Both have accepted the notice (rule R3). LiveKit knows a person by the id of the account."""
        here = self._here
        if here is not None and here.live:
            message = {
                "type": "call.join",
                "call_id": str(call_id),
                "livekit_url": self._rooms.url(here.host),
                "token": self._rooms.listener_token(call_id),
                "speakers": {str(one): str(one) for one in people},
            }
            await here.tell(message)

    async def leave_call(self, call_id: uuid.UUID) -> None:
        here = self._here
        if here is not None and here.live:
            await here.tell({"type": "call.leave", "call_id": str(call_id)})

    async def hear(self, note_id: uuid.UUID, event_id: uuid.UUID, sound: bytes) -> Sequence[Transcript] | None:
        """The words of a voice note, part by part. None when nobody listens, or not in time."""
        here = self._here
        if here is None or not here.notes:
            return None
        try:
            async with asyncio.timeout(self._wait_s):
                return await here.hear(note_id, event_id, sound)
        except TimeoutError:
            log("note_not_heard_in_time", note_id=note_id)
            return None
