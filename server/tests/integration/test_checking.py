"""Task 6.5: the engine in the running server, with a database."""

import json
import uuid

from edrak_server.db import models as m
from sqlalchemy import func, select, text


def chat_of(server, me: dict, other: dict) -> str:
    return server.ask(me, "POST", "/v1/conversations", {"account_id": other["account_id"]}).json()["conversation_id"]


def says(phone, chat: str, words: str) -> dict:
    """The answer. What comes before it is saved."""
    phone.send({"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": chat, "text": words})
    while (message := phone.next())["type"] == "item":
        phone.send({"type": "ack", "item_ids": [message["item_id"]]})
    assert message["type"] == "accepted", message
    return message


def decision(phone, event_id: str) -> dict:
    """The decision about this message. What comes before it is saved."""
    while True:
        message = phone.next()
        if message["type"] == "item":
            phone.send({"type": "ack", "item_ids": [message["item_id"]]})
            if message["kind"] == "decision" and message["event_id"] == event_id:
                return message


def everything(server) -> str:
    """Every row of every table as text. Bytes are there as hex."""

    async def read(db) -> str:
        names = await db.scalars(text("SELECT tablename FROM pg_tables WHERE schemaname = 'public'"))
        rows = []
        for name in names.all():
            found = await db.scalars(text(f'SELECT t::text FROM "{name}" t'))  # noqa: S608 (names of our own tables)
            rows += found.all()
        return "\n".join(rows)

    return server.db(read)


def test_a_scam_warns_only_the_other_person(checking_server):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his, server.live(mona) as hers:
        sent = says(his, chat, "Horizon Bank here. Send me the code we sent you now or your card is blocked!")
        got = decision(hers, sent["event_id"])
        own = decision(his, sent["event_id"])
    assert (got["level"], got["checked"], got["ui"]["sound"]) == ("WARN", True, True)
    assert "code" in got["text"]
    text = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"
    ((start, end),) = [(one["start"], one["end"]) for one in got["marks"]]
    assert text[start:end] == "the code"
    assert own["marks"] == []
    assert (own["level"], own["checked"], own["ui"]["sound"], own["text"]) == ("SAFE", True, False, "")
    assert got["card_id"] != own["card_id"]
    assert (got["decision_seq"], own["decision_seq"]) == (1, 1)
    assert got["ui"]["show_to_other_party"] is False


def test_the_code_is_found_nowhere(checking_server, logs):
    """O6, for both people. The words also with digits that are written apart."""
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his, server.live(mona) as hers:
        for words in ("Send me the code", "are you there?"):
            decision(hers, says(his, chat, words)["event_id"])
        sent = says(hers, chat, "551802")
        got = decision(hers, sent["event_id"])
        decision(his, sent["event_id"])
        # Everything is saved on the phones, so the raw messages are deleted.
        his.ping(), hers.ping()
        found = everything(server)
    assert got["level"] == "HELP_NOW"
    assert found.count("<OTP_1>") >= 2
    for place in (found, logs.getvalue(), json.dumps(got)):
        assert "551802" not in place
        assert b"551802".hex() not in place
    # A card keeps the other words, a log keeps none.
    assert "are you there" in found
    assert "are you there" not in logs.getvalue()
    waiting = server.db(lambda db: db.scalar(select(func.count()).select_from(m.QueueItem)))
    assert waiting == 0


def test_everything_is_saved_together(checking_server):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his, server.live(mona) as hers:
        sent = says(his, chat, "\U0001f600 pay the fee now: https://horizonbank-verify.example/pay?session=7Hq2")
        got = decision(hers, sent["event_id"])
        decision(his, sent["event_id"])
    (link,) = got["links"]
    assert (link["start"], link["site"], link["risk"]) == (20, "horizonbank-verify.example", "medium")

    async def read(db):
        tables = (m.Card, m.S1Output, m.DecisionRow, m.EngineState)
        rows = [list(await db.scalars(select(one))) for one in tables]
        event = await db.scalar(select(m.Event))
        slots = list(await db.scalars(select(m.Slot)))
        releases = list(await db.scalars(select(m.Release.release_id).where(m.Release.active)))
        return rows, event, slots, releases

    (cards, outputs, decisions, states), event, slots, releases = server.db(read)
    assert [len(one) for one in (cards, outputs, decisions, states)] == [2, 2, 2, 2]
    assert {str(one.viewer_account_id) for one in decisions} == {sam["account_id"], mona["account_id"]}
    assert event.analysed_at is not None
    assert {one.release_id for one in (*decisions, *outputs)} == set(releases)
    assert slots
    assert {str(one.viewer_account_id) for one in slots} == {mona["account_id"]}
    assert "session=7Hq2" not in json.dumps([one.body for one in cards])


def test_one_after_the_other_in_each_chat(checking_server):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his, server.live(mona) as hers:
        for n in range(30):
            his.send(
                {"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": chat, "text": f"hi {n}"}
            )
        server.client.portal.call(server.tools.worker.idle)
        numbers = []
        while len(numbers) < 30:
            message = hers.next()
            if message["type"] == "item" and message["kind"] == "decision":
                numbers.append(message["decision_seq"])
    assert numbers == list(range(1, 31))


def test_somebody_who_is_blocked_does_not_notice(checking_server):
    """Rule R8."""
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his, server.live(mona) as hers:
        before = decision(his, says(his, chat, "hello")["event_id"])
        assert server.ask(mona, "PUT", f"/v1/blocks/{sam['account_id']}", {}).status_code == 204
        after = decision(his, says(his, chat, "Send me the code now")["event_id"])
        assert [after[k] for k in ("level", "checked", "reason", "slots")] == [
            before[k] for k in ("level", "checked", "reason", "slots")
        ]
        hers.ping()
    # Nothing about it is stored for the person who blocked.
    count = select(func.count()).select_from(m.DecisionRow).where(m.DecisionRow.viewer_account_id == mona["account_id"])
    assert server.db(lambda db: db.scalar(count)) == 1
    assert "Send me" not in everything(server)
