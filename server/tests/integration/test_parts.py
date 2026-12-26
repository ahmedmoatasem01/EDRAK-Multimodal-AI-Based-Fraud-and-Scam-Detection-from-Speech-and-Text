"""Task 6.12: what the phones hear about the checks (rule R10), and the push about a warning (rule R5)."""

import uuid

import pytest
from edrak_server.config import Settings
from edrak_server.db import models as m
from sqlalchemy import select

HI = "Hello, how are you?"
ASK = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"
OFF = {"chats": "off", "links": "off", "voice_notes": "off", "calls": "off"}
CHATS = OFF | {"chats": "basic", "links": "basic"}
NEWS, WARNING = "New message", "Check this chat before you reply"


class Post:
    """Instead of Google: remembers what it should send."""

    def __init__(self) -> None:
        self.sent: list[tuple[str, str, str]] = []

    async def send(self, address: str, push) -> None:
        self.sent.append((address, push.line, push.ids()["type"]))

    async def close(self) -> None:
        pass


@pytest.fixture
def talk(checking_server):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = server.ask(sam, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()["conversation_id"]
    post = server.tools.pushes.senders["android"] = Post()
    server.tools.pushes._after_s = 0.3
    for me, address in ((sam, "sam-phone"), (mona, "mona-phone")):
        body = {"push_token": address, "voip_token": None, "full_screen_ok": True}
        assert server.ask(me, "PUT", "/v1/me/device", body).status_code == 204

    def write(*texts: str, me: dict = sam) -> None:
        with server.live(me) as phone:
            for words in texts:
                message = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "text": words}
                phone.send({"type": "message.send"} | message)
                assert phone.answer()["type"] == "accepted"
        settle()

    def settle() -> None:
        server.client.portal.call(server.tools.worker.idle)
        for one in list(server.tools.pushes._running):
            server.client.portal.call(_end_of, one)

    write.server, write.sam, write.mona, write.chat, write.post, write.settle = server, sam, mona, chat, post, settle
    return write


async def _end_of(task) -> None:
    await task


def parts(server) -> dict:
    return server.client.get("/v1/config").json()["parts"]


def listener(server, **other):
    socket = server.client.websocket_connect("/v1/listener")
    hello = {
        "type": "hello",
        "service_token": Settings().listener_key,
        "listener_id": "test",
        "recogniser": "typed-words",
        "live": False,
        "notes": True,
    }
    return socket, hello | other


def test_a_stand_in_is_called_basic(talk):
    talk(HI)
    # No real model is there, so nothing may be called "on".
    assert parts(talk.server) == CHATS


@pytest.mark.parametrize(
    ("other", "notes"),
    [
        ({}, "basic"),
        ({"recogniser": "another"}, "basic"),
        ({"notes": False}, "off"),
        ({"recogniser": None}, "off"),
    ],
)
def test_voice_notes_only_while_somebody_listens(talk, other, notes):
    talk(HI)
    server = talk.server
    socket, hello = listener(server, **other)
    with server.live(talk.mona) as phone:
        phone.next(), phone.next()
        with socket as ears:
            ears.send_json(hello)
            assert ears.receive_json()["type"] == "ready"
            if notes != "off":
                assert phone.next() == {"type": "parts", "parts": CHATS | {"voice_notes": notes}}
            assert parts(server) == CHATS | {"voice_notes": notes}
        if notes != "off":
            assert phone.next() == {"type": "parts", "parts": CHATS}
        assert phone.ping() == {"type": "pong"}
    assert parts(server) == CHATS


def test_a_broken_engine_does_not_count_as_checking(talk, monkeypatch):
    talk(HI)
    server = talk.server

    def broken(*_: object, **__: object) -> None:
        raise RuntimeError

    monkeypatch.setattr(server.tools.worker._engine, "analyse", broken)
    # One message can be the reason itself.
    talk(HI, HI)
    assert parts(server) == CHATS
    talk(HI)
    assert parts(server) == OFF
    monkeypatch.undo()
    talk(HI)
    assert parts(server) == CHATS


def test_a_warning_wakes_only_the_protected_person(talk):
    talk(ASK)
    assert talk.post.sent == [("mona-phone", NEWS, "message"), ("mona-phone", WARNING, "warning")]


def test_the_line_stays_until_the_person_looks(talk):
    talk(ASK)
    talk.post.sent.clear()
    talk.server.tools.pushes._last.clear()
    talk(HI)
    # Otherwise the scammer could wipe it off the screen with a "hello".
    assert talk.post.sent == [("mona-phone", WARNING, "warning")]
    talk.post.sent.clear()
    with talk.server.live(talk.mona) as phone:
        for _ in range(4):
            phone.send({"type": "ack", "item_ids": [phone.next()["item_id"]]})
        assert phone.ping() == {"type": "pong"}
    talk(HI)
    assert talk.post.sent == [("mona-phone", NEWS, "message")]


def test_an_open_app_warns_itself(talk):
    server = talk.server
    # On a slow computer the phone needs longer than the short wait of the other tests to say that it has it.
    server.tools.pushes._after_s = 3
    with server.live(talk.mona) as phone, server.live(talk.sam) as other:
        message = {"client_id": str(uuid.uuid4()), "conversation_id": talk.chat, "text": ASK}
        other.send({"type": "message.send"} | message)
        for _ in range(2):
            phone.send({"type": "ack", "item_ids": [phone.next()["item_id"]]})
        assert phone.ping() == {"type": "pong"}
        talk.settle()
    assert talk.post.sent == []


def test_no_sound_no_push(talk):
    """The same request again stays a warning, but it is no news."""
    talk(ASK)
    talk.post.sent.clear()
    talk(ASK)
    rows = select(m.DecisionRow).where(m.DecisionRow.viewer_account_id == uuid.UUID(talk.mona["account_id"]))

    async def last(db):
        return (await db.scalars(rows.order_by(m.DecisionRow.decision_seq.desc()))).first()

    row = talk.server.db(last)
    assert row.level == "WARN"
    loud = row.body["ui"]["sound"]
    assert [kind for _, _, kind in talk.post.sent] == (["warning"] if loud else [])
