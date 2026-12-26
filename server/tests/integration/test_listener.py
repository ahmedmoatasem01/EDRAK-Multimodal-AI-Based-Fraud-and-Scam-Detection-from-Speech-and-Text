"""Task 6.7: voice notes go to the listener, and its words through the engine. The listener here is `tools/say.py`."""

import hashlib
import importlib.util
import json
import re
import uuid
from contextlib import contextmanager
from pathlib import Path
from types import SimpleNamespace

import golden_set as golden
import pytest
from edrak_server.config import Settings
from edrak_server.db import models as m
from jsonschema import Draft202012Validator
from referencing import Registry, Resource
from sqlalchemy import select, text
from starlette.websockets import WebSocketDisconnect

ROOT = Path(__file__).parents[3]
_SCHEMAS = [json.loads(one.read_text("utf-8")) for one in golden.CONTRACTS.glob("*.schema.json")]
_REGISTRY = Registry().with_resources((one["$id"], Resource.from_contents(one)) for one in _SCHEMAS)
_ID = next(one["$id"] for one in _SCHEMAS if "listener_message" in one["$defs"])
SENT = Draft202012Validator({"$ref": f"{_ID}#/$defs/listener_message"}, registry=_REGISTRY)
RECEIVED = Draft202012Validator({"$ref": f"{_ID}#/$defs/server_message"}, registry=_REGISTRY)
SOUND = b"\0\0\0\x18ftypM4A " + b"the sound itself" * 100
SCAM = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"
# An id is random, and it can hold any short number.
IDS = re.compile(r"[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}")

_spec = importlib.util.spec_from_file_location("say", ROOT / "tools/say.py")
say = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(say)


class Ears:
    """The listener's end of the connection. What goes both ways is compared with the contract."""

    def __init__(self, socket) -> None:
        self.socket = socket

    def send(self, message: dict) -> None:
        assert not [error.message for error in SENT.iter_errors(message)]
        self.socket.send_json(message)

    def next(self) -> dict:
        message = self.socket.receive_json()
        assert not [error.message for error in RECEIVED.iter_errors(message)]
        return message

    def note(self) -> str:
        """Waits for a note. Gives back its id."""
        message = self.next()
        assert message["type"] == "note.check"
        assert self.socket.receive_bytes() == SOUND
        return message["note_id"]

    def hears(self, words: str) -> None:
        for answer in say.answers(self.note(), words, 1796407371.0):
            self.send(answer)


def hello(**other) -> dict:
    return {
        "type": "hello",
        "service_token": Settings().listener_key,
        "listener_id": "test",
        "recogniser": "typed-words",
        "live": False,
        "notes": True,
    } | other


@contextmanager
def listener(server, **other):
    with server.client.websocket_connect("/v1/listener") as socket:
        ears = Ears(socket)
        ears.send(hello(**other))
        assert ears.next()["type"] == "ready"
        yield ears


