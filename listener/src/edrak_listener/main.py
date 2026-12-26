"""The program that listens: `uv run python -m edrak_listener.main`.

It connects to the server from outside, so it can run on the computer that has the speech model. The server tells it
into which call to go and gives it the voice notes. Sound and words stay in memory. When the server is away, it leaves
every call.
"""

import asyncio
import contextlib
import json
import os
import sys
import time
import uuid
from pathlib import Path
from urllib.parse import urlsplit

from edrak_ai.interfaces import LiveRecogniser, NoteRecogniser
from edrak_ai.releases import BadRelease, read
from websockets.asyncio.client import ClientConnection, connect
from websockets.exceptions import WebSocketException

from edrak_listener import segments
from edrak_listener.audio import parts_of, sound_of
from edrak_listener.logs import log, set_up_logs
from edrak_listener.room import CallRoom

URL = "ws://127.0.0.1:8000/v1/listener"
_BEAT_S = 3
_LONGEST_WAIT_S = 15
# A voice note has 6 MB at most.
_BIGGEST = 8 * 1024 * 1024


class Ears:
    """The speech model that hears now. With the folder of the releases it is the one of the release that the server
    uses. Without one nothing hears, and the phones show "Not checked", which is true."""

    def __init__(
        self,
        live: LiveRecogniser | None = None,
        notes: NoteRecogniser | None = None,
        releases: Path | None = None,
    ) -> None:
        self.live, self.notes = live, notes
        self._releases = releases
        self._release_id: str | None = None
        self._speech: dict | None = None

    def follow(self, release_id: str | None) -> bool:
        """The server uses this release. True: from now on something else hears. It takes a while."""
        if self._releases is None or release_id == self._release_id:
            return False
        self._release_id, before, self._speech = release_id, self._speech, None
        try:
            release = read(self._releases / release_id) if release_id else None
            self._speech = release and release.speech
            if self._speech == before:
                return False
            # First the old model goes: there may be no room for two.
            self.live = self.notes = None
            if release is not None:
                notes, live = release.recognisers()
                # A stand-in hears nothing by itself.
                self.notes, self.live = (one if one.kind == "real" else None for one in (notes, live))
        except Exception as error:
            self.live = self.notes = self._speech = None
            log("release_not_loaded", error=error)
            if isinstance(error, BadRelease):
                print(error, file=sys.stderr)
        return before is not None or self.live is not None or self.notes is not None


class _SomethingElseHears(Exception):
    """It says hello again, with the other name."""


