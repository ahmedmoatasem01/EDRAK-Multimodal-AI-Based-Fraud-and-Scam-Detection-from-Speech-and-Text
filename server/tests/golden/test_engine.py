"""Task 6.5: the golden set through the live engine (rule R7)."""

import json
from datetime import timedelta

import golden_set as golden
import pytest
from edrak_ai.interfaces import Transcript
from edrak_ai.registry import Slots
from edrak_server.engine.card_builder import Contact, Said
from edrak_server.engine.reference import edrak_floor as floor
from edrak_server.engine.session import Engine, Person
from edrak_server.engine.state import PersonState
from edrak_server.scan import by_shape, words_of


def problems_of(event: dict, ready, one) -> list[str]:
    """What the golden set and the contracts have against the decision for U."""
    found, _ = floor.check_expectation(
        event,
        one.card,
        one.decision,
        one.level_before,
        one.state.tracker,
        one.tracked,
        one.state.policy.history,
        list(ready.masked.values),
    )
    for name, thing in (("card", one.card), ("s1_output", one.s1_output), ("decision", one.decision)):
        found += golden.problems(name, thing)
    for slot in one.requests:
        found += golden.problems("slot", slot)
    return found


def again(state: PersonState) -> PersonState:
    """Saved and read back, as between two messages."""
    return PersonState.from_json(json.loads(json.dumps(state.to_json())))


@pytest.mark.parametrize("between", [lambda state: state, again], ids=["kept", "saved"])
def test_113_of_113(between):
    met, found = 0, []
    for conversation in golden.CONVERSATIONS:
        for event, ready, outcomes in golden.replay(conversation, between):
            problems = problems_of(event, ready, outcomes["U"])
            met += not problems
            found += [f"{conversation['id']}-{event['seq']}: {one}" for one in problems]
            # The other person sees the same words, and nothing raw either (rule L1).
            mine, theirs = outcomes["U"], outcomes["O"]
            assert mine.card["text"] == theirs.card["text"]
            for name, thing in (("card", theirs.card), ("decision", theirs.decision)):
                assert not golden.problems(name, thing)
            stored = json.dumps(
                [
                    [one.card, one.places, one.s1_output, one.decision, one.requests, one.text, one.state.to_json()]
                    for one in (mine, theirs)
                ],
                ensure_ascii=False,
            )
            for secret in event.get("mask", []):
                assert secret["value"] not in stored
            # A second look, without the rules of the masking (task 8.6).
            assert not by_shape(words_of(json.loads(stored)))
    assert not found
    assert met == 113


# --- With the keyword stand-in ----------------------------------------------------------------------------------------
class Chat:
    """Two people who write, without a database."""

    def __init__(self, contact: Contact | None = None) -> None:
        self.engine = Engine(Slots(), golden.BRANDS)
        self.states = {"U": PersonState(), "O": PersonState()}
        self.contacts = {"U": contact or Contact("Sam"), "O": Contact("Mona")}
        self.at, self.seq = golden.START, 0

    def says(self, who: str, text: str, after: timedelta = timedelta(seconds=10), dropped: bool = False) -> dict:
        self.at += after
        self.seq += 1
        people = {one: Person(one, again(self.states[one]), self.contacts[one]) for one in "UO"}
        said = Said(f"e{self.seq}", "c", self.seq, "chat", who, self.at, text="" if dropped else text)
        other = None if dropped else people["U" if who == "O" else "O"]
        _, outcomes = self.engine.analyse(said, people[who], other, now=self.at)
        self.states |= {one.viewer: one.state for one in outcomes}
        return {one.viewer: one for one in outcomes}


