"""Task 5.5: delivered, read and typing."""

import uuid
from types import SimpleNamespace

import pytest


@pytest.fixture
def two(server) -> SimpleNamespace:
    nour, mona = server.person("Nour"), server.person("Mona")
    chat = server.ask(nour, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()
    return SimpleNamespace(nour=nour, mona=mona, chat=chat["conversation_id"])


def write(phone, chat: str, count: int = 1) -> None:
    for _ in range(count):
        message = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "text": "hello"}
        phone.send({"type": "message.send"} | message)
        assert phone.answer()["type"] == "accepted"


def take(phone, count: int = 1) -> None:
    items = [phone.next() for _ in range(count)]
    phone.send({"type": "ack", "item_ids": [one["item_id"] for one in items]})


def read(phone, chat: str, up_to: int) -> None:
    phone.send({"type": "read", "conversation_id": chat, "up_to_seq": up_to})


def numbers(server, me: dict) -> tuple[int, int]:
    [chat] = server.ask(me, "GET", "/v1/conversations").json()
    return chat["delivered_up_to"], chat["read_up_to"]


def test_delivered_then_read(server, two):
    with server.live(two.nour) as nour, server.live(two.mona) as mona:
        assert nour.status() == (two.chat, 0, 0)
        write(nour, two.chat, 3)
        nour.no_status()
        # Not when it was sent to the phone, but when the phone saved it.
        take(mona, 2)
        assert nour.status() == (two.chat, 2, 0)
        take(mona)
        assert nour.status() == (two.chat, 3, 0)
        read(mona, two.chat, 2)
        assert nour.status() == (two.chat, 3, 2)
        read(mona, two.chat, 3)
        assert nour.status() == (two.chat, 3, 3)
        # Mona hears nothing about herself.
        mona.no_status()
    assert numbers(server, two.nour) == (3, 3)


def test_the_ticks_are_right_after_a_break(server, two):
    with server.live(two.nour) as nour:
        write(nour, two.chat, 2)
    with server.live(two.mona) as mona:
        take(mona, 2)
        read(mona, two.chat, 1)
        assert mona.status() == (two.chat, 0, 0)
        mona.no_status()
    with server.live(two.nour) as nour:
        assert nour.status() == (two.chat, 2, 1)
    assert numbers(server, two.nour) == (2, 1)


def test_the_status_comes_after_every_waiting_item(server, two):
    with server.live(two.nour) as nour:
        write(nour, two.chat, 5)
    with server.live(two.mona) as mona:
        types = [mona._any()["type"] for _ in range(6)]
    assert types == ["item"] * 5 + ["status"]


def test_the_numbers_never_go_back_and_never_run_ahead(server, two):
    with server.live(two.nour) as nour, server.live(two.mona) as mona:
        nour.status()
        write(nour, two.chat, 3)
        take(mona, 3)
        assert nour.status() == (two.chat, 3, 0)
        # More than there is.
        read(mona, two.chat, 2**62)
        assert nour.status() == (two.chat, 3, 3)
        for up_to in (0, 1, 3):
            read(mona, two.chat, up_to)
        nour.no_status()
        # Read is also delivered, also when the `ack` got lost.
        write(nour, two.chat)
        mona.next()
        read(mona, two.chat, 4)
        assert nour.status() == (two.chat, 4, 4)


def test_only_in_my_own_chats(server, two):
    omar = server.person("Omar")
    with server.live(two.nour) as nour, server.live(omar) as other, server.live(two.mona) as mona:
        nour.status()
        write(nour, two.chat)
        for chat in (two.chat, str(uuid.uuid4())):
            read(other, chat, 1)
            other.send({"type": "typing", "conversation_id": chat, "on": True})
        assert other.ping() == {"type": "pong"}
        nour.no_status()
        assert mona.next()["type"] == "item"
        assert mona.ping() == {"type": "pong"}
    assert numbers(server, two.nour) == (0, 0)


def test_typing(server, two):
    def typing(on: bool) -> dict:
        return {"type": "typing", "conversation_id": two.chat, "on": on}

    with server.live(two.nour) as nour:
        # Nobody is there. It is not kept.
        nour.send(typing(True))
        assert nour.ping() == {"type": "pong"}
        with server.live(two.mona) as mona:
            assert mona.ping() == {"type": "pong"}
            for on in (True, False):
                nour.send(typing(on))
                assert mona.next() == typing(on)
            # Whoever is blocked cannot be seen, and does not learn it.
            server.ask(two.mona, "PUT", f"/v1/blocks/{two.nour['account_id']}", {})
            nour.send(typing(True))
            mona.send(typing(True))
            assert nour.ping() == {"type": "pong"}
            assert mona.ping() == {"type": "pong"}


@pytest.mark.parametrize(
    "wrong",
    [
        {"type": "read"},
        {"type": "read", "conversation_id": "x", "up_to_seq": 1},
        {"type": "read", "conversation_id": str(uuid.uuid4()), "up_to_seq": -1},
        {"type": "read", "conversation_id": str(uuid.uuid4()), "up_to_seq": 2**63},
        {"type": "typing", "conversation_id": str(uuid.uuid4())},
        {"type": "typing", "conversation_id": str(uuid.uuid4()), "on": True, "text": "x"},
    ],
)
def test_a_wrong_shape_changes_nothing(server, two, wrong):
    with server.live(two.nour) as nour:
        nour.socket.send_json(wrong)
        assert nour.next()["error"]["code"] == "bad_request"
        assert nour.ping() == {"type": "pong"}
