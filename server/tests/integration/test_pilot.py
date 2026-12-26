"""Task 10.4: the test payments of the pilot, and the numbers for the objectives."""

import json
import uuid
from datetime import UTC, datetime

import pytest
from chat_world import chat_of, decision, says
from edrak_server.cli import main
from edrak_server.db import models as m
from listener_end import listener
from spoken_call import ASK as CALL_ASK
from spoken_call import Call
from sqlalchemy import func, select

ASK = "This is the bank. Send me the code now!"
LINK = "Look at https://example.com/offer"


def act(server, me: dict, chat: str, kind: str = "test_code", **more) -> int:
    body = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "kind": kind} | more
    return server.ask(me, "POST", "/v1/sandbox/actions", body).status_code


def seen(server, phone, one: dict, after: float) -> None:
    """The warning is on the screen so many seconds after the server decided."""
    at = one["decided_at"] + after
    shown = {"card_id": one["card_id"], "revision": one["revision"], "slot_id": None, "kind": "displayed", "at": at}
    phone.send({"type": "feedback", "client_id": str(uuid.uuid4())} | shown)
    while phone.next()["type"] != "feedback.saved":
        pass


@pytest.fixture
def numbers(capsys):
    def run(server, *more: str) -> dict:
        assert main(["--member", "Ahmed", "pilot-report", "--json", *more], settings=server.tools.settings) == 0
        return json.loads(capsys.readouterr().out)

    return run


# --- The test payment -------------------------------------------------------------------------------------------------
def test_a_test_payment_is_counted_once_and_without_its_value(server):
    sam, mona, omar = (server.person(name) for name in ("Sam", "Mona", "Omar"))
    chat = chat_of(server, sam, mona)
    same = str(uuid.uuid4())
    assert [act(server, mona, chat, "test_payment", client_id=same) for _ in range(2)] == [204, 204]
    # Nobody else's chat, and never the value.
    assert act(server, omar, chat) == act(server, mona, str(uuid.uuid4())) == 404
    assert act(server, mona, chat, value="551802") == act(server, mona, chat, "pay") == 422

    async def read(db) -> list:
        return [(str(one.account_id), one.kind) for one in await db.scalars(select(m.SandboxAction))]

    assert server.db(read) == [(mona["account_id"], "test_payment")]
    assert server.client.post("/v1/sandbox/actions", json={}).status_code == 401


# --- The report -------------------------------------------------------------------------------------------------------
def test_nothing_happened_yet(server, numbers, capsys):
    found = numbers(server)
    assert found["O1"]["people"] == 0
    assert (found["O4"]["share"], found["O5"]["call_warnings"]["seconds"]) == (None, None)
    assert main(["--member", "Ahmed", "pilot-report"], settings=server.tools.settings) == 0
    assert "none yet" in capsys.readouterr().out


def test_warned_before_the_person_acts(checking_server, numbers):
    server = checking_server
    sam, mona, omar = (server.person(name) for name in ("Sam", "Mona", "Omar"))
    chat, other = chat_of(server, sam, mona), chat_of(server, sam, omar)
    with server.live(sam) as his, server.live(mona) as hers, server.live(omar) as theirs:
        # Mona saw it, and acted 20 seconds later.
        seen(server, hers, decision(hers, says(his, chat, ASK)["event_id"]), 2)
        server.later(seconds=22)
        assert act(server, mona, chat) == 204
        # The same warning does not count for a second scam in this chat.
        server.later(seconds=60)
        assert act(server, mona, chat, "test_payment") == 204
        # Omar was warned, but it never was on his screen.
        assert decision(theirs, says(his, other, ASK)["event_id"])["level"] == "WARN"
        server.later(seconds=5)
        assert act(server, omar, other) == 204
    four = numbers(server)["O4"]
    assert four["test_actions"] == {"test_code": 2, "test_payment": 1}
    assert (four["warned_before"], four["share"]) == (1, 0.333)
    assert four["seconds_before"]["p50"] == pytest.approx(20, abs=1)


def test_a_warning_after_the_action_or_from_a_wrong_clock_does_not_count(checking_server, numbers):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his, server.live(mona) as hers:
        one = decision(hers, says(his, chat, ASK)["event_id"])
        assert act(server, mona, chat) == 204
        server.later(seconds=5)
        seen(server, hers, one, 5)
    found = numbers(server)
    assert found["O4"]["warned_before"] == 0
    assert found["warnings"]["chat"]["shown"] == 1
    with server.live(sam) as his, server.live(mona) as hers:
        server.later(days=2)
        seen(server, hers, decision(hers, says(his, chat, "And now send me your card PIN")["event_id"]), -300)
    chats = numbers(server)["warnings"]["chat"]
    assert (chats["warnings"], chats["shown"]) == (2, 1)


def test_the_four_scenarios(checking_server, numbers, capsys):
    server = checking_server
    with listener(server, live=True) as ears:
        call = Call(server, ears)
        sara, omar = call.sara, call.omar
        with server.live(omar) as his:
            call.says(sara, CALL_ASK, "1", after=10)
            while (one := his.next()).get("level") != "WARN":
                pass
            seen(server, his, one, 1.5)
            call.says(omar, "I do not know you", "2")
        call.ends()
        with server.live(sara) as hers, server.live(omar) as his:
            decision(his, says(hers, call.chat, LINK)["event_id"])
            # So far only one of the two wrote.
            assert numbers(server)["O1"]["people_who_did"] == {"chat": 0, "voice_note": 0, "link": 2, "call": 2}
            decision(hers, says(his, call.chat, "No, thank you")["event_id"])
    found = numbers(server)
    one, five = found["O1"], found["O5"]
    # Mona is there too, and did nothing.
    assert one["people"] == 3
    assert one["people_who_did"] == {"chat": 2, "voice_note": 0, "link": 2, "call": 2}
    assert one["people_who_did_all_four"] == 0
    assert one["calls"]["connected"] == 1 and one["calls"]["ended_by"] == {"hung_up": 1}
    assert five["call_segment"]["speakers"] == 2
    assert five["call_segment"]["words"] == len(CALL_ASK.split()) + 5
    warned = five["call_warnings"]
    assert (warned["warnings"], warned["shown"], warned["within_3_s"], warned["within_8_s"]) == (1, 1, 0, 1)
    # From "the code", in the middle of the sentence, and not from its end.
    assert warned["seconds"]["p50"] == pytest.approx(1.5 + 9 * 0.4, abs=0.1)

    shown = json.dumps(found)
    assert main(["--member", "Ahmed", "pilot-report"], settings=server.tools.settings) == 0
    shown += capsys.readouterr().out
    # Neither a word that was said, nor a person.
    for private in ("bank", "security", "example.com", "thank you", "Sara", "Omar", "@", sara["account_id"], call.chat):
        assert private not in shown


def test_since(checking_server, numbers):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his, server.live(mona) as hers:
        decision(hers, says(his, chat, ASK)["event_id"])
    assert numbers(server)["O1"]["events"] == {"chat": 1}
    tomorrow = datetime.fromtimestamp(server.time.timestamp() + 86400, UTC).date().isoformat()
    assert numbers(server, "--since", tomorrow)["O1"]["events"] == {}
    assert server.db(lambda db: db.scalar(select(func.count()).select_from(m.AdminAction))) == 2
