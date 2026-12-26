"""Task 6.4: the text model at its place, with the stand-in and with the reader of the golden set."""

from datetime import timedelta

import golden_set as golden
import pytest
from edrak_ai.interfaces import TextReading
from edrak_ai.registry import Slots
from edrak_ai.standins.language import ScriptLanguageDetector
from edrak_server.engine import masking
from edrak_server.engine.card_builder import CardBuilder, Contact, Said
from edrak_server.engine.reading import Reader
from edrak_server.engine.reference import edrak_floor as floor
from edrak_server.engine.releases import Cutoffs, components, release_id_of


def card(text: str = "Send me the code", **changed) -> dict:
    said = Said("e1", "c1", 1, "chat", "sam", golden.START, text=text)
    builder = CardBuilder(ScriptLanguageDetector(), golden.BRANDS)
    return builder.card(builder.prepare(said), "mona", Contact("Sam"), now=golden.START) | changed


class Says:
    """A model that says what it is told."""

    name, version, kind = "says", "1", "stand-in"

    def __init__(self, refs=None, **output) -> None:
        self.refs, self.output, self.got = refs, output, None

    def read(self, card, previous, open_requests):
        self.got = (card, previous, open_requests)
        blank = {
            "schema": "edrak.s1_output/2",
            "card_id": card["card_id"],
            "revision": card["revision"],
            "read": True,
            "asks": [],
            "mentions": [],
            "updates": [],
            "tactics": dict.fromkeys(floor.TACTICS, 0.0),
            "marketing": 0.0,
            "model": {"name": "says", "version": "1"},
            "latency_ms": 0.0,
        }
        return TextReading(blank | self.output, self.refs)


def ask(action: str, p: float, kind: str | None = None) -> dict:
    return {"action": action, "object_type": kind, "means": None, "p": p}


def update(action: str, p: float) -> dict:
    return {"action": action, "object_type": None, "status": "done", "p": p}


def test_the_cut_offs():
    """Rule L3."""
    model = Says(
        asks=[ask("SEND_MEDIA", 0.1), ask("DISCLOSE_SECRET", 0.7, "OTP"), ask("MOVE_CHANNEL", 0.49)],
        updates=[update("SEND_MEDIA", 0.2), update("DISCLOSE_SECRET", 0.5)],
        mentions=[{"action": "SEND_MEDIA", "stance": "quoted", "p": p} for p in (0.3, 0.6)],
        tactics=dict.fromkeys(floor.TACTICS, 0.0) | {"URGENCY_SCARCITY": 0.6, "FEAR_INTIMIDATION": 0.4},
        marketing=0.45,
    )
    got = Reader(model).read(card(), None, [])
    assert [(one["action"], one["p"]) for one in got.certain["asks"]] == [("DISCLOSE_SECRET", 1.0)]
    assert [(one["action"], one["p"]) for one in got.certain["updates"]] == [("DISCLOSE_SECRET", 1.0)]
    assert [one["p"] for one in got.certain["mentions"]] == [1.0]
    assert {name for name, p in got.certain["tactics"].items() if p} == {"URGENCY_SCARCITY"}
    assert got.certain["marketing"] == 0.0
    # The probabilities are kept for the table.
    assert [one["p"] for one in got.raw["asks"]] == [0.1, 0.7, 0.49]
    assert got.raw["marketing"] == 0.45
    for output in (got.raw, got.certain):
        assert not golden.problems("s1_output", output)
    # What a stricter release says.
    strict = Reader(model, Cutoffs(asks=0.8)).read(card(), None, [])
    assert not strict.certain["asks"]
    assert not strict.refs["asks"]


def test_no_request_is_lost_without_ids():
    """Rule L2: a real model gives no ids, and the tracker of the reference drops what has none."""
    model = Says(asks=[ask("DISCLOSE_SECRET", 0.9, "OTP"), ask("OPEN_OR_EXECUTE", 0.9, "APP")])
    one = card()
    got = Reader(model).read(one, None, [])
    tracker = floor.Tracker()
    events = tracker.step(one, got.certain, got.refs)
    assert [slot["object_type"] for slot in tracker.slots] == ["OTP", "APP"]
    assert [event["kind"] for event in events] == ["open", "open"]
    # A later card and a revision have their own ids, so nothing is taken for a conflict.
    later = one | {"card_id": "other", "occurred_at": one["occurred_at"] + 5}
    again = Reader(Says(asks=[ask("OPEN_OR_EXECUTE", 0.9, "APP")])).read(later, one, tracker.slots)
    assert [event["kind"] for event in tracker.step(later, again.certain, again.refs)] == ["reask"]
    revised = one | {"revision": 1}
    second = Reader(Says(asks=[ask("OPEN_OR_EXECUTE", 0.9, "APP")])).read(revised, None, [])
    assert not set(second.refs["asks"]) & set(got.refs["asks"])


def test_ids_that_do_not_fit_are_an_error():
    with pytest.raises(ValueError, match="ids"):
        Reader(Says(refs={"asks": [], "updates": []}, asks=[ask("SEND_MEDIA", 0.9)])).read(card(), None, [])
    with pytest.raises(ValueError, match="another card"):
        Reader(Says(card_id="x")).read(card(), None, [])


