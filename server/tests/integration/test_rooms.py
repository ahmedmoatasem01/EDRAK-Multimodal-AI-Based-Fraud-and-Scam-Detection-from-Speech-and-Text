"""Task 7.1: the rooms of the calls, with a real LiveKit and real sound."""

import asyncio
import base64
import hashlib
import math
import os
import uuid
from collections.abc import AsyncIterator, Awaitable, Callable
from contextlib import asynccontextmanager
from itertools import pairwise

import pytest
from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.services.livekit import Rooms
from livekit import api, rtc

URL = os.environ.get("EDRAK_TEST_LIVEKIT_URL")
RATE = 16_000
STEP = RATE // 100


@pytest.fixture
def livekit() -> str:
    if not URL:
        assert not os.environ.get("CI"), "CI must set EDRAK_TEST_LIVEKIT_URL"
        pytest.skip("EDRAK_TEST_LIVEKIT_URL is not set")
    return URL


def run(work: Callable[[Rooms], Awaitable[None]]) -> None:
    async def go() -> None:
        rooms = Rooms(Settings())
        try:
            await work(rooms)
        finally:
            await rooms.aclose()

    asyncio.run(go())


@asynccontextmanager
async def inside(url: str, token: str) -> AsyncIterator[rtc.Room]:
    room = rtc.Room()
    await room.connect(url, token, rtc.RoomOptions(connect_timeout=5))
    try:
        yield room
    finally:
        await room.disconnect()


async def speaks(room: rtc.Room, tone: int) -> asyncio.Task[None]:
    """A sound of [tone] Hz comes out of this microphone, until the task is cancelled."""
    source = rtc.AudioSource(RATE, 1)
    track = rtc.LocalAudioTrack.create_audio_track("microphone", source)
    await room.local_participant.publish_track(track, rtc.TrackPublishOptions(source=rtc.TrackSource.SOURCE_MICROPHONE))

    async def play() -> None:
        at = 0
        while True:
            wave = [int(12_000 * math.sin(2 * math.pi * tone * (at + i) / RATE)) for i in range(STEP)]
            at += STEP
            sound = b"".join(one.to_bytes(2, "little", signed=True) for one in wave)
            await source.capture_frame(rtc.AudioFrame(sound, RATE, 1, STEP))

    return asyncio.create_task(play())


def heard(room: rtc.Room) -> asyncio.Queue[tuple[str, rtc.Track]]:
    tracks: asyncio.Queue[tuple[str, rtc.Track]] = asyncio.Queue()
    room.on("track_subscribed", lambda track, _, who: tracks.put_nowait((who.identity, track)))
    return tracks


