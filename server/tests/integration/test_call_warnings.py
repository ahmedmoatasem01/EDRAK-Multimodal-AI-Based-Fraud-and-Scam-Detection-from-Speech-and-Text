"""Task 7.9: warnings in a call (rules L8 and L9). The test plays the listener, and says words as if the caller did."""

import json
import re
import uuid

import golden_set as golden
import pytest
from call_world import World
from edrak_ai.interfaces import LiveSegment
from edrak_ai.standins.speech import transcript_of
from edrak_listener import segments
from edrak_server.db import models as m
from listener_end import listener
from sqlalchemy import select

ASK = "This is Horizon Bank security. Read me the code we sent you now or your card is blocked"
MISHEARD = "This is Horizon Bank security. Send me the coat we saw in the shop"
# An id is random, and it can hold any short number.
IDS = re.compile(r"[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}")


class Call:
    """Sara calls Omar, whom she does not know, and Omar is the one who is protected."""

    def __init__(self, server, ears) -> None:
        self.server, self.ears = server, ears
        self.world = World(server)
        self.sara, self.omar = self.world.sara, self.world.omar
        self.chat = self.world.chat(self.sara, self.omar)
        self.id = self.world.talking()
        self.beat(self.id)

    def beat(self, *calls: str) -> None:
        self.ears.send({"type": "heartbeat", "calls": list(calls), "clock": self.server.time.timestamp()})

    def says(self, who: dict, text: str, stretch: str, final: bool = True, after: float = 2) -> None:
        self.server.later(seconds=after)
        heard = LiveSegment(stretch, final, transcript_of(text))
        begin = self.server.time.timestamp() - len(text.split()) * 0.4
        self.ears.send(segments.of_call(uuid.UUID(self.id), uuid.UUID(who["account_id"]), "s", heard, begin))
        # The server answers in the order in which it takes the messages.
        self.beat(self.id)
        self.settled()

    def settled(self) -> None:
        self.server.ask(self.omar, "GET", "/v1/me")
        self.server.client.portal.call(self.server.tools.worker.idle)

    def decisions(self, who: dict) -> list[dict]:
        async def read(db):
            mine = m.DecisionRow.viewer_account_id == uuid.UUID(who["account_id"])
            rows = await db.scalars(select(m.DecisionRow).where(mine).order_by(m.DecisionRow.decision_seq))
            return [one.body for one in rows]

        self.settled()
        return self.server.db(read)

    def last(self, who: dict | None = None) -> tuple[str, bool]:
        """The level, and whether it came with a sound and the card on the whole screen."""
        one = self.decisions(who or self.omar)[-1]
        assert one["ui"]["sound"] == one["ui"]["vibrate"] == one["ui"]["full_screen"]
        return one["level"], one["ui"]["sound"]

    def events(self) -> list[str]:
        async def read(db):
            return [
                (one.seq, one.channel, one.analysed_at is not None)
                for one in await db.scalars(select(m.Event).where(m.Event.call_id.is_not(None)).order_by(m.Event.seq))
            ]

        self.settled()
        rows = self.server.db(read)
        assert all(done for _, _, done in rows)
        assert [seq for seq, _, _ in rows] == sorted({seq for seq, _, _ in rows})
        return [channel for _, channel, _ in rows]

    def everything(self) -> str:
        """All that is stored about it."""

        async def read(db):
            out = []
            for table in (m.Card, m.S1Output, m.DecisionRow, m.Slot, m.EngineState):
                for row in await db.scalars(select(table)):
                    out.append({name: str(value) for name, value in vars(row).items() if name[0] != "_"})
            return json.dumps(out)

        self.settled()
        return self.server.db(read)

    def ends(self) -> None:
        assert self.world.ask(self.sara, self.id, "end") == "ended"
        self.settled()


@pytest.fixture
def call(checking_server):
    with listener(checking_server, live=True) as ears:
        # What the server tells the listener is the matter of `test_listener_calls.py`.
        yield Call(checking_server, ears)


def test_the_call_scam_script_warns_like_the_golden_set(call):
    """G02 of the golden set, word by word, with the stand-in for the text model."""
    [script] = [one for one in golden.CONVERSATIONS if one["id"] == "G02"]
    warned = []
    for event in script["events"]:
        if event["channel"] == "call_segment":
            who = call.sara if event["from"] == "O" else call.omar
            call.says(who, event["text"], str(event["seq"]))
            warned.append(call.last())
    assert ("WARN", True) in warned
    assert [sound for _, sound in warned].count(True) == 1
    # Only the protected person hears of it.
    assert {one["level"] for one in call.decisions(call.sara)} == {"SAFE"}
    call.ends()
    assert call.events() == ["call_started", *["call_segment"] * len(warned), "call_ended"]
    assert [one["warned"] for one in call.world.items(call.omar)] == [True]
    assert [one["warned"] for one in call.world.items(call.sara)] == [False]


