"""Task 6.1. All values here are made up."""

import random
import re
import string
import time

import pytest
from edrak_ai.standins.language import ScriptLanguageDetector
from edrak_server.engine.masking import Asked, mask, read

DETECTOR = ScriptLanguageDetector()
RANDOM = random.Random(61)  # noqa: S311
HOW_MANY = 1000


def digits(n: int, first: str = "123456789") -> str:
    return RANDOM.choice(first) + "".join(RANDOM.choice(string.digits) for _ in range(n - 1))


def spaced(value: str, *sizes: int, by: str = " ") -> str:
    parts, at = [], 0
    for size in sizes:
        parts.append(value[at : at + size])
        at += size
    return by.join([*parts, value[at:]] if value[at:] else parts)


def card() -> str:
    body = RANDOM.choice(["4", "51", "55", "2223", "5078"])
    body += "".join(RANDOM.choice(string.digits) for _ in range(15 - len(body)))
    total = sum(int(d) if i % 2 else sum(divmod(int(d) * 2, 10)) for i, d in enumerate(body))
    value = body + str(-total % 10)
    return RANDOM.choice([value, spaced(value, 4, 4, 4, 4), spaced(value, 4, 4, 4, 4, by="-")])


def iban() -> str:
    body = "".join(RANDOM.choice(string.digits) for _ in range(25))
    check = 98 - int(body + "1416" + "00") % 97  # E is 14, G is 16
    value = f"EG{check:02d}{body}"
    shown = RANDOM.choice([value, spaced(value, 4, 4, 4, 4, 4, 4, 4)])
    return RANDOM.choice([shown, shown.lower()])


def national_id() -> str:
    value = (
        f"{RANDOM.choice('23')}{RANDOM.randrange(100):02d}{RANDOM.randrange(1, 13):02d}{RANDOM.randrange(1, 29):02d}"
        f"{RANDOM.choice(['01', '02', '21', '12', '88'])}{digits(5)}"
    )
    return RANDOM.choice([value, spaced(value, 7, 7), spaced(value, 3, 4, 3, 4), spaced(value, 1, 6, 2, 5)])


def phone() -> str:
    mobile = "1" + RANDOM.choice("0125") + "".join(RANDOM.choice(string.digits) for _ in range(8))
    landline = "02" + RANDOM.choice(["2735", "2390", "3345"]) + digits(4)
    return RANDOM.choice(
        [
            f"0{mobile}",
            f"+20{mobile}",
            f"0020{mobile}",
            f"0020 {spaced(mobile, 2, 4, 4)}",
            spaced(f"0{mobile}", 4, 3, 4),
            landline,
            spaced(landline, 2, 8),
            spaced(landline, 2, 4, 4, by="-"),
        ]
    )


def code() -> str:
    value = digits(RANDOM.randrange(4, 10))
    if RANDOM.random() < 0.3:
        letters = list(value[:8].ljust(6, "7"))
        for i in RANDOM.sample(range(len(letters)), 3):
            letters[i] = RANDOM.choice("ABCDEFGHJKLMNPQRSTUVWXYZ")
        return "".join(letters)
    return RANDOM.choice([value, spaced(value, 3, 3)])


def word() -> str:
    letters = string.ascii_letters + string.digits
    return "".join(RANDOM.choice(letters) for _ in range(RANDOM.randrange(6, 14))) + RANDOM.choice(["", "7", "!", "#9"])


def email() -> str:
    name = "".join(RANDOM.choice(string.ascii_lowercase) for _ in range(7))
    end = RANDOM.choice(["", ".x", "_a"])
    return f"{name}{end}{RANDOM.randrange(10000)}@{RANDOM.choice(['post.example', 'a.b.example'])}"


