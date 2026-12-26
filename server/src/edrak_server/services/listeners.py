"""The program that listens (Appendix C, "Listener"). It connects from outside, so it can run where the speech model is.

It gets the sound of a voice note from memory and answers with words. They are raw, so nothing here logs or stores them:
they go to the engine, which masks them first.
"""

import asyncio
import uuid
from collections.abc import Awaitable, Callable, Sequence
from dataclasses import dataclass, field

from edrak_ai.interfaces import Transcript

from edrak_server.logging import log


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
    ) -> None:
        """[send] sends a message, and right behind it the sound, if there is one."""
        self.recogniser = recogniser
        # Without a speech model it can hear nothing, whatever it says.
        self.live, self.notes = live and recogniser is not None, notes and recogniser is not None
        self._send = send
        self._one_at_a_time = asyncio.Lock()
        self._waiting: dict[uuid.UUID, _Waiting] = {}
        self.replaced = asyncio.Event()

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

    def __init__(self, wait_s: float, changed: Callable[[], None] = lambda: None) -> None:
        """[changed]: another one is here, or none."""
        self._wait_s = wait_s
        self._changed = changed
        self._here: Listener | None = None

    @property
    def hears_notes(self) -> bool:
        return self._here is not None and self._here.notes

    @property
    def recogniser(self) -> str | None:
        """The speech model that hears now."""
        return self._here.recogniser if self._here is not None else None

    def enter(self, one: Listener) -> None:
        before, self._here = self._here, one
        self._changed()
        if before is not None:
            before.gone()
            before.replaced.set()

    def leave(self, one: Listener) -> None:
        one.gone()
        if self._here is one:
            self._here = None
            self._changed()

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