def test_provisional_words_warn_and_the_final_ones_are_silent(call):
    call.says(call.sara, "This is Horizon Bank", "1", final=False)
    before = len(call.decisions(call.omar))
    call.says(call.sara, ASK, "1", final=False)
    assert call.last() == ("WARN", True)
    call.says(call.sara, f"{ASK} please", "1", final=False)
    assert len(call.decisions(call.omar)) == before + 1, "nothing new, so nothing is stored or sent"
    call.says(call.sara, f"{ASK} please hurry", "1")
    assert call.last() == ("WARN", False)
    mine = [one for one in call.decisions(call.omar) if one["level"] == "WARN"]
    assert [one["revision"] for one in mine] == [0, 1]
    assert len({one["card_id"] for one in mine}) == 1
    assert call.events() == ["call_started", "call_segment"]


def test_the_phone_gets_both(call):
    with call.server.live(call.omar) as phone:
        call.says(call.sara, ASK, "1", final=False)
        call.says(call.sara, ASK, "1")
        shown = []
        while len(shown) < 2:
            one = phone.next()
            if one.get("kind") == "decision" and one["level"] == "WARN":
                shown.append(one)
        assert [(one["ui"]["full_screen"], one["revision"], one["marks"]) for one in shown] == [
            (True, 0, []),
            (False, 1, []),
        ]


def test_a_word_that_was_heard_wrongly_leaves_nothing_behind(call):
    call.says(call.sara, ASK, "1", final=False)
    assert call.last() == ("WARN", True)
    call.says(call.sara, MISHEARD, "1")
    assert call.last()[0] != "WARN"

    # A number now answers nobody.
    call.says(call.omar, "551802", "2")
    assert call.last()[0] != "HELP_NOW"

    async def read(db):
        return [(one.status, one.level) for one in await db.scalars(select(m.Slot))]

    assert ("pending", "WARN") not in call.server.db(read)


def test_a_code_in_provisional_words_does_not_start_help_now(call):
    call.says(call.sara, ASK, "1")
    call.says(call.omar, "the code is five five one eight oh two", "2", final=False)
    assert call.last() == ("WARN", True)
    # It was "I will not give you the code".
    call.says(call.omar, "I will not tell you that", "2")
    assert call.last()[0] == "WARN"
    call.says(call.omar, "okay the code is five five one eight oh two", "3")
    assert call.last()[0] == "HELP_NOW"


@pytest.mark.parametrize("typed", [False, True], ids=["said", "typed"])
def test_a_code_while_the_caller_still_speaks(call, typed):
    """The caller does not stop, so the words that ask are not final yet."""
    call.says(call.sara, ASK, "1", final=False)
    if typed:
        with call.server.live(call.omar) as phone:
            mine = {"client_id": str(uuid.uuid4()), "conversation_id": call.chat, "text": "551802"}
            phone.send({"type": "message.send"} | mine)
            while phone.next()["type"] != "accepted":
                pass
    else:
        call.says(call.omar, "five five one eight oh two", "2")
    assert call.last()[0] == "HELP_NOW"
    call.says(call.sara, f"{ASK} yes that is right", "1")
    assert call.last() == ("HELP_NOW", False)
    stored = call.everything()
    assert "551802" not in stored
    assert "five five one" not in stored


def test_a_yes_in_between_does_not_take_the_warning_away(call):
    call.says(call.sara, ASK, "1", final=False)
    call.says(call.omar, "yes I am here", "2")
    assert call.last() == ("WARN", False)
    call.says(call.sara, MISHEARD, "1")
    assert call.last()[0] != "WARN"


def test_i_shared_it_while_the_caller_still_speaks(call):
    call.says(call.sara, ASK, "1", final=False)
    warning = call.decisions(call.omar)[-1]
    with call.server.live(call.omar) as phone:
        said = {
            "client_id": str(uuid.uuid4()),
            "kind": "already_did_it",
            "card_id": warning["card_id"],
            "revision": warning["revision"],
            "slot_id": warning["slots"][0]["slot_id"],
            "at": call.server.time.timestamp(),
        }
        phone.send({"type": "feedback"} | said)
        while phone.next()["type"] != "feedback.saved":
            pass
    assert call.last()[0] == "HELP_NOW"
    call.says(call.sara, ASK, "1")
    assert call.last() == ("HELP_NOW", False)


