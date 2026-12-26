"""Task 9.1: one shared test for each AI slot. The stand-ins pass it, and each kind of wrong answer fails."""

import copy
import json
import socket
from dataclasses import replace
from pathlib import Path

import pytest
from edrak_ai import checks
from edrak_ai.interfaces import (
    ConfirmedPattern,
    Language,
    LiveSegment,
    ReleaseCheck,
    TextReading,
    Transcript,
    Word,
)
from edrak_ai.registry import Slots
from edrak_ai.standins.text import KeywordTextModel
from jsonschema import Draft202012Validator

CONTRACT = json.loads((Path(__file__).parents[2] / "contracts/edrak_contracts.schema.json").read_text(encoding="utf-8"))


@pytest.mark.parametrize("name", checks.SLOTS)
def test_every_stand_in_passes(name):
    assert checks.check(name, getattr(Slots(), name), CONTRACT) == []


def test_no_slot_is_forgotten():
    assert set(checks.SLOTS) == set(vars(Slots()))


@pytest.mark.parametrize(("name", "thing"), [("card", checks.card_of("hi")), ("slot", checks.OPEN_REQUEST)])
def test_what_the_check_shows_follows_the_contract(name, thing):
    rules = Draft202012Validator({"$defs": CONTRACT["$defs"], "$ref": f"#/$defs/{name}"})
    assert not [error.message for error in rules.iter_errors(thing)]


# --- Text -------------------------------------------------------------------------------------------------------------
def _with(change):
    """The stand-in, with one thing wrong."""

    class Wrong(KeywordTextModel):
        def read(self, card, previous, open_requests):
            reading = super().read(card, previous, open_requests)
            return change(copy.deepcopy(reading.output), card, previous) or reading

    return Wrong()


def _set(path, value):
    def change(out, card, previous):
        *way, last = path
        place = out
        for step in way:
            place = place[step]
        place[last] = value
        return TextReading(out)

    return change


ASK = {"action": "DISCLOSE_SECRET", "object_type": "OTP", "means": None, "p": 0.5}


def _changes_the_card(out, card, previous):
    card["text"]["masked"] = ""


class _Forgetful:
    """Mixes what it reads at the same time."""

    def __init__(self):
        self.count = 0

    def __call__(self, out, card, previous):
        self.count += 1
        out["marketing"] = 1.0 if self.count > 20 else 0.0
        return TextReading(out)


@pytest.mark.parametrize(
    ("change", "problem"),
    [
        (_set(["tactics", "URGENCY_SCARCITY"], 1.2), "breaks the rule maximum"),
        (_set(["marketing"], float("nan")), "not a number"),
        (_set(["asks"], [ASK | {"action": "BUY"}]), "breaks the rule enum"),
        (_set(["words"], "a text of a model"), "breaks the rule additionalProperties"),
        (_set(["card_id"], "another"), "another card"),
        (_set(["revision"], 7), "another card"),
        (_set(["model", "version"], "0"), "another model"),
        (_set(["read"], False), "did not read"),
        (_set(["asks"], [ASK, ASK]), "twice"),
        (_set(["asks"], [ASK | {"means": "REMOTE"}]), "`means`"),
        (_set(["asks"], [ASK | {"action": "TRANSFER_VALUE"}]), "`means`"),
        (lambda out, *_: TextReading(out, {"asks": ["x"] * 9, "updates": []}), "ids"),
        (lambda out, *_: out, "TextReading"),
        (_changes_the_card, "changes the card"),
        (_Forgetful(), "another answer"),
        (lambda *_: 1 / 0, "fails with ZeroDivisionError"),
        (lambda *_: socket.create_connection(("127.0.0.1", 9)), "asks another computer"),
    ],
)
def test_a_wrong_text_model_fails(change, problem):
    found = checks.check("text", _with(change), CONTRACT)
    assert any(problem in one for one in found), found


def test_what_was_read_is_in_no_problem():
    def tells(out, card, previous):
        out["card_id"] = 5
        out[card["text"]["masked"]] = card["text"]["masked"]
        return TextReading(out)

    found = checks.check("text", _with(tells), CONTRACT)
    assert found
    assert "code" not in " ".join(found)


# --- Speech -----------------------------------------------------------------------------------------------------------
GOOD = Transcript((Word("send", 0.0, 0.01, 0.9), Word("it", 0.01, 0.02, 0.8)), 0.85, 0.9, "ears")


class Ears:
    name, kind = "ears", "real"

    def __init__(self, **change):
        self._heard = replace(GOOD, **change)

    def recognise(self, pcm):
        return self._heard if any(pcm) else Transcript((), None, 0.0, "ears")


WRONG_WORDS = [
    ({"recogniser": "x"}, "another recogniser"),
    ({"speech_ratio": 1.5}, "share of speech"),
    ({"speech_ratio": 0.0}, "nobody spoke"),
    ({"mean_conf": None}, "`mean_conf`"),
    ({"words": ()}, "`mean_conf`"),
    ({"mean_conf": float("nan")}, "mean confidence"),
    ({"words": (Word("send it", 0.0, 0.01, 0.9),)}, "space"),
    ({"words": (Word("", 0.0, 0.01, 0.9),)}, "empty"),
    ({"words": (Word("send", 0.0, 0.01, 90),)}, "with a confidence"),
    ({"words": (Word("send", 0.02, 0.01, 0.9),)}, "ends before"),
    ({"words": (Word("send", 0.02, 0.03, 0.9), Word("it", 0.0, 0.01, 0.9))}, "order"),
    ({"words": (Word("send", 0.0, 9.0, 0.9),)}, "after the sound"),
]


