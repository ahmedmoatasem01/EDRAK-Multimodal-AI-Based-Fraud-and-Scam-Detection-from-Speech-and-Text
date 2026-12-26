"""One call. The listener is in its room, hidden, hears each of the two people on their own, and says nothing."""

import asyncio
import contextlib
import time
import uuid
from collections.abc import Callable

from edrak_ai.interfaces import LiveRecogniser
from livekit import rtc

from edrak_listener import segments
from edrak_listener.audio import BYTES_PER_S, RATE
from edrak_listener.logs import log

_FINISH_S = 5

# The model gets the sound in pieces of this length, or longer ones when it is slow.
_PIECE_S = 0.2
# With more sound than this waiting, a warning would come too late: the call counts as not checked.
_BEHIND_S = 10
# More is thrown away, the oldest first.
_MOST_S = 30
_CONNECT_S = 10
# Of one person. The app brings one, and for a moment two when it comes back. More would only keep the model busy.
MOST_MICROPHONES = 3


class Speaker:
    """One microphone. It goes from LiveKit to the speech model, and nowhere else."""

    def __init__(self, track: rtc.Track, start: Callable[[], object], heard: Callable[[str, object, float], None]):
        self._sound = rtc.AudioStream(track, sample_rate=RATE, num_channels=1)
        self._start = start
        self._heard = heard
        self._waiting = bytearray()
        self._more = asyncio.Event()
        self._works = True
        self._last_at = time.time()
        self._ended = False
        self._collects = asyncio.create_task(self._collect())
        self._recognises = asyncio.create_task(self._recognise())

    @property
    def listens(self) -> bool:
        return self._works and len(self._waiting) < _BEHIND_S * BYTES_PER_S

    async def stop(self) -> None:
        """What was said last still counts."""
        self._collects.cancel()
        self._ended = True
        self._more.set()
        await asyncio.wait({self._recognises}, timeout=_FINISH_S)
        self._recognises.cancel()
        await asyncio.gather(self._collects, self._recognises, return_exceptions=True)
        self._waiting.clear()
        await self._sound.aclose()

    async def _collect(self) -> None:
        async for event in self._sound:
            self._waiting += event.frame.data.tobytes()
            self._last_at = time.time()
            too_many = len(self._waiting) - _MOST_S * BYTES_PER_S
            if too_many > 0:
                del self._waiting[:too_many]
            self._more.set()

    async def _recognise(self) -> None:
        while not self._ended:
            name, fed = uuid.uuid4().hex[:8], 0
            try:
                stream = await asyncio.to_thread(self._start)
                last = False
                while not last:
                    piece = await self._next()
                    at, last = self._last_at, self._ended
                    fed += len(piece)
                    found = await asyncio.to_thread(stream.feed, piece) if piece else []
                    if last:
                        found += await asyncio.to_thread(stream.finish)
                    for one in found:
                        # Words count from the first sound of this stream.
                        self._heard(name, one, at - fed / BYTES_PER_S)
                    self._works = True
            except Exception as error:
                self._works = False
                log("not_recognised", error=error)
                await asyncio.sleep(1)

    async def _next(self) -> bytes:
        while len(self._waiting) < _PIECE_S * BYTES_PER_S and not self._ended:
            self._more.clear()
            await self._more.wait()
        piece = bytes(self._waiting)
        self._waiting.clear()
        return piece


class CallRoom:
    def __init__(
        self,
        call_id: uuid.UUID,
        speakers: dict[str, uuid.UUID],
        recogniser: LiveRecogniser,
        say: Callable[[dict], None],
        changed: Callable[[], None],
        ahead: float,
    ) -> None:
        """[speakers]: LiveKit's name to the account. [ahead]: what the server's clock is ahead of this one."""
        self.call_id = call_id
        self._people = speakers
        self._recogniser = recogniser
        self._say = say
        self._changed = changed
        self._ahead = ahead
        # By the id of the microphone. The other phone plays all that somebody brings, so all of them are heard. With
        # only the newest one, a changed app could hide its voice behind a silent one.
        self._speakers: dict[str, tuple[str, Speaker]] = {}
        # Microphones that are too many. While there are any, this call is not checked.
        self._unheard: set[str] = set()
        self._jobs: set[asyncio.Task[None]] = set()
        self._room = rtc.Room()
        self._room.on("track_subscribed", self._came)
        self._room.on("track_unsubscribed", self._went)
        self._room.on("connection_state_changed", lambda _: changed())
        self.over = False

    @property
    def listens(self) -> bool:
        """Both people are heard now."""
        return (
            not self.over
            and self._room.connection_state == rtc.ConnectionState.CONN_CONNECTED
            and not self._unheard
            and {name for name, _ in self._speakers.values()} == self._people.keys()
            and all(one.listens for _, one in self._speakers.values())
        )

    async def enter(self, url: str, token: str) -> None:
        await self._room.connect(url, token, rtc.RoomOptions(connect_timeout=_CONNECT_S))
        self._room.on("disconnected", lambda _: self._lost())

    async def leave(self) -> None:
        self.over = True
        speakers = [one.stop() for _, one in self._speakers.values()]
        self._speakers.clear()
        await asyncio.gather(*speakers, *self._jobs, return_exceptions=True)
        with contextlib.suppress(Exception):
            await self._room.disconnect()

    def _lost(self) -> None:
        """LiveKit closed the room, or could not be reached again. The server asks again while the call goes on."""
        self.over = True
        self._changed()

    def _came(self, track: rtc.Track, _: rtc.RemoteTrackPublication, who: rtc.RemoteParticipant) -> None:
        name = who.identity
        if track.kind != rtc.TrackKind.KIND_AUDIO or name not in self._people or self.over:
            return
        if sum(name == other for other, _ in self._speakers.values()) >= MOST_MICROPHONES:
            self._unheard.add(track.sid)
            self._changed()
            return
        account_id = self._people[name]

        def heard(stream: str, one, begin: float) -> None:
            self._say(segments.of_call(self.call_id, account_id, stream, one, begin + self._ahead))

        self._speakers[track.sid] = name, Speaker(track, lambda: self._recogniser.start(str(account_id)), heard)
        self._changed()

    def _went(self, track: rtc.Track, _: rtc.RemoteTrackPublication, __: rtc.RemoteParticipant) -> None:
        self._unheard.discard(track.sid)
        if gone := self._speakers.pop(track.sid, None):
            self._later(gone[1].stop())
        self._changed()

    def _later(self, work) -> None:
        job = asyncio.create_task(work)
        self._jobs.add(job)
        job.add_done_callback(self._jobs.discard)
