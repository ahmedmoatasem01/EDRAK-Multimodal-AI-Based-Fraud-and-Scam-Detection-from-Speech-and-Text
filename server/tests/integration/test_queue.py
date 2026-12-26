"""Task 5.4: what waits for a phone."""

import asyncio
import time
import uuid
from types import SimpleNamespace

import pytest
from edrak_server.api import live as live_api
from edrak_server.db import models as m
from edrak_server.main import _clean
from edrak_server.services.keys import QueueKeys
from sqlalchemy import select, update


@pytest.fixture
def two(server) -> SimpleNamespace:
    nour, mona = server.person("Nour"), server.person("Mona")
    chat = server.ask(nour, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()
    return SimpleNamespace(nour=nour, mona=mona, chat=chat["conversation_id"])


def write(server, me: dict, chat: str, *words: str) -> list[dict]:
    with server.live(me) as phone:
        for one in words:
            phone.send({"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": chat, "text": one})
        return [phone.answer() for _ in words]


def ack(phone, *items: dict) -> None:
    phone.send({"type": "ack", "item_ids": [one["item_id"] for one in items]})


def nothing_more(phone) -> None:
    """The answer to a ping comes after everything that was said before it."""
    assert phone.ping() == {"type": "pong"}


def rows(server) -> list[m.QueueItem]:
    async def read(db):
        return list(await db.scalars(select(m.QueueItem).order_by(m.QueueItem.position)))

    return server.db(read)


def until(what) -> None:
    for _ in range(100):
        if what():
            return
        time.sleep(0.02)
    raise AssertionError("it never happened")


def with_an_engine(server) -> None:
    server.tools.messages._checked = True


def analysed(server, item: dict) -> None:
    server.db(lambda db: server.tools.queue.analysed(db, uuid.UUID(item["event_id"]), server.time))


def test_a_message_comes_at_once(server, two):
    with server.live(two.mona) as phone:
        nothing_more(phone)
        [sent] = write(server, two.nour, two.chat, "hello")
        got = phone.next()
        assert (got["kind"], got["text"], got["event_id"]) == ("message", "hello", sent["event_id"])
        assert (got["from"], got["seq"], got["sent_at"]) == (two.nour["account_id"], 1, sent["at"])
        ack(phone, got)
        nothing_more(phone)
    assert rows(server) == []


def test_what_waited_comes_in_order_after_ready(server, two):
    words = [f"number {i}" for i in range(30)]
    write(server, two.nour, two.chat, *words)
    with server.live(two.mona) as phone:
        got = [phone.next() for _ in words]
        assert [one["text"] for one in got] == words
        assert [one["seq"] for one in got] == list(range(1, 31))
        # It says that it saved some of them, and is gone.
        ack(phone, *got[:10])
        nothing_more(phone)
    with server.live(two.mona) as phone:
        again = [phone.next() for _ in words[10:]]
        # The same ids, so the phone knows them.
        assert again == got[10:]
        nothing_more(phone)
        ack(phone, *again)
        nothing_more(phone)
    assert rows(server) == []


def test_only_so_many_are_on_their_way(server, two, monkeypatch):
    monkeypatch.setattr(live_api, "_ON_THE_WAY", 5)
    words = [f"number {i}" for i in range(12)]
    write(server, two.nour, two.chat, *words)
    with server.live(two.mona) as phone:
        got = [phone.next() for _ in range(5)]
        nothing_more(phone)
        ack(phone, *got[:2])
        got += [phone.next() for _ in range(2)]
        nothing_more(phone)
        ack(phone, *got[2:])
        got += [phone.next() for _ in range(5)]
        nothing_more(phone)
    assert [one["text"] for one in got] == words


def test_an_item_that_is_stored_late_with_a_lower_position(server, two):
    write(server, two.nour, two.chat, "first", "second")

    async def expires(db, days: int) -> None:
        first = (await db.scalars(select(m.QueueItem).order_by(m.QueueItem.position))).first()
        first.expires_at = server.time.replace(year=server.time.year + days)

    # As if the first were not there yet.
    server.db(lambda db: expires(db, -1))
    with server.live(two.mona) as phone:
        assert phone.next()["text"] == "second"
        nothing_more(phone)
        server.db(lambda db: expires(db, 1))
        # At the next ping at the latest.
        phone.send({"type": "ping"})
        both = [phone.next(), phone.next()]
        assert [one.get("text") for one in both if one["type"] == "item"] == ["first"]


def test_it_is_deleted_after_the_phone_and_the_engine(server, two):
    with_an_engine(server)
    write(server, two.nour, two.chat, "phone first", "engine first")
    with server.live(two.mona) as phone:
        one, other = phone.next(), phone.next()
        ack(phone, one)
        nothing_more(phone)
        analysed(server, other)
        # Each of them still needs the other half.
        assert len(rows(server)) == 2
        analysed(server, one)
        assert [str(row.item_id) for row in rows(server)] == [other["item_id"]]
        ack(phone, other)
        nothing_more(phone)
        assert rows(server) == []
    with server.live(two.mona) as phone:
        nothing_more(phone)


def test_the_phone_and_the_engine_at_the_same_moment(server, two):
    """Neither may think that the other one will delete it."""
    with_an_engine(server)
    write(server, two.nour, two.chat, *(f"number {i}" for i in range(40)))
    queue, me = server.tools.queue, uuid.UUID(two.mona["account_id"])
    items = [(row.item_id, row.event_id) for row in rows(server)]

    async def engine(event_id: uuid.UUID) -> None:
        async with server.tools.sessions.begin() as db:
            await queue.analysed(db, event_id, server.time)

    async def both() -> None:
        for item_id, event_id in items:
            await asyncio.gather(queue.saved(me, [item_id], server.time), engine(event_id))

    server.client.portal.call(both)
    assert rows(server) == []


def test_only_the_own_items_can_be_acknowledged(server, two):
    write(server, two.nour, two.chat, "for Mona")
    [row] = rows(server)
    with server.live(two.nour) as phone:
        for ids in [[str(row.item_id)], [str(uuid.uuid4())]]:
            phone.send({"type": "ack", "item_ids": ids})
            nothing_more(phone)
        for wrong in [{}, {"item_ids": []}, {"item_ids": ["x"]}, {"item_ids": str(row.item_id)}]:
            phone.socket.send_json({"type": "ack"} | wrong)
            assert phone.next()["error"]["code"] == "bad_request"
    assert len(rows(server)) == 1


def test_after_30_days_it_is_given_up(server, two):
    write(server, two.nour, two.chat, "old")
    day = server.time
    forget = lambda: server.client.portal.call(server.tools.queue.forget_old, server.time)  # noqa: E731
    server.time = day.replace(month=1, year=day.year + 1, day=24, hour=9, minute=40)
    assert forget() == 0
    server.later(minutes=2)

    # Also when the cleaning has not run yet.
    async def waiting():
        return await server.tools.queue.waiting(uuid.UUID(two.mona["account_id"]), set(), 9, server.time)

    assert server.client.portal.call(waiting) == []
    assert forget() == 1
    assert rows(server) == []


def test_the_cleaning_goes_on_after_an_error(server, monkeypatch, logs):
    counts = iter([RuntimeError("private words"), 3])

    async def forget(_) -> int:
        one = next(counts)
        if isinstance(one, Exception):
            raise one
        return one

    monkeypatch.setattr("edrak_server.main._CLEAN_EVERY_S", 0)
    monkeypatch.setattr(server.tools.queue, "forget_old", forget)

    async def run() -> None:
        job = asyncio.create_task(_clean(server.tools))
        async with asyncio.timeout(20):
            while "queue_cleaned" not in logs.getvalue():
                await asyncio.sleep(0.01)
        job.cancel()

    server.client.portal.call(run)
    written = logs.getvalue()
    assert "queue_not_cleaned" in written
    assert '"queue_cleaned", "count": 3' in written
    assert "private words" not in written


def test_what_cannot_be_opened_does_not_hold_up_the_rest(server, two, logs):
    write(server, two.nour, two.chat, "broken", "good")
    [broken, _] = rows(server)
    changed = broken.payload[:-1] + bytes([broken.payload[-1] ^ 1])
    server.db(
        lambda db: db.execute(update(m.QueueItem).where(m.QueueItem.item_id == broken.item_id).values(payload=changed))
    )
    with server.live(two.mona) as phone:
        assert phone.next()["text"] == "good"
        nothing_more(phone)
        nothing_more(phone)
    assert logs.getvalue().count("item_unreadable") == 1


def test_a_server_with_another_key_leaves_the_items_alone(server, two, tmp_path):
    write(server, two.nour, two.chat, "closed with the old key")
    old, server.tools.queue._keys = server.tools.queue._keys, QueueKeys(tmp_path / "other", server.time)
    write(server, two.nour, two.chat, "with the new key")
    with server.live(two.mona) as phone:
        assert phone.next()["text"] == "with the new key"
        nothing_more(phone)
    server.tools.queue._keys = old
    with server.live(two.mona) as phone:
        assert phone.next()["text"] == "closed with the old key"


def test_what_waits_survives_a_new_key(server, two, tmp_path):
    keys = server.tools.queue._keys = QueueKeys(tmp_path / "other", server.time)

    def later(days: int) -> tuple[dict, dict]:
        """The access tokens end after 15 minutes."""
        server.later(days=days)
        return server.sign_in("nour@mail.example"), server.sign_in("mona@mail.example")

    write(server, two.nour, two.chat, "too old in the end")
    nour, _ = later(29)
    write(server, nour, two.chat, "a day before the change")
    nour, mona = later(3)
    keys.turn(server.time)
    write(server, nour, two.chat, "after")
    assert len({one.key_id for one in rows(server)}) == 2
    with server.live(mona) as phone:
        assert [phone.next()["text"] for _ in range(2)] == ["a day before the change", "after"]


def test_blocking_removes_what_waits(server, two):
    omar = server.person("Omar")
    other = server.ask(omar, "POST", "/v1/conversations", {"account_id": two.mona["account_id"]}).json()
    write(server, two.nour, two.chat, "from Nour")
    write(server, omar, other["conversation_id"], "from Omar")
    write(server, two.mona, two.chat, "from Mona")
    server.ask(two.mona, "PUT", f"/v1/blocks/{two.nour['account_id']}", {})
    write(server, two.nour, two.chat, "later")
    with server.live(two.mona) as phone:
        assert phone.next()["text"] == "from Omar"
        nothing_more(phone)
    # What Mona said before still reaches Nour.
    with server.live(two.nour) as phone:
        assert phone.next()["text"] == "from Mona"
        nothing_more(phone)


def test_a_new_phone_gets_what_waits(server, two):
    write(server, two.nour, two.chat, "hello")
    with server.live(two.mona) as phone:
        first = phone.next()
        again = server.sign_in("mona@mail.example", uuid.uuid4())
        assert phone.next() == {"type": "signed_out", "why": "other_phone"}
    with server.live(again) as phone:
        assert phone.next() == first
        ack(phone, first)
        nothing_more(phone)
    assert rows(server) == []
