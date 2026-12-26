"""Task 5.1: the live connection."""

import asyncio
import json
import uuid
from dataclasses import replace

import pytest
from edrak_server.db import models as m
from edrak_server.errors import ApiError
from edrak_server.services import live
from edrak_server.services.tokens import Who
from sqlalchemy import update


@pytest.fixture
def nour(server) -> dict:
    return server.person("Nour")


def set_up(server, **values) -> None:
    server.tools.settings = replace(server.tools.settings, **values)


def error(code: str) -> dict:
    return {"type": "error", "error": {"code": code, "retry_after_s": 0}}


def test_hello_ready_ping_pong(server, nour):
    with server.socket() as phone:
        phone.send(server.hello(nour))
        assert phone.next() == {
            "type": "ready",
            "account_id": nour["account_id"],
            "server_time": server.time.timestamp(),
        }
        for _ in range(3):
            assert phone.ping() == {"type": "pong"}


def test_the_token_stands_in_the_first_message_and_nowhere_else(server, nour, logs):
    hello = server.hello(nour)
    # In the address or a header it is worth nothing.
    with server.client.websocket_connect(
        f"/v1/ws?token={nour['access']}", headers={"Authorization": f"Bearer {nour['access']}"}
    ) as socket:
        socket.send_json({"type": "ping"})
        assert socket.receive_json() == error("bad_request")
        assert socket.receive()["code"] == live.WRONG
    with server.live(nour) as phone:
        phone.ping()
    written = logs.getvalue()
    assert hello["token"] not in written
    assert [json.loads(line)["event"] for line in written.splitlines()] == ["live_refused", "live_open", "live_closed"]
    assert nour["account_id"] in written


@pytest.mark.parametrize(
    "first",
    [
        "",
        "hello",
        "[]",
        "null",
        "[" * 100_000,
        "x" * 70_000,
        '{"type": "hello"}',
        '{"type": "ping"}',
        b"\xff\xfe",
    ],
    ids=["empty", "word", "list", "null", "deep", "large", "no token", "ping first", "bytes"],
)
def test_a_first_message_that_is_no_hello(server, first):
    with server.socket() as phone:
        if isinstance(first, bytes):
            phone.socket.send_bytes(first)
        else:
            phone.socket.send_text(first)
        assert phone.next() == error("bad_request")
        assert phone.closed() == live.WRONG


def test_a_hello_that_may_not_come_in(server, nour):
    good = server.hello(nour)
    old = dict(good)
    for wrong, code in [
        ({"token": "wrong"}, "signed_out"),
        ({"token": nour["refresh"]}, "signed_out"),
        ({"device_id": str(uuid.uuid4())}, "signed_out"),
        ({"device_id": "x" * 37}, "bad_request"),
        ({"app_version": "0.1 <b>"}, "bad_request"),
        ({"protocol": 2}, "update_needed"),
    ]:
        with server.socket() as phone:
            phone.socket.send_json(good | wrong)
            assert phone.next() == error(code), wrong
            assert phone.closed() == live.WRONG
    # An access token that is too old: the phone gets a new one and comes again.
    server.later(minutes=16)
    with server.socket() as phone:
        phone.send(old)
        assert phone.next() == error("signed_out")
        assert phone.closed() == live.WRONG
    new = server.client.post("/v1/auth/refresh", json={"refresh": nour["refresh"]}).json()
    with server.live(nour | new) as phone:
        assert phone.ping() == {"type": "pong"}


def test_somebody_who_says_nothing_is_not_kept(server, nour):
    set_up(server, hello_timeout_s=0.1, silence_timeout_s=0.3)
    with server.socket() as phone:
        assert phone.next() == error("bad_request")
        assert phone.closed() == live.WRONG
    with server.live(nour) as phone:
        assert phone.ping() == {"type": "pong"}
        assert phone.closed() == live.SILENT
    assert not server.tools.live.is_here(uuid.UUID(nour["account_id"]))


def test_a_connection_outlives_its_access_token(server, nour):
    with server.live(nour) as phone:
        server.later(hours=5)
        assert phone.ping() == {"type": "pong"}


