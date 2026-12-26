"""Task 7.8: the listener itself. LiveKit is real, the sound is real, and the server is played by this file."""

import asyncio
import contextlib
import io
import json
import logging
import math
import os
import sys
import time
import traceback
import uuid
from collections.abc import AsyncIterator, Awaitable, Callable
from pathlib import Path

import av
import numpy as np
import pytest
from edrak_ai.interfaces import LiveSegment
from edrak_ai.registry import Slots
from edrak_ai.standins.speech import TypedNoteRecogniser, transcript_of
from edrak_listener import audio, main, room
from edrak_server.config import Settings
from edrak_server.services.livekit import Rooms
from jsonschema import Draft202012Validator
from livekit import rtc
from referencing import Registry, Resource
from websockets.asyncio.server import serve

URL = os.environ.get("EDRAK_TEST_LIVEKIT_URL")
CONTRACTS = Path(__file__).parents[2] / "contracts"
_SCHEMAS = [json.loads(one.read_text("utf-8")) for one in CONTRACTS.glob("*.schema.json")]
_REGISTRY = Registry().with_resources((one["$id"], Resource.from_contents(one)) for one in _SCHEMAS)
_ID = next(one["$id"] for one in _SCHEMAS if "listener_message" in one["$defs"])
SENT = Draft202012Validator({"$ref": f"{_ID}#/$defs/listener_message"}, registry=_REGISTRY)
AHEAD = 1000

# Every file that Python opens to write while the listener works.
_written: list[str] = []
_watching = False


def _watch(event: str, args: tuple) -> None:
    if _watching and event == "open" and isinstance(args[1], str) and set(args[1]) & set("wax+"):
        # Pytest keeps what is printed in files of its own.
        if not any("_pytest" in one.filename and "capture" in one.filename for one in traceback.extract_stack()[-8:]):
            _written.append(str(args[0]))


sys.addaudithook(_watch)


@pytest.fixture(autouse=True)
def nothing_is_written(tmp_path, monkeypatch):
    """No sound and no word reaches the disk or the log."""
    global _watching
    for name in ("TMP", "TEMP", "TMPDIR"):
        monkeypatch.setenv(name, str(tmp_path))
    monkeypatch.setattr("tempfile.tempdir", str(tmp_path))
    # On a new computer Python keeps what it compiled when something is imported late. That is no sound and no word.
    monkeypatch.setattr(sys, "dont_write_bytecode", True)
    _written.clear()
    _watching = True
    yield
    _watching = False
    assert _written == []
    assert list(tmp_path.iterdir()) == []


@pytest.fixture
def livekit() -> str:
    if not URL:
        assert not os.environ.get("CI"), "CI must set EDRAK_TEST_LIVEKIT_URL"
        pytest.skip("EDRAK_TEST_LIVEKIT_URL is not set")
    return URL


class Server:
    """What it is told, and what it says."""

    def __init__(self) -> None:
        self.told: list[dict] = []
        self.sockets: list = []
        self.port = 0

    async def talk(self, socket) -> None:
        hello = json.loads(await socket.recv())
        await socket.send(json.dumps({"type": "ready", "server_time": time.time() + AHEAD}))
        self.told.append(hello)
        self.sockets.append(socket)
        async for line in socket:
            message = json.loads(line)
            assert not [error.message for error in SENT.iter_errors(message)]
            self.told.append(message)

    def last_calls(self) -> list[str] | None:
        return next((one["calls"] for one in reversed(self.told) if one["type"] == "heartbeat"), None)

    def of(self, kind: str) -> list[dict]:
        return [one for one in self.told if one["type"] == kind]


async def soon(what: Callable[[], object], seconds: float = 8) -> None:
    async with asyncio.timeout(seconds):
        while not what():
            await asyncio.sleep(0.05)


@contextlib.asynccontextmanager
async def listening(live=None, notes=None) -> AsyncIterator[Server]:
    server = Server()
    async with serve(server.talk, "127.0.0.1", 0) as door:
        server.port = door.sockets[0].getsockname()[1]
        url = f"ws://127.0.0.1:{server.port}/v1/listener"
        program = asyncio.create_task(main.listen(url, "key", "test", live, notes))
        await soon(lambda: server.sockets)
        try:
            yield server
        finally:
            program.cancel()
            await asyncio.gather(program, return_exceptions=True)


