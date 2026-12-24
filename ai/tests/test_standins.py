import json
from pathlib import Path

import pytest
from edrak_ai import interfaces
from edrak_ai.registry import Slots
from edrak_ai.standins.language import ScriptLanguageDetector
from jsonschema import Draft202012Validator

CONTRACTS = Path(__file__).parents[2] / "contracts"


def test_every_slot_has_a_stand_in_with_its_interface():
    slots = Slots()
    expected = {
        "text": interfaces.TextModel,
        "speech_notes": interfaces.NoteRecogniser,
        "speech_calls": interfaces.LiveRecogniser,
        "links": interfaces.LinkModel,
        "language": interfaces.LanguageDetector,
        "learning": interfaces.Learning,
    }
    assert slots.kinds() == dict.fromkeys(expected, "stand-in")
    for name, interface in expected.items():
        assert isinstance(getattr(slots, name), interface), name


def test_text_stand_in_follows_the_contract():
    schema = json.loads((CONTRACTS / "edrak_contracts.schema.json").read_text(encoding="utf-8"))
    contract = Draft202012Validator(
        {"$schema": schema["$schema"], "$defs": schema["$defs"], "$ref": "#/$defs/s1_output"}
    )
    card = {
        "card_id": "c1",
        "revision": 0,
        "sender_role": "O",
        "text": {
            "masked": "This is the bank. Send me the code now.",
            "language": {"tag": "en", "supported": True},
            "source": "typed",
        },
    }
    reading = Slots().text.read(card, None, [])
    assert not list(contract.iter_errors(reading.output))
    assert [(a["action"], a["object_type"]) for a in reading.output["asks"]] == [("DISCLOSE_SECRET", "OTP")]


def test_speech_stand_ins_give_typed_words_once():
    slots = Slots()
    assert slots.speech_notes.recognise(b"").words == ()
    slots.speech_notes.say("send the code")
    heard = slots.speech_notes.recognise(b"")
    assert [w.w for w in heard.words] == ["send", "the", "code"]
    assert slots.speech_notes.recognise(b"").mean_conf is None

    slots.speech_calls.say("caller", "send the coat", final=False)
    slots.speech_calls.say("caller", "send the code")
    slots.speech_calls.say("caller", "now")
    segments = slots.speech_calls.start("caller").finish()
    assert [(s.segment_id, s.final) for s in segments] == [("caller-0", False), ("caller-0", True), ("caller-1", True)]


def test_link_and_learning_stand_ins_claim_nothing():
    slots = Slots()
    assert slots.links.lexical_risk("https://example.com") is None
    assert slots.learning.matches("DISCLOSE_SECRET", "send the code") == []
    assert slots.learning.check_release({}).verdict == "pending"


@pytest.mark.parametrize(
    ("text", "tag"),
    [
        ("Hi, are you coming to the office today?", "en"),
        ("ok", "en"),
        ("<OTP_1>", "en"),
        ("See you at 3pm on the 2nd floor", "en"),
        ("السلام عليكم، معاك خدمة عملاء البنك", "arz-Arab"),
        ("ابعت الكود", "arz-Arab"),
        ("send الكود please now", "mixed"),
        ("meen m3aya? ana ma3amaltesh ay 3amaleya", "arz-Latn"),
        ("Please send el code now ya fandem, w matkalemsh el bank 3ashan el reversal matet2akharsh", "mixed"),
        ("ana gay delwaty", "other"),
    ],
)
def test_language_stand_in(text, tag):
    assert ScriptLanguageDetector().detect(text).tag == tag


def test_language_stand_in_agrees_with_the_golden_set():
    golden = json.loads((CONTRACTS / "golden/EDRAK_golden_v0.json").read_text(encoding="utf-8"))
    detector, wrong = ScriptLanguageDetector(), []
    for conversation in golden["conversations"]:
        for event in conversation["events"]:
            if event.get("text"):
                found = detector.detect(event["text"])
                if found.supported != (event.get("language", "en") in ("en", "mixed")):
                    wrong.append((conversation["id"], event["seq"], found.tag))
    assert not wrong
