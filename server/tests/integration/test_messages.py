"""Task 5.3: sending."""

import threading
import uuid
from types import SimpleNamespace

import pytest
from edrak_server.db import models as m
from sqlalchemy import select, text
from starlette.websockets import WebSocketDisconnect


@pytest.fixture
def two(server) -> SimpleNamespace:
    nour, mona = server.person("Nour"), server.person("Mona")
    chat = server.ask(nour, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()
    return SimpleNamespace(nour=nour, mona=mona, chat=chat["conversation_id"])


def message(chat: str, words: str = "hello", client_id: str | None = None) -> dict:
    return {
        "type": "message.send",
        "client_id": client_id or str(uuid.uuid4()),
        "conversation_id": chat,
        "text": words,
    }


def say(phone, message: dict) -> dict:
    phone.send(message)
    return phone.answer()


def rows(server, table) -> list:
    async def read(db):
        return list(await db.scalars(select(table)))

    return server.db(read)


def change(server, account: dict, status: str) -> None:
    async def work(db):
        (await db.get(m.AccountRow, uuid.UUID(account["account_id"]))).status = status

    server.db(work)


def test_a_message_sent_ten_times_is_stored_once(server, two):
    one = message(two.chat)
    with server.live(two.nour) as phone:
        first = say(phone, one)
        assert (first["type"], first["client_id"], first["seq"]) == ("accepted", one["client_id"], 1)
        assert first["at"] == server.time.timestamp()
        server.later(minutes=5)
        assert [say(phone, one) for _ in range(5)] == [first] * 5
    # Also after a break, and when the phone changed something.
    with server.live(two.nour) as phone:
        assert [say(phone, one | {"text": "other"}) for _ in range(4)] == [first] * 4
        assert say(phone, message(two.chat))["seq"] == 2
    assert len(rows(server, m.Event)) == 2
    waiting = [server.tools.queue.read(item) for item in rows(server, m.QueueItem)]
    assert [one["text"] for one in waiting] == ["hello", "hello"]
    assert waiting[0] == {
        "type": "item",
        "kind": "message",
        "item_id": waiting[0]["item_id"],
        "event_id": first["event_id"],
        "conversation_id": two.chat,
        "seq": 1,
        "from": two.nour["account_id"],
        "channel": "chat",
        "text": "hello",
        "sent_at": first["at"],
    }


def test_the_words_lie_only_in_the_queue_and_encrypted(server, two):
    words = "send-the-code-551802 ابعت الكود"
    with server.live(two.nour) as phone:
        say(phone, message(two.chat, words))

    async def everything(db):
        tables = await db.scalars(text("SELECT tablename FROM pg_tables WHERE schemaname = 'public'"))
        found = {}
        for name in tables:
            found[name] = str((await db.execute(text(f'SELECT t::text FROM "{name}" t'))).all())  # noqa: S608
        return found

    found = server.db(everything)
    assert "Nour" in found["accounts"]
    assert found["delivery_queue"] != "[]"
    for name, content in found.items():
        for part in ("551802", "send-the-code", "الكود", b"551802".hex(), "ابعت".encode().hex()):
            assert part not in content, name
    [item] = rows(server, m.QueueItem)
    assert server.tools.queue.read(item)["text"] == words
    assert (item.expires_at - item.created_at).days == 30


def test_both_write_at_the_same_time(server, two):
    """The numbers have no gaps and none comes twice."""
    seqs: list[int] = []

    def write(me: dict) -> None:
        with server.live(me) as phone:
            for _ in range(20):
                phone.send(message(two.chat))
            seqs.extend(phone.answer()["seq"] for _ in range(20))

    both = [threading.Thread(target=write, args=(me,)) for me in (two.nour, two.mona)]
    for one in both:
        one.start()
    for one in both:
        one.join(30)
    assert sorted(seqs) == list(range(1, 41))
    # The queue of each person has the order of the chat.
    items = sorted(rows(server, m.QueueItem), key=lambda item: item.position)
    for me in (two.nour, two.mona):
        got = [server.tools.queue.read(item) for item in items if str(item.recipient_account_id) == me["account_id"]]
        assert len(got) == 20
        assert [one["seq"] for one in got] == sorted(one["seq"] for one in got)


def test_the_words_that_can_be_sent(server, two):
    good = ["a", "x" * 4000, "\u0627" * 4000, "👨‍👩‍👧‍👦", "a\nb", "\u0000", " spaces around ", "\u202eabc"]
    bad = {"": "bad_request", "  \n ": "bad_request", "x" * 4001: "too_long"}
    with server.live(two.nour) as phone:
        for words in good:
            assert say(phone, message(two.chat, words))["type"] == "accepted", words[:20]
        for words, code in bad.items():
            one = message(two.chat, words)
            phone.socket.send_json(one)
            assert phone.next() == {"type": "rejected", "client_id": one["client_id"], "code": code}
        # Half of an emoji, as JSON writes it.
        one = message(two.chat, "HERE")
        phone.socket.send_text(str(one).replace("'", '"').replace("HERE", "\\ud83d"))
        assert phone.next()["code"] == "bad_request"
        assert phone.ping() == {"type": "pong"}
    assert [server.tools.queue.read(item)["text"] for item in rows(server, m.QueueItem)] == good


def test_a_message_with_a_wrong_shape(server, two):
    one = message(two.chat)
    no_id = {"type": "error", "error": {"code": "bad_request", "retry_after_s": 0}}
    with server.live(two.nour) as phone:
        for wrong in [{"text": 5}, {"text": None}, {"conversation_id": "x"}, {"more": 1}]:
            phone.socket.send_json(one | wrong)
            assert phone.next() == {"type": "rejected", "client_id": one["client_id"], "code": "bad_request"}
        for wrong in [{"client_id": "x"}, {"client_id": None}, {"client_id": [1]}, {"client_id": {"a": 1}}]:
            phone.socket.send_json(one | wrong)
            assert phone.next() == no_id
    assert rows(server, m.Event) == []


def test_only_in_my_own_chats(server, two):
    omar = server.person("Omar")
    with server.live(omar) as phone:
        for chat in (two.chat, str(uuid.uuid4())):
            assert say(phone, message(chat))["code"] == "not_your_chat"
    assert rows(server, m.Event) == []


def test_the_id_of_somebody_else_is_no_answer(server, two):
    """Two phones can choose the same `client_id`. Nobody hears about the other one."""
    one = message(two.chat)
    with server.live(two.nour) as phone:
        first = say(phone, one)
    with server.live(two.mona) as phone:
        second = say(phone, one)
    assert (first["seq"], second["seq"]) == (1, 2)
    assert first["event_id"] != second["event_id"]


def test_the_state_of_the_two_accounts(server, two):
    with server.live(two.nour) as phone:
        change(server, two.mona, "deleting")
        assert say(phone, message(two.chat))["code"] == "account_gone"
        # A suspension can be a mistake. It comes when the account is back.
        change(server, two.mona, "suspended")
        assert say(phone, message(two.chat))["type"] == "accepted"
        change(server, two.nour, "suspended")
        assert say(phone, message(two.chat))["code"] == "suspended"
        assert phone.next() == {"type": "signed_out", "why": "suspended"}
    assert len(rows(server, m.QueueItem)) == 1


def test_a_blocked_person_sees_no_difference(server, two):
    server.ask(two.mona, "PUT", f"/v1/blocks/{two.nour['account_id']}", {})
    one = message(two.chat)
    with server.live(two.nour) as phone:
        first = say(phone, one)
        assert (first["type"], first["seq"]) == ("accepted", 1)
        assert say(phone, one) == first
        server.ask(two.mona, "DELETE", f"/v1/blocks/{two.nour['account_id']}")
        assert say(phone, one) == first
        assert say(phone, message(two.chat, "after"))["seq"] == 2
    assert [event.dropped for event in rows(server, m.Event)] == [True, False]
    # What was said while they were blocked never comes.
    assert [server.tools.queue.read(item)["text"] for item in rows(server, m.QueueItem)] == ["after"]


def test_from_the_first_message_on_they_are_in_each_others_list(server, two):
    assert server.ask(two.mona, "GET", "/v1/contacts").json() == []
    first = server.time
    with server.live(two.nour) as phone:
        say(phone, message(two.chat))
        server.later(minutes=5)
        say(phone, message(two.chat))
    [contact] = server.ask(two.mona, "GET", "/v1/contacts").json()
    assert (contact["account_id"], contact["saved_name"]) == (two.nour["account_id"], None)
    assert contact["conversation_id"] == two.chat
    assert [chat["conversation_id"] for chat in server.ask(two.mona, "GET", "/v1/conversations").json()] == [two.chat]
    assert [one.first_message_at for one in rows(server, m.Contact)] == [first, first]


def test_without_the_database_there_is_no_answer_and_nothing_is_lost(server, two, monkeypatch):
    one = message(two.chat)

    def broken(*_, **__):
        raise RuntimeError("away")

    with pytest.raises(WebSocketDisconnect), server.live(two.nour) as phone:
        monkeypatch.setattr(server.tools.queue, "put", broken)
        phone.send(one)
        phone.next()
    monkeypatch.undo()
    assert rows(server, m.Event) == []
    with server.live(two.nour) as phone:
        assert say(phone, one)["seq"] == 1
    assert len(rows(server, m.QueueItem)) == 1


def test_the_words_are_in_no_log(server, two, logs, monkeypatch):
    words = "send-the-code-551802"
    with server.live(two.nour) as phone:
        say(phone, message(two.chat, words))
        phone.socket.send_json(message(two.chat, words) | {"more": words})
        assert words not in str(phone.next())

    def broken(*_, **values):
        raise RuntimeError(words)

    monkeypatch.setattr(server.tools.queue, "put", broken)
    with pytest.raises(WebSocketDisconnect), server.live(two.nour) as phone:
        phone.send(message(two.chat, words))
        phone.next()
    written = logs.getvalue()
    assert "socket_failed" in written
    assert "551802" not in written