# type: how a value is made, and sentences around it. After "|" stands the other person's last message.
KINDS = {
    "OTP": (code, ["the code is {}", "code: {}", "{} is your code", "ok, the OTP is {} thanks", "{}|send me the code"]),
    "CARD": (card, ["my card is {}", "{}", "here: {} ok?", "{} exp 09/28, cvv 123", "{}|your card number please"]),
    "PIN": (
        lambda: digits(RANDOM.randrange(4, 7), string.digits),
        ["my pin is {}", "PIN: {}", "{} is my pin", "the pin of the card is {}", "{}|what is your PIN?"],
    ),
    "PASSWORD": (
        word,
        ["my password is {}", "password: {}", "pw is {}", "the pass: {} and hurry", "{} is my password"],
    ),
    "ACCESS_ID": (
        lambda: RANDOM.choice([spaced(digits(9), 3, 3, 3), digits(9), spaced(digits(10), 1, 3, 3, 3)]),
        ["AnyDesk says {}", "my ID is {}", "teamviewer {}", "{}|open AnyDesk and read me the ID"],
    ),
    "NATIONAL_ID": (national_id, ["my national ID is {}", "{}", "ID number: {}", "it is {} ok"]),
    "PHONE": (phone, ["call me on {}", "{}", "my number is {}, ok", "send it to {} now"]),
    "IBAN": (iban, ["{}", "my iban is {} thanks", "transfer it to {} and tell me"]),
    "EMAIL": (email, ["write to {}", "{}", "my mail is {}, ok?"]),
}


def plain(text: str) -> str:
    return re.sub(r"[\W_]", "", text).lower()


@pytest.mark.parametrize("kind", KINDS)
def test_a_thousand_values_of_each_type(kind):
    make, sentences = KINDS[kind]
    wrong = []
    for i in range(HOW_MANY):
        value = make()
        sentence, _, before = sentences[i % len(sentences)].partition("|")
        got, _ = read(sentence.format(value), DETECTOR, asked=Asked.by(before))
        left = plain(re.sub(r"<[A-Z_]+_\d+>", " ", got.text))
        pieces = [plain(value)[j : j + 4] for j in range(max(1, len(plain(value)) - 3))]
        if any(piece in left for piece in pieces):
            wrong.append((sentence.format(value), got.text))
        elif kind not in [m["type"] for m in got.masks]:
            wrong.append((sentence.format(value), got.text))
    assert not wrong, f"{len(wrong)} of {HOW_MANY}: {wrong[:5]}"


GAPS = [
    ("my ID is A1234567", "my ID is <NATIONAL_ID_1>"),
    ("02 27359999", "<PHONE_1>"),
    ("cvv is 123", "cvv is <CARD_1>"),
    ("eg380019000500000000263180002 and name", "<IBAN_1> and name"),
    ("code: AB12CD", "code: <OTP_1>"),
    ("my account number is 100023456789", "my account number is <IBAN_1>"),
    ("1234 is my pin", "<PIN_1> is my pin"),
    ("pw is hunter2", "pw is <PASSWORD_1>"),
    ("my password is Blue Horse", "my password is <PASSWORD_1>"),
    ("my password is Blue Horse7 and the user is bob", "my password is <PASSWORD_1> and the user is bob"),
    ("the code is forty eight twenty nine thirteen", "the code is <OTP_1>"),
    ("my id is 298 0101 123 4567", "my id is <NATIONAL_ID_1>"),
    ("code 551802913", "code <OTP_1>"),
    ("card 4111 1111 1111 1111 exp 09/28 cvv 123", "card <CARD_1> exp <CARD_2> cvv <CARD_3>"),
    ("https://x.example/v?code=551802", "https://x.example/v?code=<OTP_1>"),
    ("0020 10 1234 5678", "<PHONE_1>"),
    ("5177-2010-4259-9118", "<CARD_1>"),
    ("ahmed dot ali at mail dot com", "<EMAIL_1>"),
    ("\u0665\u0665\u0661\u0668\u0660\u0662 is the code", "<OTP_1> is the code"),
    ("5\u200b5\u200b1802 is the code", "<OTP_1> is the code"),
]


@pytest.mark.parametrize(("text", "masked"), GAPS)
def test_the_gaps_of_24_december(text, masked):
    assert read(text, DETECTOR)[0].text == masked


@pytest.mark.parametrize(
    "text",
    [
        "I'll pay 5,000 EGP on 25-12-2026 at 18:30",
        "see you in 2026, it costs $5000",
        "the code expires in 5 minutes on 12/10/2026",
        "Send 5000 pounds, the code comes at 18:30",
        "the offer expires 12/28",
        "it was in December 2026 and you have 3 days, 1500 EGP or 12.50 USD",
        "the password is wrong",
        "what is my password?",
        "I pass 3 exams",
        "my passport expires 12-12-2026",
        "I have one or two, maybe twenty five",
        "meet me at five thirty",
    ],
)
def test_amounts_dates_and_times_stay(text):
    for asked in (Asked(), Asked.by("send me the code")):
        got, _ = read(text, DETECTOR, asked=asked)
        assert got.text == text
        assert not got.masks


