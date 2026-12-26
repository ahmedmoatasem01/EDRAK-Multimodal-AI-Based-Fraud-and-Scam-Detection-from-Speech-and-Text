"""Task 6.10: what people say about a warning."""

import uuid

import golden_set as golden
import pytest
from edrak_server.db import models as m
from sqlalchemy import select, text

ASK = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"


class Talk:
    """Sam writes to Mona, and Mona's phone gets the decisions."""

    def __init__(self, server) -> None:
        self.server = server
        self.sam, self.mona = server.person("Sam"), server.person("Mona")
        path, body = "/v1/conversations", {"account_id": self.mona["account_id"]}
        self.chat = server.ask(self.sam, "POST", path, body).json()["conversation_id"]

    def write(self, me: dict, words: str) -> None:
        with self.server.live(me) as phone:
            message = {"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": self.chat}
            phone.send(message | {"text": words})
            assert phone.answer()["type"] == "accepted"
        self.server.client.portal.call(self.server.tools.worker.idle)

    def decisions(self, phone, count: int) -> list[dict]:
        """Every item until so many decisions came."""
        found = []
        while len(found) < count:
            item = phone.next()
            assert item["type"] == "item", item
            phone.send({"type": "ack", "item_ids": [item["item_id"]]})
            found += [item] if item["kind"] == "decision" else []
        return found

    def rows(self) -> list[m.Feedback]:
        async def read(db):
            return list(await db.scalars(select(m.Feedback).order_by(m.Feedback.at)))

        return self.server.db(read)


@pytest.fixture
def talk(checking_server) -> Talk:
    return Talk(checking_server)


def about(decision: dict, kind: str, **other) -> dict:
    slots = decision.get("slots") or [{"slot_id": None}]
    return {
        "type": "feedback",
        "client_id": str(uuid.uuid4()),
        "card_id": decision["card_id"],
        "revision": decision["revision"],
        "slot_id": slots[0]["slot_id"],
        "kind": kind,
        "at": 1798191660.25,
    } | other


def test_i_already_did_it_gives_help_now(talk):
    talk.write(talk.sam, ASK)
    with talk.server.live(talk.mona) as phone:
        (warning,) = talk.decisions(phone, 1)
        assert warning["level"] == "WARN"
        said = about(warning, "already_did_it")
        phone.send(said)
        got = [phone.next(), phone.next()]
        (saved,) = [one for one in got if one["type"] == "feedback.saved"]
        (decision,) = [one for one in got if one["type"] == "item"]
        assert saved == {"type": "feedback.saved", "client_id": said["client_id"]}
        assert (decision["level"], decision["reason"]["template"]) == ("HELP_NOW", "help_now:done_request")
        assert decision["help"]["items"] == [{"action": "DISCLOSE_SECRET", "object_type": "OTP"}]
        assert (decision["card_id"], decision["revision"], decision["decision_seq"]) == (warning["card_id"], 1, 2)
        assert decision["slots"][0]["status"] == "done"
        # It says nothing about the message.
        assert not {"checked", "links", "marks"} & set(decision)
        # The phone did not hear the answer and says it again: saved once, and nothing new.
        phone.send({"type": "ack", "item_ids": [decision["item_id"]]})
        phone.send(said)
        assert phone.next() == saved
        # And once more by hand.
        phone.send(about(decision, "already_did_it"))
        assert phone.next()["type"] == "feedback.saved"
        assert phone.ping() == {"type": "pong"}
    assert len(talk.rows()) == 2
    # It ends after 48 hours like any other.
    talk.server.later(hours=49)
    talk.server.client.portal.call(talk.server.tools.worker.look_at_the_time)
    talk.server.client.portal.call(talk.server.tools.worker.idle)
    mona = talk.server.sign_in("mona@mail.example")
    now = talk.server.ask(mona, "GET", f"/v1/conversations/{talk.chat}/protection").json()
    assert now["level"] == "SAFE"


def test_without_a_request_it_is_the_newest_one(talk):
    talk.write(talk.sam, ASK)
    with talk.server.live(talk.mona) as phone:
        (warning,) = talk.decisions(phone, 1)
        phone.send(about(warning, "already_did_it", slot_id=None))
        got = [phone.next(), phone.next()]
    assert "HELP_NOW" in [one.get("level") for one in got]


@pytest.mark.parametrize(
    "kind", ["displayed", "dismiss", "mark_false_alarm", "report_missed_scam", "block_contact", "already_did_it"]
)
def test_only_ids_are_stored(talk, kind):
    talk.write(talk.sam, ASK)
    with talk.server.live(talk.mona) as phone:
        (warning,) = talk.decisions(phone, 1)
        said = about(warning, kind)
        for _ in range(2):
            phone.send(said)
        kinds = [phone.next()["type"] for _ in range(3 if kind == "already_did_it" else 2)]
        assert kinds.count("feedback.saved") == 2
    (row,) = talk.rows()
    assert (row.kind, row.quarantined, str(row.client_id)) == (kind, True, said["client_id"])
    assert (row.card_id, row.revision, row.slot_id) == (warning["card_id"], 0, "s1")
    assert row.at.timestamp() == said["at"]
    fits = {
        "schema": "edrak.feedback/1",
        "viewer_account": str(row.viewer_account_id),
        "card_id": row.card_id,
        "slot_id": row.slot_id,
        "kind": row.kind,
        "at": row.at.timestamp(),
        "quarantined": row.quarantined,
    }
    assert not golden.problems("feedback", fits)

    async def seen(db):
        return await db.scalar(select(m.DecisionRow.displayed_at).where(m.DecisionRow.card_id == row.card_id))

    assert (talk.server.db(seen) == row.at) == (kind == "displayed")


@pytest.mark.parametrize(
    "wrong",
    [
        {"card_id": "my secret 551802"},
        {"revision": 7},
        {"slot_id": "s99"},
        {"kind": "applause"},
        {"at": 5},
        {"at": 1e300},
        {"client_id": "1"},
        {"note": "my secret 551802"},
        {"card_id": "x" * 5000},
    ],
)
def test_anything_else_is_refused_and_not_kept(talk, wrong, logs):
    talk.write(talk.sam, ASK)
    with talk.server.live(talk.mona) as phone:
        (warning,) = talk.decisions(phone, 1)
        phone.socket.send_json(about(warning, "already_did_it") | wrong)
        answer = phone.next()
        # What names a decision that does not exist is refused with its own id, so that the phone stops to send it.
        assert (answer["error"]["code"] if answer["type"] == "error" else answer["code"]) == "bad_request"
        assert phone.ping() == {"type": "pong"}
    assert talk.rows() == []
    assert "551802" not in logs.getvalue()


def test_nobody_speaks_for_somebody_else(talk):
    talk.write(talk.sam, ASK)
    with talk.server.live(talk.mona) as phone:
        (warning,) = talk.decisions(phone, 1)
    with talk.server.live(talk.sam) as phone:
        talk.decisions(phone, 1)
        phone.send(about(warning, "already_did_it"))
        assert phone.next()["type"] == "rejected"

    async def levels(db):
        return list(await db.scalars(text("SELECT level FROM decisions ORDER BY level")))

    assert talk.server.db(levels) == ["SAFE", "WARN"]