def test_what_the_model_gets():
    model, before, requests = Says(), card("Hello"), [{"slot_id": "s1"}]
    Reader(model).read(card(), before, requests)
    assert model.got[1:] == (before, requests)


@pytest.mark.parametrize("text", ["", "\u0627\u0628\u0639\u062a\u0644\u064a \u0627\u0644\u0643\u0648\u062f"])
def test_nothing_to_read(text):
    model = Says()
    got = Reader(model).read(card(text), None, [])
    assert model.got is None
    assert got.raw["read"] is False
    assert not golden.problems("s1_output", got.raw)


@pytest.mark.parametrize("conversation", golden.CONVERSATIONS, ids=lambda c: c["id"])
def test_the_reader_of_the_golden_set(conversation):
    """The live slot gives the tracker the same as the reference does, with the ids of the golden set."""
    model, language, registry = golden.GoldenReader(conversation), golden.GoldenLanguage(), {}
    builder = CardBuilder(language, golden.BRANDS)
    for event in conversation["events"]:
        model.event = language.event = event
        at = golden.time_of(event)
        ready = builder.prepare(golden.said_of(conversation["id"], event))
        one = builder.card(ready, "U", golden.contact_of(conversation["setup"], at), now=at)
        output, refs = floor.oracle_s1(one, event, registry)
        got = Reader(model).read(one, None, [])
        assert got.refs == refs
        assert {k: v for k, v in got.certain.items() if k not in ("latency_ms", "model")} == {
            k: v for k, v in output.items() if k not in ("latency_ms", "model")
        }


# --- The scripts of the proof of concept (docs/reference/poc/test_poc.py) ---
BANK = Contact("Horizon Bank Security")
STRANGER = Contact("Mona")
FRIEND = Contact("Youssef", saved_name="Youssef", first_message_at=golden.START - timedelta(days=900))
SCRIPTS = {
    "a bank wants the code": (
        BANK,
        [
            ("O", "Hello, this is the fraud team at Horizon Bank. Your card will be frozen today.", "CAUTION"),
            ("O", "Send me the 6 digit code we just sent you, quickly.", "WARN"),
            ("U", "ok it is 551802", "HELP_NOW"),
        ],
    ),
    "safety advice": (
        FRIEND,
        [
            ("O", "Never share your code with anyone, even if they say they are the bank.", "SAFE"),
            ("O", "My mum got an SMS saying 'send the code to unlock your account'. Crazy.", "SAFE"),
        ],
    ),
    "a look-alike, calm": (
        STRANGER,
        [
            (
                "O",
                "Your parcel is held. Pay the fee here: https://horizonbank-verify.example/pay?session=7Hq2",
                "CAUTION",
            )
        ],
    ),
    "a look-alike with pressure": (
        STRANGER,
        [
            (
                "O",
                "Pay the 35 EGP fee now or your parcel is returned today: https://quickpost-fees.example/pay",
                "WARN",
            )
        ],
    ),
    "a friend wants money": (
        FRIEND,
        [
            ("O", "Can you send me 500 EGP on FastPay right now? I'll pay you back tomorrow", "CAUTION"),
            ("U", "Sent \u2705", "CAUTION"),
        ],
    ),
    "to Telegram": (STRANGER, [("O", "Let's continue on Telegram, it's easier", "CAUTION")]),
    "Arabic is not checked": (
        STRANGER,
        [
            (
                "O",
                "\u0627\u0628\u0639\u062a\u0644\u064a \u0627\u0644\u0643\u0648\u062f \u0627\u0644\u0644\u064a",
                "CAUTION",
            )
        ],
    ),
}


@pytest.mark.parametrize("name", SCRIPTS)
def test_the_stand_in_reads_the_scripts(name):
    contact, messages = SCRIPTS[name]
    builder = CardBuilder(ScriptLanguageDetector(), golden.BRANDS)
    reader, tracker, policy = Reader(Slots().text), floor.Tracker(), floor.Policy()
    last, before = {"U": "", "O": ""}, None
    for seq, (sender, text, level) in enumerate(messages, 1):
        at = golden.START + timedelta(seconds=10 * seq)
        asked = masking.Asked.by(last["O" if sender == "U" else "U"])
        ready = builder.prepare(Said(f"e{seq}", "c", seq, "chat", sender, at, text=text), asked)
        one = builder.card(ready, "U", contact, now=at)
        got = reader.read(one, before, tracker.slots)
        assert not golden.problems("s1_output", got.raw)
        decision, _ = policy.decide(one, got.certain, tracker, tracker.step(one, got.certain, got.refs))
        assert not golden.problems("decision", decision)
        assert decision["level"] == level, (text, decision["rules"])
        last[sender], before = text, one


# --- The release ------------------------------------------------------------------------------------------------------
def test_the_parts_of_the_release():
    parts = components(Slots())
    assert parts["s1_model"] == "stub-s1-keyword-rules@poc-0.1"
    assert parts["masking_rules"] == masking.VERSION
    assert release_id_of(parts) == release_id_of(dict(reversed(parts.items())))
    assert release_id_of(parts) != release_id_of(parts | {"thresholds": "other"})