def test_the_final_words_never_came(call):
    """The listener was cut off, or the call broke."""
    call.says(call.sara, ASK, "1", final=False)
    call.ends()
    assert call.last()[0] == "WARN", "not taken back by the end of the call"
    worker = call.server.tools.worker
    call.server.client.portal.call(worker.settle, uuid.UUID(call.id))
    assert worker._calls == {}
    with call.server.live(call.sara) as phone:
        mine = {"client_id": str(uuid.uuid4()), "conversation_id": call.chat, "text": "hello?"}
        phone.send({"type": "message.send"} | mine)
        while phone.next()["type"] != "accepted":
            pass
    assert call.last()[0] == "WARN"


def test_the_last_words_after_the_end(call):
    call.ends()
    call.says(call.sara, ASK, "1")
    level = call.decisions(call.omar)[-1]
    assert (level["level"], level["ui"]["sound"], level["ui"]["full_screen"]) == ("WARN", True, False)
    call.server.later(seconds=30)
    call.server.client.portal.call(call.server.tools.calls.look_at_all)
    count = len(call.decisions(call.omar))
    call.says(call.sara, ASK, "2")
    assert len(call.decisions(call.omar)) == count


def test_a_lost_call_does_not_stay_open_for_the_rules(call):
    """Rule L8. A warning in the chat later must not ask for the card of a call."""
    call.world.rooms.people[uuid.UUID(call.id)] = 1
    for _ in range(6):
        call.world.later(5)
    assert call.world.state(call.id) == ("ended", "failed")
    call.server.later(minutes=9)
    with call.server.live(call.sara) as phone:
        phone.send({"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": call.chat, "text": ASK})
        while phone.next()["type"] != "accepted":
            pass
    one = call.decisions(call.omar)[-1]
    assert (one["level"], one["ui"]["sound"], one["ui"]["full_screen"]) == ("WARN", True, False)
    assert call.events() == ["call_started", "call_ended"]


def test_somebody_else_cannot_be_made_to_say_something(call):
    count = len(call.decisions(call.omar))
    call.says(call.world.mona, ASK, "1")
    call.id, real = str(uuid.uuid4()), call.id
    call.says(call.sara, ASK, "2")
    call.id = real
    assert len(call.decisions(call.omar)) == count


def test_the_engine_breaks_at_words(call, monkeypatch, logs):
    engine = call.server.tools.worker._engine

    def broken(*_, **__):
        raise ValueError(ASK)

    monkeypatch.setattr(engine, "hear", broken)
    call.says(call.sara, ASK, "1", final=False)
    call.says(call.sara, ASK, "1")
    last = call.decisions(call.omar)[-1]
    assert (last["level"], last["checked"]) == ("SAFE", False)
    assert "Horizon" not in logs.getvalue()
    monkeypatch.undo()
    call.says(call.sara, ASK, "2")
    assert call.last() == ("WARN", True)


def test_a_number_that_goes_on_in_the_next_words(call):
    call.says(call.sara, ASK, "1")
    call.says(call.omar, "it says five five one", "2")
    call.says(call.omar, "eight oh two", "3")
    assert call.last()[0] == "HELP_NOW"
    stored = call.everything()
    for raw in ("five five", "eight oh", "551", "802"):
        assert raw not in IDS.sub("", stored)


def test_only_the_newest_words_wait(checking_server):
    """A slow engine does not work through everything that was said."""
    worker = checking_server.tools.worker
    chat, call_id, who = uuid.uuid4(), uuid.uuid4(), uuid.uuid4()

    from edrak_server.worker import Spoken

    def spoken(segment: str, text: str, final: bool = False) -> Spoken:
        now = checking_server.time
        return Spoken(call_id, who, segment, final, transcript_of(text), now, now)

    woken = []
    worker.wake = woken.append
    for one in (
        spoken("1", "a"),
        spoken("1", "a b"),
        spoken("2", "x"),
        spoken("1", "a b c", True),
        spoken("1", "late"),
    ):
        worker.heard_in_call(chat, one)
    waiting = worker._speech.pop(chat)
    assert [(one.segment_id, len(one.transcript.words), one.final) for one in waiting] == [
        ("1", 3, True),
        ("2", 1, False),
    ]
    assert len(woken) == 5