@pytest.fixture
def two(checking_server) -> SimpleNamespace:
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = server.ask(sam, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()
    return SimpleNamespace(server=server, sam=sam, mona=mona, chat=chat["conversation_id"])


def send_note(two, me: dict | None = None) -> str:
    fields = {
        "client_id": str(uuid.uuid4()),
        "conversation_id": two.chat,
        "duration_s": "9.5",
        "sha256": hashlib.sha256(SOUND).hexdigest(),
    }
    answer = two.server.client.post(
        "/v1/notes",
        data=fields,
        files={"audio": ("note.m4a", SOUND, "audio/mp4")},
        headers={"Authorization": f"Bearer {(me or two.sam)['access']}"},
    )
    assert answer.status_code == 200, answer.text
    return answer.json()["event_id"]


def send_text(two, me: dict, words: str) -> None:
    with two.server.live(me) as phone:
        phone.send({"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": two.chat, "text": words})
        assert phone.answer()["type"] == "accepted"


def levels(two, viewer: dict) -> list[tuple[str, bool]]:
    two.server.client.portal.call(two.server.tools.worker.idle)
    rows = select(m.DecisionRow).where(m.DecisionRow.viewer_account_id == viewer["account_id"])

    async def read(db):
        return [(one.level, one.checked) for one in await db.scalars(rows.order_by(m.DecisionRow.decision_seq))]

    return two.server.db(read)


def test_a_scam_note_warns_like_the_same_words_typed(two):
    """US-04."""
    with listener(two.server) as ears:
        event_id = send_note(two)
        ears.hears(SCAM)
        assert levels(two, two.mona) == [("WARN", True)]
        assert levels(two, two.sam) == [("SAFE", True)]
    with two.server.live(two.mona) as phone:
        items = [phone.next() for _ in range(2)]
    got = next(one for one in items if one["kind"] == "decision")
    assert (got["event_id"], got["part"], got["level"]) == (event_id, 1, "WARN")
    assert got["note_id"] == next(one for one in items if one["kind"] == "message")["note"]["note_id"]
    typed = two.server.person("Omar")
    two.chat = two.server.ask(typed, "POST", "/v1/conversations", {"account_id": two.mona["account_id"]}).json()[
        "conversation_id"
    ]
    send_text(two, typed, SCAM)
    assert levels(two, two.mona)[-1] == ("WARN", True)


def test_each_part_has_its_own_decision(two):
    with listener(two.server) as ears:
        send_note(two)
        ears.hears(" ".join(["well"] * 74) + " my " + "card number is 4111 1111 1111 1111 thanks")
        assert levels(two, two.mona) == [("SAFE", True), ("SAFE", True)]

    async def read(db):
        mine = select(m.Card).where(m.Card.viewer_account_id == two.mona["account_id"])
        cards = [one.body for one in await db.scalars(mine)]
        everything = await db.scalars(text("SELECT t::text FROM cards t"))
        return sorted(cards, key=lambda one: one["part"]), "\n".join(everything)

    cards, stored = two.server.db(read)
    assert [one["part"] for one in cards] == [1, 2]
    assert cards[1]["speech"]["words"][0]["start_s"] == 30.0
    assert "<CARD_1>" in cards[1]["text"]["masked"]
    assert "1111" not in IDS.sub("", stored)


def test_a_code_on_the_border_of_two_parts_is_hidden_and_counts(two):
    send_text(two, two.sam, "Send me the code now")
    with listener(two.server) as ears:
        send_note(two, two.mona)
        ears.hears(" ".join(["well"] * 71) + " the code is five five one eight zero two")
        found = levels(two, two.mona)
    assert [one[0] for one in found] == ["WARN", "HELP_NOW", "HELP_NOW"]

    async def read(db):
        return [one.body["text"]["masked"][-60:] for one in await db.scalars(select(m.Card))]

    shown = " ".join(two.server.db(read))
    assert not {"five", "eight", "zero", "two"} & set(shown.split())


@pytest.mark.parametrize("why", ["nobody listens", "no speech model", "it failed", "a part is missing", "it is gone"])
def test_a_note_that_nobody_heard_is_not_checked(two, why):
    if why == "nobody listens":
        send_note(two)
    elif why == "no speech model":
        with listener(two.server, recogniser=None):
            send_note(two)
            assert levels(two, two.mona) == [("SAFE", False)]
    else:
        with listener(two.server) as ears:
            send_note(two)
            if why == "it failed":
                ears.hears("")
            elif why == "a part is missing":
                note = ears.note()
                ears.send(say.answers(note, "hello", 1796407371.0)[0])
                ears.send({"type": "note.done", "note_id": note, "parts": 2})
            else:
                ears.note()
    assert levels(two, two.mona) == [("SAFE", False)]
    with two.server.live(two.mona) as phone:
        items = [phone.next() for _ in range(2)]
    assert [one["checked"] for one in items if one["kind"] == "decision"] == [False]


def test_a_listener_that_takes_too_long(start):
    with start(note_wait_s=1) as server:
        sam, mona = server.person("Sam"), server.person("Mona")
        chat = server.ask(sam, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()
        two = SimpleNamespace(server=server, sam=sam, mona=mona, chat=chat["conversation_id"])
        with listener(server) as ears:
            send_note(two)
            note = ears.note()
            assert levels(two, mona) == [("SAFE", False)]
            # Its answer comes too late, and does no harm.
            for answer in say.answers(note, SCAM, 1796407371.0):
                ears.send(answer)
            send_note(two)
            ears.hears(SCAM)
            assert levels(two, mona) == [("SAFE", False), ("WARN", True)]


def test_the_sound_is_deleted_after_both_are_finished(two):
    folder = Path(two.server.tools.settings.note_dir)
    with listener(two.server) as ears:
        send_note(two)
        note = ears.note()
        assert two.server.ask(two.mona, "POST", f"/v1/notes/{note}/received").status_code == 204
        assert len(list(folder.iterdir())) == 1
        for answer in say.answers(note, "hello", 1796407371.0):
            ears.send(answer)
        levels(two, two.mona)
    assert list(folder.iterdir()) == []


@pytest.mark.parametrize(
    "first",
    [
        {"service_token": "wrong"},
        {"service_token": "\u0643\u0648\u062f"},
        {"notes": "maybe"},
        {"type": "segment"},
    ],
)
def test_nobody_else_comes_in(two, first, logs):
    with two.server.client.websocket_connect("/v1/listener") as socket:
        socket.send_json(hello(**first))
        with pytest.raises(WebSocketDisconnect) as closed:
            socket.receive_json()
    assert closed.value.code == 1008
    assert not two.server.tools.listeners.hears_notes
    assert "wrong" not in logs.getvalue().replace("listener_wrong", "")


def test_a_new_listener_takes_the_place_of_the_old_one(two):
    with listener(two.server) as old, listener(two.server) as new:
        with pytest.raises(WebSocketDisconnect) as closed:
            old.next()
        assert closed.value.code == 4000
        send_note(two)
        new.hears(SCAM)
        assert levels(two, two.mona) == [("WARN", True)]


def test_wrong_words_are_not_logged(two, logs):
    with two.server.client.websocket_connect("/v1/listener") as socket:
        socket.send_json(hello())
        socket.receive_json()
        socket.send_json({"type": "segment", "words": [{"w": "my secret 551802"}]})
        with pytest.raises(WebSocketDisconnect):
            socket.receive_json()
    assert "551802" not in logs.getvalue()
    assert "listener_wrong" in logs.getvalue()