class Listener:
    """One connection to the server."""

    def __init__(self, socket: ClientConnection, ears: Ears) -> None:
        """Without a recogniser it says so, and gets nothing to hear."""
        self._socket = socket
        self._ears = ears
        self._live, self._notes = ears.live, ears.notes
        self._rooms: dict[uuid.UUID, CallRoom] = {}
        self._out: asyncio.Queue[dict] = asyncio.Queue()
        self._told: list[str] | None = None
        self._ahead = 0.0
        self._tasks: set[asyncio.Task] = set()
        self._one_note = asyncio.Lock()

    async def run(self, key: str, name: str) -> None:
        """Until the connection ends."""
        one = self._live or self._notes
        hello = {
            "type": "hello",
            "service_token": key,
            "listener_id": name,
            "recogniser": one.name if one else None,
            "live": self._live is not None,
            "notes": self._notes is not None,
        }
        await self._socket.send(json.dumps(hello))
        ready = json.loads(await self._socket.recv())
        self._ahead = ready["server_time"] - time.time()
        if await asyncio.to_thread(self._ears.follow, ready["release_id"]):
            raise _SomethingElseHears
        log("connected")
        try:
            async with asyncio.TaskGroup() as all_of_it:
                all_of_it.create_task(self._send())
                all_of_it.create_task(self._beat())
                all_of_it.create_task(self._receive())
        finally:
            for task in self._tasks:
                task.cancel()
            await asyncio.gather(*self._tasks, return_exceptions=True)
            # Nobody is heard without the server.
            await asyncio.gather(*(room.leave() for room in self._rooms.values()))

    async def _send(self) -> None:
        while True:
            await self._socket.send(json.dumps(await self._out.get()))

    async def _beat(self) -> None:
        while True:
            self._tell()
            await asyncio.sleep(_BEAT_S)

    def _tell(self) -> None:
        self._told = sorted(str(call_id) for call_id, room in self._rooms.items() if room.listens)
        self._out.put_nowait({"type": "heartbeat", "calls": self._told, "clock": time.time() + self._ahead})

    def _changed(self) -> None:
        """Whether a call is heard. The phones shall know at once."""
        if self._told != sorted(str(call_id) for call_id, room in self._rooms.items() if room.listens):
            self._tell()

    async def _receive(self) -> None:
        while True:
            message = json.loads(await self._socket.recv())
            match message["type"]:
                case "call.join":
                    self._later(self._join(message))
                case "call.leave":
                    self._later(self._leave(uuid.UUID(message["call_id"])))
                case "note.check":
                    sound = await self._socket.recv(decode=False)
                    self._later(self._note(uuid.UUID(message["note_id"]), sound))

    def _later(self, work) -> None:
        task = asyncio.create_task(work)
        self._tasks.add(task)
        task.add_done_callback(self._tasks.discard)

    async def _join(self, message: dict) -> None:
        call_id = uuid.UUID(message["call_id"])
        before = self._rooms.get(call_id)
        if self._live is None or (before is not None and not before.over):
            # The server asks again while it does not hear that this call is listened to.
            return
        speakers = {name: uuid.UUID(account_id) for name, account_id in message["speakers"].items()}
        room = self._rooms[call_id] = CallRoom(
            call_id, speakers, self._live, self._out.put_nowait, self._changed, self._ahead
        )
        if before is not None:
            await before.leave()
        try:
            await room.enter(message["livekit_url"], message["token"])
            log("call_joined", call_id=call_id)
            if room.over:
                # The call ended while it went in.
                await room.leave()
        except Exception as error:
            log("call_not_joined", error=error, call_id=call_id)
            await room.leave()

    async def _leave(self, call_id: uuid.UUID) -> None:
        if room := self._rooms.pop(call_id, None):
            await room.leave()
            log("call_left", call_id=call_id)

    async def _note(self, note_id: uuid.UUID, note: bytes) -> None:
        done: dict = {"type": "note.done", "note_id": str(note_id)}
        try:
            if self._notes is None:
                raise RuntimeError
            async with self._one_note:
                begin, count = time.time() + self._ahead, 0
                for offset, part in parts_of(await asyncio.to_thread(sound_of, note)):
                    heard = await asyncio.to_thread(self._notes.recognise, part)
                    count += 1
                    self._out.put_nowait(segments.of_note(note_id, count, heard, begin, offset))
            done["parts"] = count
        except Exception as error:
            log("note_not_heard", error=error, note_id=note_id)
            done["failed"] = True
        self._out.put_nowait(done)


def _safe(url: str) -> bool:
    """Words travel here, so without TLS only inside this computer."""
    parts = urlsplit(url)
    return parts.scheme == "wss" or (parts.scheme == "ws" and parts.hostname in ("127.0.0.1", "localhost", "::1"))


async def listen(url: str, key: str, name: str, ears: Ears) -> None:
    """For ever. A server that is away is tried again."""
    if not _safe(url):
        raise ValueError("The address of the server must begin with wss://")
    wait = 1.0
    while True:
        began = time.monotonic()
        try:
            # Its words must not go through a stranger's computer.
            async with connect(url, max_size=_BIGGEST, proxy=None, open_timeout=10) as socket:
                await Listener(socket, ears).run(key, name)
        except* _SomethingElseHears:
            wait = 0.1
        except* (OSError, TimeoutError, WebSocketException) as errors:
            log("server_away", error=errors.exceptions[0])
        if time.monotonic() - began > _LONGEST_WAIT_S:
            wait = 1.0
        await asyncio.sleep(wait)
        wait = min(wait * 2, _LONGEST_WAIT_S)


def key_and_url() -> tuple[str, str]:
    return os.environ.get("EDRAK_LISTENER_KEY", ""), os.environ.get("EDRAK_LISTENER_URL", URL)


def main() -> None:
    set_up_logs()
    key, url = key_and_url()
    if not key:
        sys.exit("EDRAK_LISTENER_KEY is not set.")
    folder = os.environ.get("EDRAK_RELEASES_DIR", "")
    ears = Ears(releases=Path(folder) if folder else None)
    with contextlib.suppress(KeyboardInterrupt):
        asyncio.run(listen(url, key, f"listener-{uuid.uuid4().hex[:8]}", ears))


if __name__ == "__main__":
    main()
