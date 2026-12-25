"""Task 6.9: which words are marked. The first seven are those of the approved sample chats."""

import golden_set as golden
import pytest
from edrak_ai.interfaces import Word
from edrak_server.engine import marks

EVENTS = {(c["id"], e["seq"]): e for c in golden.CONVERSATIONS for e in c["events"]}


def marked(text: str, object_type: str | None) -> str:
    found = marks.place(text, object_type)
    return text[slice(*found)] if found else ""


@pytest.mark.parametrize(
    ("conversation", "seq", "object_type", "words"),
    [
        ("G01", 3, "OTP", "6-digit code"),
        ("G01", 5, "VERIFICATION", "the code"),
        ("G02", 8, "CARD", "confirm your card"),
        ("G06", 1, "NATIONAL_ID", "national ID"),
        ("G15", 4, "NATIONAL_ID", "national ID"),
        ("G18", 1, "MONEY", "3,000 EGP"),
        ("G06", 1, "MONEY", "35 EGP"),
        ("G09", 2, "APP", "the app 'HelpDesk Remote'"),
        ("G09", 2, "ACCESS_ID", "the 9-digit ID"),
        ("G09", 4, "SETTING", "turn off 'Confirm transfers with fingerprint'"),
        ("G11", 2, "MONEY", "4,000"),
        ("G17", 1, "OTP", "verification code"),
        ("G20", 2, "OTP", "code"),
        ("G22", 3, "CARD", "your card number"),
        ("G23", 1, "MONEY", "50 EGP"),
        ("G24", 1, "OTP", "the 6-digit code"),
        ("G27", 2, "PIN", "your card PIN"),
        ("G28", 1, "APP", "AnyDesk"),
        ("G28", 3, "ACCESS_ID", "the ID number"),
        ("G29", 1, "OTP", "the verification code"),
    ],
)
def test_the_golden_requests(conversation, seq, object_type, words):
    assert marked(EVENTS[conversation, seq]["text"], object_type) == words


@pytest.mark.parametrize(
    ("text", "object_type", "words"),
    [
        ("Never share your code with anyone. Now send me the code.", "OTP", "the code"),
        ("We never ask for your PIN.", "PIN", ""),
        ("Please help me", "MONEY", ""),
        ("Pay \u20ac200 today", "MONEY", "\u20ac200"),
        ("Send me 700 please", "MONEY", "700"),
        ("What is your IBAN?", "IBAN", "your IBAN"),
        ("Tell me your login details", "ACCOUNT_LOGIN", "your login details"),
        ("Send a photo", "PHOTOS", "photo"),
        ("Write me on WhatsApp", "CHANNEL", "WhatsApp"),
        ("Open it", "LINK", ""),
        ("Do it", None, ""),
        ("the zipcode and the encoder", "OTP", ""),
    ],
)
def test_other_words(text, object_type, words):
    assert marked(text, object_type) == words


def test_a_link_is_not_marked():
    text = "https://shop.example/your-card then your card"
    assert marks.place(text, "CARD", [(0, 30)]) == (36, 45)


def test_the_time_in_speech():
    said = "tell me the six digit code now".split()
    words = [Word(w, float(n), n + 0.8, 1.0) for n, w in enumerate(said)]
    assert marks.time_of(words, "OTP") == (2.0, 5.8)
    assert marks.time_of(words, "MONEY") is None
    assert marks.time_of([], "OTP") is None


def test_only_what_belongs_to_the_warning():
    places = {"links": [], "marks": [["s1", 5, 9], ["s2", 0, 3], ["s3", 6, 8], ["s4", 20, 22]]}
    decision = {"slots": [{"slot_id": "s1"}, {"slot_id": "s3"}, {"slot_id": "s4"}]}
    assert marks.shown(places, decision) == [(5, 9), (20, 22)]
    assert marks.shown({"links": []}, decision) == []


def test_a_long_message_takes_no_time():
    import time

    start = time.perf_counter()
    for kind in marks._RULES:
        marks.place("the your card 6-digit security code 1,1.1 never " * 85, kind)
        marks.place("never " + "the 1.1,1" * 440, kind)
    assert time.perf_counter() - start < 1
