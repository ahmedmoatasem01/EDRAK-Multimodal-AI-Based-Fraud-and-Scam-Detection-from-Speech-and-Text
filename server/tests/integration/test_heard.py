"""Task 9.3: from a voice to the engine. The server, the listener, LiveKit and the sound are real. Only the speech model
is a stand-in, which always hears the same words."""

import asyncio
import contextlib
import hashlib
import os
import uuid
from collections.abc import Iterator
from datetime import UTC, datetime

import pytest
import uvicorn
from edrak_ai.models.speech import LoudVoices, Recogniser
from edrak_ai.standins.speech import FixedWords
from edrak_listener import main
from edrak_server.config import Settings
from edrak_server.db import models as m
from sounds import note, person
from sqlalchemy import select

WORDS = ["send", "me", "the", "code", "now"]


@pytest.fixture
def server(start) -> Iterator:
    with start(checking="on") as one:
        # What the listener and LiveKit say about the time is the real time.
        one.tools.now = lambda: datetime.now(UTC)
        yield one


@contextlib.contextmanager
def door(server) -> Iterator[str]:
    """The same server, also for a program that comes over the network."""
    web = uvicorn.Server(uvicorn.Config(server.client.app, port=0, lifespan="off", log_config=None))
    web.install_signal_handlers = lambda: None
    portal = server.client.portal
    task = portal.start_task_soon(web._serve)
    try:
        while not web.started:
            portal.call(asyncio.sleep, 0.05)
        yield f"ws://127.0.0.1:{web.servers[0].sockets[0].getsockname()[1]}/v1/listener"
    finally:
        web.should_exit = web.force_exit = True
        task.result(10)


@contextlib.asynccontextmanager
async def listening(url: str):
    ears = Recogniser(FixedWords(" ".join(WORDS)), LoudVoices())
    program = asyncio.create_task(main.listen(url, Settings().listener_key, "test", main.Ears(ears, ears)))
    try:
        yield
    finally:
        program.cancel()
        await asyncio.gather(program, return_exceptions=True)


async def soon(what, seconds: float = 15):
    async with asyncio.timeout(seconds):
        while not (found := await asyncio.to_thread(what)):
            await asyncio.sleep(0.1)
    return found


def cards(server, viewer: dict) -> list[tuple[dict, str, bool]]:
    """What this person got: the card, the level, and whether it is checked."""

    async def read(db):
        rows = await db.execute(
            select(m.Card.body, m.DecisionRow.level, m.DecisionRow.checked)
            .join(
                m.DecisionRow, (m.DecisionRow.card_id == m.Card.card_id) & (m.DecisionRow.revision == m.Card.revision)
            )
            .where(m.Card.viewer_account_id == uuid.UUID(viewer["account_id"]))
            .order_by(m.DecisionRow.decision_seq)
        )
        return [tuple(row) for row in rows]

    return [one for one in server.db(read) if one[0]["speech"]]


def test_a_voice_note(server):
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = server.ask(sam, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()["conversation_id"]
    # 3 seconds of a voice, a pause, and a voice again after 5 seconds.
    sound = note(7, silent=(3, 5))
    fields = {
        "client_id": str(uuid.uuid4()),
        "conversation_id": chat,
        "duration_s": "7",
        "sha256": hashlib.sha256(sound).hexdigest(),
    }

    async def go(url: str) -> list:
        async with listening(url):
            await soon(lambda: server.tools.listeners.hears_notes)
            answer = await asyncio.to_thread(
                server.client.post,
                "/v1/notes",
                data=fields,
                files={"audio": ("note.m4a", sound, "audio/mp4")},
                headers={"Authorization": f"Bearer {sam['access']}"},
            )
            assert answer.status_code == 200, answer.text
            return await soon(lambda: cards(server, mona))

    with door(server) as url:
        [(card, level, checked)] = asyncio.run(go(url))
    speech = card["speech"]
    assert (level, checked, speech["recogniser"]) == ("WARN", True, "fixed-words")
    assert [one["w"] for one in speech["words"]] == WORDS * 2
    first, second = speech["words"][:5], speech["words"][5:]
    assert first[0]["start_s"] < 0.2 and 3 <= first[-1]["end_s"] <= 3.8
    assert 4.5 <= second[0]["start_s"] <= 5.1 and 6.8 <= second[-1]["end_s"] <= 7.2
    assert speech["speech_ratio"] == pytest.approx(5 / 7, abs=0.05)
    assert speech["mean_conf"] == pytest.approx(0.9)


def test_a_call(server):
    livekit = os.environ.get("EDRAK_TEST_LIVEKIT_URL")
    if not livekit:
        assert not os.environ.get("CI"), "CI must set EDRAK_TEST_LIVEKIT_URL"
        pytest.skip("EDRAK_TEST_LIVEKIT_URL is not set")
    sara, omar = server.person("Sara"), server.person("Omar")
    chat = server.ask(sara, "POST", "/v1/conversations", {"account_id": omar["account_id"]}).json()["conversation_id"]

    def ask(me: dict, path: str, body=None) -> dict:
        answer = server.ask(me, "POST", f"/v1/calls{path}", body)
        assert answer.status_code == 200, answer.text
        return answer.json()

    call_id = ask(sara, "", {"client_id": str(uuid.uuid4()), "conversation_id": chat, "notice_ok": True})["call_id"]
    ask(omar, f"/{call_id}/answer")
    ask(omar, f"/{call_id}/notice", {"accept": True})
    tokens = [ask(me, f"/{call_id}/join")["livekit_token"] for me in (sara, omar)]

    def state() -> dict:
        server.client.portal.call(server.tools.calls.look, uuid.UUID(call_id))
        return server.ask(sara, "GET", f"/v1/calls/{call_id}").json()

    async def go(url: str) -> list:
        async with (
            listening(url),
            # 5 seconds of a voice, 2 seconds of silence, and so on.
            person(livekit, tokens[0], 200, says=lambda second: second % 7 < 5),
            person(livekit, tokens[1], 300, says=lambda second: False),
        ):
            await soon(lambda: state()["state"] == "connected")
            await soon(lambda: server.tools.listeners.hears_call(uuid.UUID(call_id)))
            return await soon(lambda: len(found := cards(server, omar)) >= 2 and found, 25)

    with door(server) as url:
        found = asyncio.run(go(url))
        ask(sara, f"/{call_id}/end")
        server.client.portal.call(server.tools.worker.idle)
    for card, level, checked in found:
        speech = card["speech"]
        assert (card["sender_role"], level, checked, speech["recogniser"]) == ("O", "WARN", True, "fixed-words")
        assert [one["w"] for one in speech["words"]] == WORDS
        # About 5 seconds of voice, a little before it, and the pause that ended it.
        assert 1 < speech["words"][-1]["end_s"] - speech["words"][0]["start_s"] < 6.5
        assert speech["segment"]["start_s"] == speech["words"][0]["start_s"]
    # The second time she asks, or the final words after the provisional ones.
    assert found[-1][0]["available_at"] > found[0][0]["available_at"]
    # Omar said nothing.
    assert {card["sender_role"] for card, *_ in cards(server, sara)} == {"U"}
    assert {level for _, level, _ in cards(server, sara)} == {"SAFE"}