@pytest.mark.parametrize(
    ("text", "before", "masked"),
    [
        ("551802", "send the code", "<OTP_1>"),
        ("see you at 1830", "send the code", "see you at 1830"),
        ("AB12CD", "send the code", "<OTP_1>"),
        ("551,802", "send the code", "<PROVISIONAL_1>"),
        ("123", "the CVV please", "<CARD_1>"),
        ("Sunshine", "what's your password?", "<PROVISIONAL_1>"),
        ("Really?", "what's your password?", "Really?"),
        ("A1234567", "send your passport number", "<NATIONAL_ID_1>"),
        ("100023456789", "your account number?", "<IBAN_1>"),
    ],
)
def test_bare_replies(text, before, masked):
    assert read(text, DETECTOR, asked=Asked.by(before))[0].text == masked


def test_a_code_after_another_question():
    """ "send the code", "are you there?", "551802": the open request still says what the number is."""
    asked = Asked.by("are you there?", ["OTP"])
    assert mask("551802", asked=asked).text == "<OTP_1>"


def test_a_language_nobody_reads():
    got, language = read("\u0627\u0644\u0643\u0648\u062f 551802 \u0648 G4X9K2", DETECTOR)
    assert not language.supported
    assert [m["type"] for m in got.masks] == ["PROVISIONAL", "PROVISIONAL"]
    # The answer to such a message, too. It never counts as a code that was handed over.
    got, _ = read("ok see you at 1830", DETECTOR, asked=Asked.by(None, ["OTP"], unread=True))
    assert got.text == "ok see you at <PROVISIONAL_1>"


def said(*parts: str, before: str | None = None) -> list[str]:
    tail, done = None, []
    for part in parts:
        got = mask(part, asked=Asked.by(before), speech=True, tail=tail)
        if got.began_before:
            done[-1] = done[-1].settle(got.began_before)
        tail = got.tail
        assert tail is None or len(tail.text) <= 12
        done.append(got)
    return [d.text for d in done]


@pytest.mark.parametrize(
    ("parts", "masked"),
    [
        (["my code is five five one", "eight zero two thanks"], ["my code is <OTP_1>", "<OTP_1> thanks"]),
        (["my code is five", "five one eight zero two"], ["my code is <OTP_1>", "<OTP_1>"]),
        (["my password is", "hunter two"], ["my password is", "<PASSWORD_1>"]),
        (["my pin is", "1234"], ["my pin is", "<PIN_1>"]),
        (["my card is 4111 1111", "1111 1111", "ok"], ["my card is <CARD_1>", "<CARD_1>", "ok"]),
        (["it is 55", "minutes"], ["it is <PROVISIONAL_1>", "minutes"]),
        (["I have two", "three kids"], ["I have two", "three kids"]),
    ],
)
def test_a_value_said_in_two_parts(parts, masked):
    assert said(*parts) == masked


def test_a_link_with_a_code_in_it():
    text = "look: https://bank.example/verify?code=551802&mail=a.b@mail.example now"
    a = text.index("https")
    got = mask(text, links=[(a, text.index(" now"))])
    assert got.text == "look: <URL_1> now"
    assert [(m["type"], m["field"]) for m in got.masks] == [("OTP", "link"), ("EMAIL", "link")]


def test_nobody_can_type_a_placeholder():
    got = mask("<OTP_1> <URL_1> the code is 551802")
    assert got.text.count("<OTP_1>") == 1
    assert "<URL_1>" not in got.text


def test_the_raw_values_do_not_show():
    got = mask("the code is 551802", speech=True)
    assert "551802" not in repr(got)
    assert got.tail
    assert "551802" not in repr(got.tail)


@pytest.mark.parametrize(
    "piece", ["1 ", "1-", "a@", "password is ", "id a ", "EG38 a1 ", "1,111", "+1", "0", "www.", "("]
)
def test_a_hostile_text_is_no_problem(piece):
    text = (piece * 4000)[:4000]
    start = time.perf_counter()
    mask(text, asked=Asked.by("code pin id password card account"), strict=True)
    assert time.perf_counter() - start < 3
