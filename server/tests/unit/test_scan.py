"""The scan for private values (task 8.6)."""

import base64
import json
from urllib.parse import quote

import pytest
from edrak_server.scan import by_shape, by_value, in_bytes, main, words_of


@pytest.mark.parametrize(
    ("text", "kind"),
    [
        ("card 4111 1111 1111 1111 please", "card"),
        ("4111-1111-1111-1111", "card"),
        ('{"text": "5105105105105100"}', "card"),
        ("29801011234567", "national id"),
        ("send it to EG38 0019 0005 0000 0000 2631 8000 2", "iban"),
        ("call 010 1234 5678", "phone number"),
        ("+20 1012345678", "phone number"),
        ("nour@mail.example", "email"),
        ("The code is 551802", "code or password"),
        ("PIN: 7391", "code or password"),
        ("الكود 551802", "code or password"),
    ],
)
def test_it_sees_every_kind(text, kind):
    assert by_shape(text) == {kind: 1}


@pytest.mark.parametrize(
    "text",
    [
        "My code is [OTP] and the card [CARD]",
        "Pay 5000 pounds before 2026-12-26 14:00",
        '{"at": "2026-12-26T02:51:03Z", "event": "request", "status": 404, "code": "slow_down", "ms": 1234}',
        "b21d57d7-1012-4111-8111-101234567890 r-1012345678",
        "0.4111111111111111 1798191660.25",
        "\\x4111111111111111411111111111111141111111",
        "4111 1111 1111 1112",
    ],
)
def test_it_leaves_the_rest_alone(text):
    assert not by_shape(text)


def test_chance_in_something_encrypted_is_no_email():
    assert not in_bytes(b"\x93\x01\xffa@b.cd\xfe\x00\x9c", by_shape)
    # Something that was never encrypted is still seen, and so is every value that is looked for by itself.
    assert in_bytes(b'\x00\xff{"text": "nour@mail.example"}\xfe', by_shape) == {"email": 1}
    assert in_bytes(b"\x00\xff551802\xfe", by_value(["551802"])) == {"value 1": 1}


VALUE = "Tr0ub4dor&3 أمي"


@pytest.mark.parametrize(
    "hidden",
    [
        VALUE,
        VALUE.upper(),
        json.dumps({"a": VALUE}),
        VALUE.encode().hex(),
        "\\x00ff" + VALUE.encode().hex() + "00",
        quote(VALUE),
        *(base64.b64encode(b"x" * n + VALUE.encode() + b"yz").decode() for n in range(3)),
        base64.urlsafe_b64encode(VALUE.encode()).decode(),
    ],
)
def test_a_known_value_is_found_in_every_shape(hidden):
    assert by_value(["551802", VALUE])(f"before {hidden} after") == {"value 2": 1}


def test_a_known_number_is_found_with_other_gaps():
    look = by_value(["4111 1111 1111 1111", "551802"])
    assert look("4111-11111111 1111") == {"value 1": 1}
    assert look("55 18 02") == {"value 2": 1}
    # The letters of an id are no code.
    assert not look("b21d57d7-1012-4111-8111-551802551802")


def test_the_texts_of_a_card():
    assert words_of({"a": ["b", 551802, 0.25, None, True], "c": {"d": "e"}}).split() == [
        "a",
        "b",
        "551802",
        "c",
        "d",
        "e",
    ]


def test_the_command_never_says_the_value(tmp_path, capsys):
    (tmp_path / "one.log").write_text("fine\n", "utf-8")
    assert main(["files", str(tmp_path)]) == 0
    (tmp_path / "two.log").write_text("the code is 551802\n", "utf-8")
    assert main(["files", str(tmp_path)]) == 1
    shown = capsys.readouterr().out
    assert "two.log: code or password, 1 times" in shown
    assert "551802" not in shown