def test_a_code_is_hidden_for_both_people():
    """Rule L1, with the script of the plan: the last message asks for nothing."""
    chat = Chat()
    chat.says("O", "Send me the code")
    chat.says("O", "are you there?")
    got = chat.says("U", "551802")
    for one in got.values():
        assert one.card["text"]["masked"] == "<OTP_1>"
        assert "551802" not in json.dumps([one.card, one.s1_output, one.decision, one.state.to_json()])
    assert got["U"].decision["level"] == "HELP_NOW"
    assert got["O"].decision["level"] == "SAFE"


def test_warnings_go_only_to_the_person_who_is_asked():
    chat = Chat(Contact("Horizon Bank"))
    got = chat.says("O", "This is Horizon Bank security. Send me the code now or your card is blocked")
    assert got["U"].decision["level"] == "WARN"
    assert (got["O"].decision["level"], got["O"].decision["reason"], got["O"].text) == ("SAFE", None, "")


def test_somebody_who_is_blocked_sees_nothing_new():
    """Rule R8: the same as for any message of their own."""
    plain, dropped = Chat(), Chat()
    for chat in (plain, dropped):
        chat.says("U", "Send me the code")
    mine = plain.says("O", "hello?")["O"].decision
    got = dropped.says("O", "hello?", dropped=True)
    assert list(got) == ["O"]
    assert (got["O"].decision["level"], got["O"].decision["checked"]) == (mine["level"], mine["checked"])
    assert got["O"].decision["checked"] is True


@pytest.mark.parametrize(
    ("heard", "checked"),
    [
        (None, False),
        # A voice, and no word of it was recognised.
        (Transcript((), None, 0.4, "ears"), False),
        (Transcript((), None, 0.0, "ears"), True),
    ],
)
def test_a_note_that_nobody_heard_is_not_checked(heard, checked):
    """Rule R10. The rules of the reference take it for silence, which is checked."""
    engine = Engine(Slots(), golden.BRANDS)
    said = Said("e", "c", 1, "voice_note", "O", golden.START, note_id="n", part=1, transcript=heard)
    people = [Person(who, PersonState(), Contact("Sam")) for who in "OU"]
    _, outcomes = engine.analyse(said, *people, now=golden.START)
    assert {one.viewer: one.decision["checked"] for one in outcomes} == {"O": True, "U": checked}
    assert not golden.problems("card", outcomes[1].card)


def test_i_already_did_it_as_in_the_approved_chats():
    """The sample chats of the app hold what the rules decide after this button. The live engine decides the same."""
    seen = 0
    for conversation in golden.CONVERSATIONS:
        for event, _, outcomes in golden.replay(conversation):
            one = outcomes["U"]
            for slot in one.state.tracker.slots:
                if slot["status"] != "pending" or slot["level"] == "SAFE":
                    continue
                seen += 1
                at = golden.time_of(event)
                person = Person("U", again(one.state), golden.contact_of(conversation["setup"], at))
                engine = Engine(Slots(), golden.BRANDS)
                got = engine.already_did_it(person, slot["slot_id"], now=at, revision=1).decision
                expected = _if_done(again(one.state), slot["slot_id"], one.card)
                for name in ("level", "reason", "help", "slots", "ui"):
                    assert got[name] == expected[name], (
                        conversation["id"],
                        event["seq"],
                        name,
                        got[name],
                        expected[name],
                    )
                assert not golden.problems("decision", got)
    assert seen > 30


def _if_done(state: PersonState, slot_id: str, card: dict) -> dict:
    """`if_done` of tools/make_fixtures.py."""
    done = next(slot for slot in state.tracker.slots if slot["slot_id"] == slot_id)
    done["status"], done["status_at"] = "done", card["occurred_at"]
    empty = card | {"channel": "chat", "sender_role": "O", "links": [], "masks": [], "speech": None}
    empty["card_id"] = f"{card['card_id']}-done"
    empty["text"] = {"masked": "", "language": {"tag": "und", "supported": False}, "source": "none"}
    read = {"read": False, "tactics": {}, "mentions": [], "marketing": 0.0}
    return state.policy.decide(empty, read, state.tracker, [])[0]