def run(work: Callable[[], Awaitable[None]]) -> None:
    asyncio.run(work())


# --- Voice notes ---


def note(seconds: float, tone: int = 440, codec: str = "aac") -> bytes:
    """As the app records it: AAC in .m4a, one channel, 16 kHz."""
    out = io.BytesIO()
    with av.open(out, "w", format="ipod") as file:
        stream = file.add_stream(codec, rate=audio.RATE, layout="mono", bit_rate=32_000)
        wave = 0.4 * np.sin(2 * np.pi * tone * np.arange(int(seconds * audio.RATE)) / audio.RATE)
        for begin in range(0, len(wave), 1024):
            piece = wave[begin : begin + 1024].astype("f4").reshape(1, -1)
            frame = av.AudioFrame.from_ndarray(piece, format="fltp", layout="mono")
            frame.sample_rate, frame.pts = audio.RATE, begin
            file.mux(stream.encode(frame))
        file.mux(stream.encode(None))
    return out.getvalue()


def pitch(sound: bytes) -> float:
    wave = np.frombuffer(sound, "<i2").astype(float)
    return float(np.argmax(np.abs(np.fft.rfft(wave))) * audio.RATE / len(wave))


def test_the_sound_of_a_note():
    sound = audio.sound_of(note(65))
    assert abs(len(sound) / audio.BYTES_PER_S - 65) < 0.2
    assert abs(pitch(sound) - 440) < 2
    parts = list(audio.parts_of(sound))
    assert [round(len(one) / audio.BYTES_PER_S) for one in parts] == [30, 30, 5]


@pytest.mark.parametrize("bad", [b"", b"no sound at all", b"\0\0\0\x18ftypM4A " + b"x" * 500])
def test_what_is_no_note(bad):
    with pytest.raises(audio.BadSound):
        audio.sound_of(bad)


def test_only_the_kind_of_sound_that_the_app_records():
    with pytest.raises(audio.BadSound):
        audio.sound_of(note(2, codec="alac"))


def test_a_note_that_unpacks_to_hours_is_refused(monkeypatch):
    monkeypatch.setattr(audio, "_LONGEST_S", 3)
    with pytest.raises(audio.BadSound):
        audio.sound_of(note(5))


def test_a_note_goes_to_the_listener_and_back():
    async def go() -> None:
        typed = TypedNoteRecogniser()
        typed.say("send the code")
        async with listening(notes=typed) as server:
            hello = server.told[0]
            assert (hello["live"], hello["notes"], hello["recogniser"]) == (False, True, "typed-words")
            for sound in (note(2), b"broken"):
                ids = {"note_id": str(uuid.uuid4()), "event_id": str(uuid.uuid4())}
                await server.sockets[0].send(json.dumps({"type": "note.check"} | ids))
                await server.sockets[0].send(sound)
                await soon(lambda ids=ids: any(one["note_id"] == ids["note_id"] for one in server.of("note.done")))
            [heard] = server.of("segment")
            assert [one["w"] for one in heard["words"]] == ["send", "the", "code"]
            assert abs(heard["start_at"] - time.time() - AHEAD) < 5
            good, bad = server.of("note.done")
            assert (good.get("parts"), bad.get("failed")) == (1, True)

    run(go)


# --- Calls ---


class Ears:
    """A speech model for the test: it keeps what it was given, and says one word for each second."""

    name = "test-ears"
    kind = "real"

    def __init__(self) -> None:
        self.sound: dict[str, bytearray] = {}
        self.broken = False
        self.finished: list[str] = []

    def start(self, speaker: str):
        ears, heard = self, self.sound.setdefault(speaker, bytearray())

        class Stream:
            words = 0

            def feed(self, pcm: bytes) -> list[LiveSegment]:
                if ears.broken:
                    raise RuntimeError("a word that must not stand in a log")
                heard.extend(pcm)
                if len(heard) < (self.words + 1) * audio.BYTES_PER_S:
                    return []
                self.words += 1
                return [LiveSegment(str(self.words), True, transcript_of("tone", len(heard) / audio.BYTES_PER_S))]

            def finish(self) -> list[LiveSegment]:
                ears.finished.append(speaker)
                return []

        return Stream()


