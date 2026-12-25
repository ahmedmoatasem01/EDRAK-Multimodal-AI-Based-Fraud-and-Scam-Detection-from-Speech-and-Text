"""Task 6.6: what the engine remembers, how it stays small, and what ends by itself (rules L5, L7 and L10)."""

import json
from datetime import UTC, datetime, timedelta

import golden_set as golden
import pytest
from edrak_ai.registry import Slots
from edrak_server.engine.card_builder import Contact, Said
from edrak_server.engine.session import Engine, Person
from edrak_server.engine.state import VERSION, PersonState, UnknownState

FRIEND = Contact("Omar", saved_name="Omar", first_message_at=golden.START - timedelta(days=900))


class Chat:
    """Mona and somebody who writes to her. Her state is saved and read back before each step."""

    def __init__(self, contact: Contact | None = None) -> None:
        self.engine = Engine(Slots(), golden.BRANDS)
        self.contact = contact or Contact("Sam")
        self.state, self.other = PersonState(), PersonState()
        self.at, self.seq = golden.START, 0

    def _her(self) -> Person:
        saved = json.loads(json.dumps(self.state.to_json()))
        self.state = PersonState.from_json(saved, VERSION)
        return Person("mona", self.state, self.contact)

    def says(self, who: str, text: str):
        self.seq += 1
        her, him = self._her(), Person("sam", self.other, Contact("Mona"))
        said = Said(f"e{self.seq}", "c", self.seq, "chat", who, self.at, text=text)
        first, second = (her, him) if who == "mona" else (him, her)
        _, outcomes = self.engine.analyse(said, first, second, now=self.at)
        return next(one for one in outcomes if one.viewer == "mona")

    def later(self, **time: float) -> None:
        self.at += timedelta(**time)

    def end(self):
        return self.engine.time_passes(self._her(), now=self.at, revision=1)


def test_help_now_ends_after_48_hours():
    chat = Chat()
    chat.says("sam", "Send me the code now")
    help_now = chat.says("mona", "551802")
    assert help_now.decision["level"] == "HELP_NOW"
    assert timedelta(hours=48) < help_now.next_end_at - chat.at < timedelta(hours=48, seconds=5)
    card_id = help_now.card["card_id"]
    # A little early, for example when somebody opens the chat: nothing changes.
    chat.later(hours=47)
    assert chat.end().decision["level"] == "HELP_NOW"
    chat.later(hours=1, seconds=2)
    over = chat.end()
    assert over.decision["level"] == "WARN", "the code was sent, but the request is still open"
    assert (over.decision["card_id"], over.decision["revision"], over.by_itself) == (card_id, 1, True)
    assert not any(over.decision["ui"][k] for k in ("sound", "vibrate", "full_screen"))
    assert not golden.problems("decision", over.decision)
    # Each decision counts, and the next end is later than this one.
    assert over.decision_seq == help_now.decision_seq + 2
    assert over.next_end_at > chat.at


def test_a_request_ends_after_14_days_and_stays_ended():
    chat = Chat(FRIEND)
    asked = chat.says("sam", "Can you send me 500 EGP on FastPay right now?")
    assert asked.decision["level"] == "CAUTION"
    assert timedelta(days=14) < asked.next_end_at - chat.at < timedelta(days=14, seconds=5)
    chat.later(days=14, seconds=2)
    over = chat.end()
    assert (over.decision["level"], over.decision["reason"], over.text) == ("SAFE", None, "")
    assert [(one["status"], one["level"]) for one in over.requests] == [("dropped", "SAFE")]
    assert not chat.state.tracker.slots
    assert over.next_end_at is None
    # It came back to life after 40 days in the reference.
    chat.later(days=26)
    assert chat.says("mona", "Sent \u2705").decision["level"] == "SAFE"


def test_without_the_clock_an_old_request_does_not_come_back_either():
    """The server was off all the time, and the next thing is a message."""
    chat = Chat(FRIEND)
    chat.says("sam", "Can you send me 500 EGP on FastPay right now?")
    chat.later(days=40)
    got = chat.says("mona", "Sent \u2705")
    assert got.decision["level"] == "SAFE"
    assert [one["status"] for one in got.requests] == ["dropped"]


def test_a_hint_about_the_language_ends():
    chat = Chat()
    got = chat.says("sam", "\u0627\u0628\u0639\u062a\u0644\u064a \u0627\u0644\u0643\u0648\u062f")
    assert (got.decision["level"], got.decision["checked"]) == ("CAUTION", False)
    chat.later(hours=48, seconds=2)
    over = chat.end()
    assert over.decision["level"] == "SAFE"
    assert over.next_end_at is None


@pytest.mark.parametrize("why", ["time", "it is done"])
def test_an_empty_event_forgets_no_link(why):
    """Under the id of the last card it took the links of that card away, and the reason lost its link."""
    chat = Chat()
    got = chat.says("sam", "Pay the fee now: https://quickpost-fees.example/pay")
    before = {name: list(links) for name, links in chat.state.policy.card_links.items()}
    assert before[got.card["card_id"]]
    chat.later(hours=1)
    if why == "time":
        over = chat.end()
    else:
        slot = chat.state.tracker.slots[0]["slot_id"]
        over = chat.engine.already_did_it(chat._her(), slot, now=chat.at, revision=1)
    assert over.decision["card_id"] == got.card["card_id"]
    assert chat.state.policy.card_links == before


def test_time_starts_no_warning():
    chat = Chat()
    chat.says("sam", "Send me the code now")
    chat.contact = Contact("Sam", other_saved_names=("Sam",))
    chat.later(days=14, seconds=2)
    assert chat.end().decision["level"] == "SAFE"


def test_a_message_that_asks_nothing_has_no_end():
    assert Chat(FRIEND).says("sam", "good morning").next_end_at is None


def test_the_state_stays_small():
    """2,000 quiet messages gave 105 kB in the reference."""
    chat = Chat(FRIEND)
    chat.says("sam", "Please pay the fee: https://quickpost-fees.example/pay")
    sizes = []
    for n in range(2000):
        chat.later(minutes=5)
        chat.says("sam" if n % 2 else "mona", f"see https://news{n}.example/a" if n % 10 == 0 else f"message {n}")
        sizes.append(len(json.dumps(chat.state.to_json())))
    assert max(sizes) < 16_000
    policy = chat.state.policy
    # The link of the open request is older than 24 hours, and still there.
    kept = [link["registered_domain"] for links in policy.card_links.values() for link in links]
    assert "quickpost-fees.example" in kept
    assert "news0.example" not in kept
    assert len(policy.history) <= 1


def test_a_closed_request_goes_after_90_days():
    chat = Chat(FRIEND)
    chat.says("sam", "Can you send me 500 EGP on FastPay right now?")
    chat.says("mona", "Sent \u2705")
    chat.later(days=89)
    chat.says("sam", "hi")
    assert len(chat.state.tracker.slots) == 1
    chat.later(days=2)
    chat.says("sam", "hi")
    assert not chat.state.tracker.slots
    assert not chat.state.policy.slot_info


def test_a_state_of_another_version_is_refused():
    saved = PersonState().to_json()
    with pytest.raises(UnknownState):
        PersonState.from_json(saved, VERSION + 1)
    del saved["policy"]["handed"]
    with pytest.raises(UnknownState):
        PersonState.from_json(saved)


def test_the_end_is_in_utc():
    got = Chat(FRIEND).says("sam", "Can you send me 500 EGP on FastPay right now?")
    assert got.next_end_at.tzinfo is UTC
    assert isinstance(got.next_end_at, datetime)
