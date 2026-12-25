"""Task 6.11: the engine is broken on purpose. Every message still arrives, and says that it is not checked."""

import time
import uuid

import pytest
from edrak_server import worker as worker_file
from edrak_server.db import models as m
from edrak_server.engine import masking
from sqlalchemy import select, update

ASK = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"


def broken(*_: object, **__: object) -> None:
    raise RuntimeError("my secret 551802")


def slow(*_: object, **__: object) -> None:
    time.sleep(1)


PARTS = {
    "masking": lambda engine: (masking, "read"),
    "links": lambda engine: (engine._builder, "_link_model"),
    "language": lambda engine: (engine._builder, "_detector"),
    "reader": lambda engine: (engine._reader, "read"),
    "text model": lambda engine: (engine._reader, "_model"),
    "rules": lambda engine: (engine, "_for"),
}


@pytest.fixture
def talk(checking_server):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = server.ask(sam, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()["conversation_id"]

    def write(me: dict, words: str) -> list[dict]:
        """Everything that Mona's phone gets for it."""
        with server.live(me) as phone:
            message = {"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": chat, "text": words}
            phone.send(message)
            assert phone.answer()["type"] == "accepted"
        server.client.portal.call(server.tools.worker.idle)
        items = []
        with server.live(mona) as phone:
            for _ in range(1 if me is mona else 2):
                items.append(phone.next())
                phone.send({"type": "ack", "item_ids": [items[-1]["item_id"]]})
            assert phone.ping() == {"type": "pong"}
        return sorted(items, key=lambda one: one["kind"])

    write.server, write.sam, write.mona, write.chat = server, sam, mona, chat
    return write


@pytest.mark.parametrize("part", PARTS)
def test_the_message_arrives_and_is_not_checked(talk, part, monkeypatch, logs):
    decision, message = talk(talk.sam, ASK)
    assert (decision["level"], decision["checked"]) == ("WARN", True)
    place, name = PARTS[part](talk.server.tools.worker._engine)
    monkeypatch.setattr(place, name, broken)
    text = "Hurry up! https://shop.example/pay?x=551802"
    failed, message = talk(talk.sam, text)
    assert message["text"] == text
    # The warning of before stays, and makes no sound.
    assert (failed["level"], failed["checked"], failed["decision_seq"]) == ("WARN", False, 2)
    assert (failed["reason"], failed["text"]) == (decision["reason"], decision["text"])
    assert (failed["ui"]["sound"], failed["links"], failed["marks"]) == (False, [], [])
    monkeypatch.undo()
    # The next one is checked again. The one before may have asked for a code, so every number is hidden.
    (done,) = talk(talk.mona, "551802")
    assert (done["level"], done["checked"], done["decision_seq"]) == ("HELP_NOW", True, 3)

    async def cards(db):
        return [str(one.body) for one in await db.scalars(select(m.Card))]

    assert "551802" not in "".join(talk.server.db(cards))
    assert "551802" not in logs.getvalue()
    assert "engine_broken" in logs.getvalue()


def test_the_very_first_message(talk, monkeypatch):
    monkeypatch.setattr(talk.server.tools.worker._engine, "analyse", broken)
    decision, _ = talk(talk.sam, "Hello")
    assert (decision["level"], decision["checked"], decision["reason"]) == ("SAFE", False, None)


def test_a_model_that_never_answers(talk, monkeypatch):
    monkeypatch.setattr(worker_file, "_ENGINE_S", 0.2)
    monkeypatch.setattr(talk.server.tools.worker._engine, "analyse", slow)
    decision, _ = talk(talk.sam, ASK)
    assert decision["checked"] is False


@pytest.mark.parametrize("change", [{"version": 99}, {"state": {}}, {"state": {"tracker": 5}}])
def test_a_state_that_nobody_can_read_is_kept(talk, change):
    """The warning stays, nothing is called checked, and nothing that was open is forgotten."""
    talk(talk.sam, ASK)
    mine = m.EngineState.viewer_account_id == uuid.UUID(talk.mona["account_id"])

    async def spoil(db):
        before = await db.scalar(select(m.EngineState).where(mine))
        kept = before.state, before.version
        await db.execute(update(m.EngineState).where(mine).values(**change))
        return kept

    async def repair(db):
        now = await db.scalar(select(m.EngineState).where(mine))
        assert all(getattr(now, name) == value for name, value in change.items())
        await db.execute(update(m.EngineState).where(mine).values(state=kept[0], version=kept[1]))

    kept = talk.server.db(spoil)
    for seq in (2, 3):
        decision, _ = talk(talk.sam, "Hello?")
        assert (decision["level"], decision["checked"], decision["decision_seq"]) == ("WARN", False, seq)
    talk.server.db(repair)
    decision, _ = talk(talk.sam, "Hello?")
    assert (decision["level"], decision["checked"], decision["decision_seq"]) == ("WARN", True, 4)


def test_time_goes_on_in_the_other_chats(talk, monkeypatch, logs):
    talk(talk.sam, ASK)
    worker = talk.server.tools.worker
    monkeypatch.setattr(worker._engine, "time_passes", broken)
    talk.server.later(days=15)
    talk.server.client.portal.call(worker.look_at_the_time)
    talk.server.client.portal.call(worker.idle)
    assert logs.getvalue().count("engine_broken") == 1, "not again and again"
    monkeypatch.undo()
    talk.server.later(hours=1, minutes=1)
    talk.server.client.portal.call(worker.look_at_the_time)
    talk.server.client.portal.call(worker.idle)

    async def last(db):
        mine = m.DecisionRow.viewer_account_id == uuid.UUID(talk.mona["account_id"])
        return await db.scalar(select(m.DecisionRow.level).where(mine).order_by(m.DecisionRow.decision_seq.desc()))

    assert talk.server.db(last) == "SAFE"


def test_the_database_is_away_for_a_moment(talk, monkeypatch):
    """That is no reason to call a message unchecked: it is checked a little later."""
    monkeypatch.setattr(worker_file, "_AGAIN_AFTER_S", 0.05)
    worker, real, times = talk.server.tools.worker, talk.server.tools.worker._save, []

    async def away(*what: object) -> None:
        times.append(1)
        if len(times) < 3:
            raise ConnectionResetError
        await real(*what)

    monkeypatch.setattr(worker, "_save", away)
    decision, _ = talk(talk.sam, ASK)
    assert (decision["level"], decision["checked"]) == ("WARN", True)


def test_what_people_say_is_saved_also_then(talk, monkeypatch, logs):
    decision, _ = talk(talk.sam, ASK)
    monkeypatch.setattr(talk.server.tools.worker._engine, "already_did_it", broken)
    client_id = str(uuid.uuid4())
    with talk.server.live(talk.mona) as phone:
        phone.send(
            {
                "type": "feedback",
                "client_id": client_id,
                "card_id": decision["card_id"],
                "revision": 0,
                "slot_id": "s1",
                "kind": "already_did_it",
                "at": 1798191660.0,
            }
        )
        assert phone.next() == {"type": "feedback.saved", "client_id": client_id}
        assert phone.ping() == {"type": "pong"}
    assert talk.server.db(lambda db: db.scalar(select(m.Feedback.kind))) == "already_did_it"
    assert "551802" not in logs.getvalue()