@contextlib.asynccontextmanager
async def person(url: str, token: str, tone: int) -> AsyncIterator[rtc.Room]:
    """Somebody in a room, whose voice is one tone."""
    phone, source = rtc.Room(), rtc.AudioSource(48_000, 1)
    await phone.connect(url, token)
    track = rtc.LocalAudioTrack.create_audio_track("microphone", source)
    await phone.local_participant.publish_track(
        track, rtc.TrackPublishOptions(source=rtc.TrackSource.SOURCE_MICROPHONE)
    )

    async def speak() -> None:
        at = 0
        while True:
            wave = [int(12_000 * math.sin(2 * math.pi * tone * (at + i) / 48_000)) for i in range(480)]
            at += 480
            await source.capture_frame(rtc.AudioFrame(np.array(wave, "<i2").tobytes(), 48_000, 1, 480))

    voice = asyncio.create_task(speak())
    try:
        yield phone
    finally:
        voice.cancel()
        await phone.disconnect()


def test_a_call(livekit, capfd, caplog):
    async def go() -> None:
        rooms, call_id, ears = Rooms(Settings()), uuid.uuid4(), Ears()
        sara, omar = uuid.uuid4(), uuid.uuid4()
        await rooms.open(call_id)

        def join() -> str:
            message = {
                "type": "call.join",
                "call_id": str(call_id),
                "livekit_url": livekit,
                "token": rooms.listener_token(call_id),
                "speakers": {str(one): str(one) for one in (sara, omar)},
            }
            return json.dumps(message)

        try:
            async with (
                listening(live=ears) as server,
                person(livekit, rooms.phone_token(call_id, sara), 440) as phone,
            ):
                await server.sockets[0].send(join())
                await soon(lambda: str(sara) in ears.sound)
                await asyncio.sleep(0.5)
                assert server.last_calls() == [], "only one of the two is there"
                async with person(livekit, rooms.phone_token(call_id, omar), 1000):
                    await soon(lambda: server.last_calls() == [str(call_id)])
                    # A second time changes nothing.
                    await server.sockets[0].send(join())
                    await soon(lambda: len(server.of("segment")) >= 6)
                    # Nobody sees it.
                    assert set(phone.remote_participants) == {str(omar)}
                    assert await rooms.inside(call_id) == {sara, omar}
                    # Each one on their own, 16 kHz.
                    for who, tone in ((sara, 440), (omar, 1000)):
                        sound = bytes(ears.sound[str(who)][-audio.BYTES_PER_S :])
                        assert abs(pitch(sound) - tone) < 5
                    said = server.of("segment")
                    assert {one["speaker"] for one in said} == {str(sara), str(omar)}
                    assert len({one["segment_id"] for one in said}) == len(said)
                    assert all(abs(one["end_at"] - time.time() - AHEAD) < 6 for one in said)

                    # The model breaks, and comes back.
                    ears.broken = True
                    await soon(lambda: server.last_calls() == [])
                    ears.broken = False
                    await soon(lambda: server.last_calls() == [str(call_id)])

                    # The server is away: nobody listens. The two still talk.
                    await server.sockets[0].close()
                    await soon(lambda: len(server.sockets) == 2)
                    before = {who: len(sound) for who, sound in ears.sound.items()}
                    await asyncio.sleep(0.6)
                    assert {who: len(sound) for who, sound in ears.sound.items()} == before
                    assert await rooms.inside(call_id) == {sara, omar}
                    assert phone.connection_state == rtc.ConnectionState.CONN_CONNECTED

                    ears.finished.clear()
                    await server.sockets[1].send(join())
                    await soon(lambda: server.last_calls() == [str(call_id)])
                # One of them has gone.
                await soon(lambda: server.last_calls() == [])
                # The end of the sound comes a moment after that.
                await soon(lambda: ears.finished)
                assert ears.finished == [str(omar)]
                await server.sockets[1].send(json.dumps({"type": "call.leave", "call_id": str(call_id)}))
                await soon(lambda: str(sara) in ears.finished)
        finally:
            await rooms.close(call_id)
            await rooms.aclose()

    caplog.set_level(logging.DEBUG, "edrak_listener")
    run(go)
    ours = [one for one in caplog.records if one.name == "edrak_listener"]
    assert {"call_joined", "not_recognised", "server_away", "call_left"} <= {one.msg for one in ours}
    printed = capfd.readouterr()
    assert not [one for one in (*(str(vars(line)) for line in ours), printed.out, printed.err) if "word" in one]