def test_a_second_phone_signs_out_the_first_at_once(server, nour):
    with server.live(nour) as first:
        again = server.sign_in("nour@mail.example", uuid.uuid4())
        assert first.next() == {"type": "signed_out", "why": "other_phone"}
        assert first.closed() == live.SIGNED_OUT
        with server.live(again) as second:
            assert second.ping() == {"type": "pong"}
    # And when the first one comes again, it hears the same.
    with server.socket() as first:
        first.send(server.hello(nour))
        assert first.next() == {"type": "signed_out", "why": "other_phone"}
        assert first.closed() == live.SIGNED_OUT


@pytest.mark.parametrize("why", ["suspended", "deleted"])
def test_an_account_that_the_team_closed_hears_it_at_the_next_ping(server, nour, why):
    """The commands of the team are another program, so the server finds out by asking the database."""

    async def close(db) -> None:
        status = {"suspended": "suspended", "deleted": "deleting"}[why]
        await db.execute(
            update(m.AccountRow).where(m.AccountRow.account_id == uuid.UUID(nour["account_id"])).values(status=status)
        )

    with server.live(nour) as phone:
        server.db(close)
        assert phone.ping() == {"type": "signed_out", "why": why}
        assert phone.closed() == live.SIGNED_OUT


def test_a_phone_that_comes_again_takes_the_place_of_its_old_connection(server, nour):
    """After a break the server often still holds the old one."""
    account_id = uuid.UUID(nour["account_id"])
    with server.live(nour) as before:
        with server.live(nour) as now:
            assert before.closed() == live.REPLACED
            assert server.client.portal.call(server.tools.live.is_here, account_id)
            assert now.ping() == {"type": "pong"}
            typing = {"type": "typing", "conversation_id": str(uuid.uuid4()), "on": True}
            assert server.client.portal.call(server.tools.live.send, account_id, typing)
            assert now.next() == typing
        assert not server.client.portal.call(server.tools.live.send, account_id, typing)


def test_a_message_the_server_does_not_know_changes_nothing(server, nour):
    """A newer app may send more."""
    with server.live(nour) as phone:
        for other in ({"type": "something.new", "a": 1}, {}, [], "text", 5, None):
            phone.socket.send_json(other)
            assert phone.next() == error("bad_request")
        assert phone.ping() == {"type": "pong"}


@pytest.mark.parametrize(("text", "code"), [("{", live.WRONG), ("x" * 70_000, live.TOO_LARGE)])
def test_a_broken_message_ends_the_connection(server, nour, text, code):
    with server.live(nour) as phone:
        phone.socket.send_text(text)
        if code == live.WRONG:
            assert phone.next() == error("bad_request")
        assert phone.closed() == code


def test_too_many_messages_wait_and_none_is_lost(server, nour):
    set_up(server, live_messages_per_minute=60, live_messages_at_once=10)
    with server.live(nour) as phone:
        for _ in range(12):
            phone.send({"type": "ping"})
        assert [phone.next()["type"] for _ in range(12)] == ["pong"] * 12


def test_a_sign_in_that_ends_while_the_phone_comes_in():
    """Between the check of the token and the moment when the server knows the connection."""

    async def ended(_: Who) -> None:
        raise ApiError(401, "other_phone")

    async def run() -> tuple[int, list[str]]:
        connection, sent = live.Connection(Who(uuid.uuid4(), uuid.uuid4(), uuid.uuid4())), []

        async def send(text: str) -> None:
            sent.append(text)

        await live.Live(ended).enter(connection)
        return await connection.write(send), sent

    assert asyncio.run(run()) == (live.SIGNED_OUT, ['{"type":"signed_out","why":"other_phone"}'])


def test_a_phone_that_takes_nothing_does_not_fill_the_memory():
    connection = live.Connection(Who(uuid.uuid4(), uuid.uuid4(), uuid.uuid4()))
    for number in range(5000):
        connection.send({"type": "pong", "n": number})
    assert connection.code == live.TOO_SLOW
    assert len(connection._waiting) == 0