def test_a_right_recogniser_passes():
    assert checks.check("speech_notes", Ears(), CONTRACT) == []


@pytest.mark.parametrize(("change", "problem"), WRONG_WORDS)
def test_a_wrong_recogniser_fails(change, problem):
    found = checks.check("speech_notes", Ears(**change), CONTRACT)
    assert any(problem in one for one in found), found


def test_words_in_silence_fail():
    class Dreams(Ears):
        def recognise(self, pcm):
            return self._heard

    assert "hears words in silence" in checks.check("speech_notes", Dreams(), CONTRACT)


class LiveEars:
    """Says two provisional results and a final one for each person who makes a sound."""

    name, kind = "ears", "real"

    def __init__(self, ids=("0", "0", "0"), finals=(False, False, True), silent=(), last=()):
        self.plan = [LiveSegment(one, final, GOOD) for one, final in zip(ids, finals, strict=True)]
        self.silent, self.last = silent, last

    def start(self, speaker):
        ears = self

        class Stream:
            def __init__(self):
                self.left = list(ears.plan)

            def feed(self, pcm):
                return [self.left.pop(0)] if any(pcm) and self.left else list(ears.silent)

            def finish(self):
                return list(ears.last)

        return Stream()


def test_a_right_live_recogniser_passes():
    assert checks.check("speech_calls", LiveEars(), CONTRACT) == []


SEGMENT = LiveSegment("9", True, GOOD)


@pytest.mark.parametrize(
    ("ears", "problem"),
    [
        (LiveEars(finals=(False, True, False)), "after its final result"),
        (LiveEars(finals=(False, False, False)), "without a final result"),
        (LiveEars(ids=("", "", "")), "with an id"),
        (LiveEars(silent=[LiveSegment("9", False, GOOD)], last=[SEGMENT]), "in silence"),
        (LiveEars(last=[SEGMENT]), "without sound"),
        (LiveEars(last=[replace(SEGMENT, transcript=replace(GOOD, words=(Word("a", 0, 99, 1),)))]), "after the sound"),
    ],
)
def test_a_wrong_live_recogniser_fails(ears, problem):
    found = checks.check("speech_calls", ears, CONTRACT)
    assert any(problem in one for one in found), found


# --- The other three --------------------------------------------------------------------------------------------------
class Risk:
    name, kind = "risk", "real"

    def __init__(self, answer):
        self.lexical_risk = answer


def _counting():
    numbers = iter(range(1000))
    return lambda address: next(numbers) / 1000


@pytest.mark.parametrize(
    ("answer", "problem"),
    [
        (lambda address: 0.3, None),
        (lambda address: 3, "between 0 and 1"),
        (lambda address: float("nan"), "between 0 and 1"),
        (lambda address: None, "gives no risk"),
        (_counting(), "another risk"),
        (lambda address: socket.getaddrinfo("example.com", 443), "asks another computer"),
    ],
)
def test_link_models(answer, problem):
    found = checks.check("links", Risk(answer), CONTRACT)
    assert not found if problem is None else any(problem in one for one in found), found


class Tongue:
    name, kind = "tongue", "real"

    def __init__(self, answer):
        self.detect = answer


@pytest.mark.parametrize(
    ("answer", "problem"),
    [
        (lambda text: Language("other" if "\u0643" in text else "en", 0.9), None),
        (lambda text: Language("fr", 0.9), "language of the contract"),
        (lambda text: Language("en", 9), "language of the contract"),
        (lambda text: Language("en", 0.9), "Arabic letters"),
        (lambda text: Language("other", 0.9), "plain English"),
    ],
)
def test_language_detectors(answer, problem):
    found = checks.check("language", Tongue(answer), CONTRACT)
    assert not found if problem is None else any(problem in one for one in found), found


class Teacher:
    name, kind = "teacher", "real"

    def __init__(self, patterns=(), verdict=("pending", ())):
        self._patterns, self._verdict = patterns, verdict

    def matches(self, action, masked_text):
        return list(self._patterns)

    def check_release(self, release):
        return ReleaseCheck(*self._verdict)


BAD_CHECK = {"name": "golden", "value": 1, "limit": 0, "pass": False}


@pytest.mark.parametrize(
    ("teacher", "problem"),
    [
        (Teacher(patterns=[ConfirmedPattern("p", "MOVE_CHANNEL", 0.9)]), "another action"),
        (Teacher(verdict=("pass", ())), "without checks"),
        (Teacher(verdict=("pass", (BAD_CHECK,))), "check that failed"),
        (Teacher(verdict=("maybe", ())), "contract release"),
    ],
)
def test_wrong_learning_fails(teacher, problem):
    found = checks.check("learning", teacher, CONTRACT)
    assert any(problem in one for one in found), found


def test_another_thing_is_refused():
    assert checks.check("text", Risk(lambda address: 0.1), CONTRACT) == ["is no TextModel"]