def test_a_second_microphone_hides_nothing(livekit):
    """A changed app can bring more than one. The other phone plays all of them, so all of them are heard (task 8.8)."""

    async def go() -> None:
        rooms, call_id, ears = Rooms(Settings()), uuid.uuid4(), Ears()
        sara, omar = uuid.uuid4(), uuid.uuid4()
        await rooms.open(call_id)
        join = {
            "type": "call.join",
            "call_id": str(call_id),
            "livekit_url": livekit,
            "token": rooms.listener_token(call_id),
            "speakers": {str(one): str(one) for one in (sara, omar)},
        }

        def loud() -> int:
            """How much was heard of Omar that is not silence."""
            return int(np.count_nonzero(np.abs(np.frombuffer(bytes(ears.sound[str(omar)]), "<i2")) > 1_000))

        try:
            async with (
                listening(live=ears) as server,
                person(livekit, rooms.phone_token(call_id, sara), 440),
                person(livekit, rooms.phone_token(call_id, omar), 1000) as phone,
            ):
                await server.sockets[0].send(json.dumps(join))
                await soon(lambda: server.last_calls() == [str(call_id)])
                more = []
                for _ in range(room.MOST_MICROPHONES):
                    silence = rtc.LocalAudioTrack.create_audio_track("more", rtc.AudioSource(48_000, 1))
                    options = rtc.TrackPublishOptions(source=rtc.TrackSource.SOURCE_MICROPHONE)
                    more.append(await phone.local_participant.publish_track(silence, options))
                    if len(more) == 1:
                        await asyncio.sleep(1)
                        before = loud()
                        await asyncio.sleep(1)
                        assert loud() > before + audio.RATE / 4
                        assert server.last_calls() == [str(call_id)]
                # More than anybody needs: then nobody says that this call is checked.
                await soon(lambda: server.last_calls() == [])
                await phone.local_participant.unpublish_track(more[-1].sid)
                await soon(lambda: server.last_calls() == [str(call_id)])
        finally:
            await rooms.close(call_id)
            await rooms.aclose()

    run(go)


def test_too_much_sound_waits(monkeypatch):
    """A slow computer: a warning would come too late, so the call counts as not checked."""
    one = room.Speaker.__new__(room.Speaker)
    one._works, one._waiting = True, bytearray(9 * audio.BYTES_PER_S)
    assert one.listens
    one._waiting += bytes(2 * audio.BYTES_PER_S)
    assert not one.listens


# --- The program ---


def test_only_with_tls_outside_of_this_computer():
    assert main._safe("wss://api.example.com/v1/listener")
    assert main._safe("ws://127.0.0.1:8000/v1/listener")
    assert not main._safe("ws://192.168.1.5:8000/v1/listener")
    assert not main._safe("http://127.0.0.1/")


def test_stand_ins_hear_nothing_by_themselves(monkeypatch):
    given = []

    async def listen(url, key, name, live, notes) -> None:
        given.extend((live, notes))

    monkeypatch.setenv("EDRAK_LISTENER_KEY", "key")
    monkeypatch.setattr(main, "listen", listen)
    monkeypatch.setattr(main, "set_up_logs", lambda: None)
    main.main()
    assert Slots().speech_calls.kind == "stand-in"
    assert given == [None, None]


def test_a_line_of_the_log(capfd):
    main.set_up_logs()
    call_id = uuid.uuid4()
    main.log("call_not_joined", error=ValueError("send the code"), call_id=call_id)
    logging.getLogger("websockets.client").warning("send the code")
    lines = [json.loads(one) for one in capfd.readouterr().err.splitlines()]
    assert (lines[0]["event"], lines[0]["call_id"], lines[0]["error"]) == (
        "call_not_joined",
        str(call_id),
        "ValueError",
    )
    assert lines[1]["package"] == "websockets.client"
    assert "send the code" not in str(lines)