async def tone_of(track: rtc.Track) -> int:
    """Counts how often the wave goes up through zero in half a second."""
    stream = rtc.AudioStream(track, sample_rate=RATE, num_channels=1)
    wave: list[int] = []
    async for event in stream:
        wave += event.frame.data
        if len(wave) > RATE:
            break
    await stream.aclose()
    end = wave[-RATE // 2 :]
    return 2 * sum(a < 0 <= b for a, b in pairwise(end))


def test_two_people_and_the_listener_hear_each_other(livekit):
    async def work(rooms: Rooms) -> None:
        call, sara, omar = uuid.uuid4(), uuid.uuid4(), uuid.uuid4()
        await rooms.open(call)
        async with (
            inside(livekit, rooms.phone_token(call, sara)) as of_sara,
            inside(livekit, rooms.phone_token(call, omar)) as of_omar,
            inside(livekit, rooms.listener_token(call)) as listener,
        ):
            hears_sara, hears_omar, hears_both = heard(of_omar), heard(of_sara), heard(listener)
            voices = [await speaks(of_sara, 400), await speaks(of_omar, 1000)]
            async with asyncio.timeout(15):
                for ear, who, tone in ((hears_sara, sara, 400), (hears_omar, omar, 1000)):
                    name, track = await ear.get()
                    assert name == str(who)
                    assert abs(await tone_of(track) - tone) < 40
                # Each of the two for itself, so the listener always knows who says something.
                tones = {name: await tone_of(track) for name, track in [await hears_both.get(), await hears_both.get()]}
            assert abs(tones[str(sara)] - 400) < 40
            assert abs(tones[str(omar)] - 1000) < 40

            assert set(of_sara.remote_participants) == {str(omar)}, "The phones do not see the listener"
            assert await rooms.inside(call) == {sara, omar}
            for one in voices:
                one.cancel()
        await rooms.close(call)

    run(work)


def test_the_door_is_closed_for_everybody_else(livekit):
    async def work(rooms: Rooms) -> None:
        call, other_call, sara = uuid.uuid4(), uuid.uuid4(), uuid.uuid4()
        await rooms.open(call)
        made_up = api.AccessToken("devkey", "a-key-that-somebody-has-guessed-wrong").with_identity(str(sara))
        made_up = made_up.with_grants(api.VideoGrants(room_join=True, room=str(call))).to_jwt()
        # A token of another call: LiveKit opens no room by itself, and this one is not the one of the token.
        for token in (made_up, "", rooms.phone_token(other_call, sara)):
            with pytest.raises(rtc.ConnectError):
                async with inside(livekit, token):
                    pass
        assert await rooms.inside(call) == set()
        await rooms.close(call)

    run(work)


def test_after_the_end_nobody_is_inside_and_no_old_token_opens_it_again(livekit):
    async def work(rooms: Rooms) -> None:
        call, sara = uuid.uuid4(), uuid.uuid4()
        await rooms.open(call)
        await rooms.open(call)
        token = rooms.phone_token(call, sara)
        out = asyncio.Event()
        async with inside(livekit, token) as room:
            room.on("disconnected", lambda _: out.set())
            await rooms.close(call)
            await asyncio.wait_for(out.wait(), 5)
        with pytest.raises(rtc.ConnectError):
            async with inside(livekit, token):
                pass
        assert await rooms.inside(call) == set()
        await rooms.close(call)

    run(work)


def test_only_a_microphone_and_the_listener_not_even_that(livekit):
    async def work(rooms: Rooms) -> None:
        call, sara = uuid.uuid4(), uuid.uuid4()
        await rooms.open(call)
        async with (
            inside(livekit, rooms.phone_token(call, sara)) as phone,
            inside(livekit, rooms.listener_token(call)) as listener,
        ):
            picture = rtc.LocalVideoTrack.create_video_track("camera", rtc.VideoSource(320, 240))
            with pytest.raises(Exception, match="NOT_ALLOWED"):
                await asyncio.wait_for(phone.local_participant.publish_track(picture), 12)
            with pytest.raises(Exception, match="NOT_ALLOWED"):
                voice = await asyncio.wait_for(speaks(listener, 400), 12)
                voice.cancel()
        await rooms.close(call)

    run(work)


# --- What the server gives out ---


@pytest.fixture
def call(server):
    """A call of Sara to Omar. Mona is the third one."""
    people = {name: server.person(name) for name in ("Sara", "Omar", "Mona")}
    ids = {name: uuid.UUID(one["account_id"]) for name, one in people.items()}
    chat = server.ask(people["Sara"], "POST", "/v1/conversations", {"account_id": str(ids["Omar"])}).json()
    call_id = uuid.uuid4()

    async def save(db) -> None:
        db.add(
            m.Call(
                call_id=call_id,
                conversation_id=uuid.UUID(chat["conversation_id"]),
                client_id=uuid.uuid4(),
                caller_id=ids["Sara"],
                callee_id=ids["Omar"],
                state="ringing",
            )
        )

    server.db(save)
    return people, ids, call_id


def move(server, call_id, state: str, **more) -> None:
    async def change(db) -> None:
        one = await db.get(m.Call, call_id)
        one.state = state
        for name, value in more.items():
            setattr(one, name, value)

    server.db(change)


@pytest.mark.parametrize("state", ["connecting", "connected"])
def test_only_the_two_people_of_a_call_get_a_token(server, call, state):
    people, ids, call_id = call
    move(server, call_id, state)
    for name in ("Sara", "Omar"):
        answer = server.ask(people[name], "POST", f"/v1/calls/{call_id}/join")
        assert answer.status_code == 200
        assert answer.json()["livekit_url"] == "ws://testserver:7880"
        claims = api.TokenVerifier("devkey", Settings().livekit_key).verify(answer.json()["livekit_token"])
        assert claims.identity == str(ids[name])
        assert (claims.video.room, claims.video.can_publish_sources) == (str(call_id), ["microphone"])
        assert not (claims.video.room_record or claims.video.room_admin or claims.video.can_publish_data)

    refused = server.ask(people["Mona"], "POST", f"/v1/calls/{call_id}/join")
    assert (refused.status_code, refused.json()["error"]["code"]) == (404, "not_found")
    assert server.ask(people["Sara"], "POST", f"/v1/calls/{uuid.uuid4()}/join").status_code == 404


def test_no_token_before_both_accepted_and_after_the_end(server, call):
    people, _, call_id = call
    for state, more in (("ringing", {}), ("answered", {}), ("ended", {"end_reason": "hung_up"})):
        move(server, call_id, state, **more)
        for name in ("Sara", "Omar"):
            answer = server.ask(people[name], "POST", f"/v1/calls/{call_id}/join")
            assert (answer.status_code, answer.json()["error"]["code"]) == (409, "not_now")


def signed(body: str, key: str = Settings().livekit_key) -> str:
    digest = base64.b64encode(hashlib.sha256(body.encode()).digest()).decode()
    return api.AccessToken("devkey", key).with_sha256(digest).to_jwt()


def test_only_livekit_itself_can_say_who_came(server):
    body = f'{{"event": "participant_joined", "room": {{"name": "{uuid.uuid4()}"}}}}'
    kind = {"Content-Type": "application/webhook+json"}
    from_livekit = {"Authorization": signed(body)}
    assert server.client.post("/v1/livekit", content=body, headers=kind | from_livekit).status_code == 204
    wrong = (
        {},
        {"Authorization": "x"},
        {"Authorization": signed(body, "k" * 40)},
        # Signed, but another message.
        {"Authorization": signed(body + " ")},
        # A token for a phone is signed with the same key.
        {"Authorization": Rooms(Settings()).phone_token(uuid.uuid4(), uuid.uuid4())},
    )
    for headers in wrong:
        assert server.client.post("/v1/livekit", content=body, headers=kind | headers).status_code == 401
