"""The example messages fit the phone and listener protocols, and wrong messages do not."""

import json
import subprocess
import sys
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator
from referencing import Registry, Resource

ROOT = Path(__file__).parents[3]
CONTRACTS = ROOT / "contracts"


def load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


CONTRACT = load(CONTRACTS / "edrak_contracts.schema.json")
PHONE = load(CONTRACTS / "phone_protocol.schema.json")
LISTENER = load(CONTRACTS / "listener_protocol.schema.json")
REGISTRY = Registry().with_resources((s["$id"], Resource.from_contents(s)) for s in (CONTRACT, PHONE, LISTENER))
EXAMPLES = {
    f"{folder}/{path.stem}": load(path)
    for folder in ("phone", "rest", "listener")
    for path in sorted((CONTRACTS / "fixtures" / folder).glob("*.json"))
}


def fits(schema: dict, name: str, value: object) -> bool:
    return Draft202012Validator({"$ref": f"{schema['$id']}#/$defs/{name}"}, registry=REGISTRY).is_valid(value)


def fitting(schema: dict, union: str, value: object) -> list[str]:
    """The names of the messages in a union that the value fits."""
    names = [entry["$ref"].rsplit("/", 1)[1] for entry in schema["$defs"][union]["oneOf"]]
    return [name for name in names if fits(schema, name, value)]


def unions(folder: str) -> list[tuple[dict, str]]:
    if folder == "phone":
        return [(PHONE, "phone_message"), (PHONE, "server_message")]
    return [(LISTENER, "listener_message"), (LISTENER, "server_message")]


def changed(name: str, **fields: object) -> dict:
    """An example with some fields replaced; None removes one."""
    merged = {**EXAMPLES[name], **fields}
    return {key: value for key, value in merged.items() if key not in fields or value is not None}


@pytest.mark.parametrize("schema", [PHONE, LISTENER], ids=["phone", "listener"])
def test_the_schema_is_a_valid_schema(schema):
    Draft202012Validator.check_schema(schema)


@pytest.mark.parametrize("name", EXAMPLES)
def test_every_example_is_accepted(name):
    folder, stem = name.split("/")
    if folder == "rest":
        assert fits(PHONE, "error" if stem.startswith("error.") else "rest_exchange", EXAMPLES[name])
        return
    found = {message for schema, union in unions(folder) for message in fitting(schema, union, EXAMPLES[name])}
    # `typing` is the same message in both directions.
    assert len(found) == 1, found


def test_every_message_has_an_example():
    for folder in ("phone", "listener"):
        examples = [value for name, value in EXAMPLES.items() if name.startswith(f"{folder}/")]
        for schema, union in unions(folder):
            for entry in schema["$defs"][union]["oneOf"]:
                name = entry["$ref"].rsplit("/", 1)[1]
                assert any(fits(schema, name, value) for value in examples), f"{folder}: {name}"


def test_every_request_has_an_example():
    def key(properties: dict) -> tuple[str, str]:
        return properties["method"]["const"], properties["path"]["const"]

    wanted = {key(entry["properties"]) for entry in PHONE["$defs"]["rest_exchange"]["oneOf"]}
    found = {(v["method"], v["path"]) for n, v in EXAMPLES.items() if n.startswith("rest/") and "method" in v}
    assert found == wanted


def test_the_examples_come_from_the_golden_set():
    """Nobody edited them by hand, and the rules still decide the same."""
    result = subprocess.run(  # noqa: S603 - fixed arguments
        [sys.executable, str(ROOT / "tools/make_fixtures.py"), "--check"], capture_output=True, text=True
    )
    assert result.returncode == 0, result.stdout + result.stderr


def test_places_count_utf16_units():
    conversations = load(CONTRACTS / "golden/EDRAK_golden_v0.json")["conversations"]
    first = {conversation["id"]: conversation["events"][0]["text"] for conversation in conversations}

    def cut(conversation: str, place: dict) -> str:
        units = first[conversation].encode("utf-16-le")
        return units[place["start"] * 2 : place["end"] * 2].decode("utf-16-le")

    link = EXAMPLES["phone/item.decision.warn_link"]
    assert cut("G06", link["links"][0]) == "https://quickpost-release.example/pay?ref=QP88213"
    assert cut("G06", link["marks"][0]) == "national ID"
    after_emoji = EXAMPLES["phone/item.decision.caution_emoji"]["marks"][0]
    assert cut("G18", after_emoji) == "3,000 EGP"
    assert first["G18"][after_emoji["start"] : after_emoji["end"]] != "3,000 EGP"  # counted as Python counts


WRONG = {
    "text over 4000 letters": ("phone_message", changed("phone/message.send", text="a" * 4001)),
    "empty text": ("phone_message", changed("phone/message.send", text="")),
    "no client_id": ("phone_message", changed("phone/message.send", client_id=None)),
    "an id that is no UUID": ("phone_message", changed("phone/message.send", client_id="7")),
    "an unknown feedback kind": ("phone_message", changed("phone/feedback", kind="like")),
    "an unknown type": ("server_message", {"type": "surprise"}),
    "an unknown level": ("server_message", changed("phone/item.decision.warn", level="DANGER")),
    "checked without its places": ("server_message", changed("phone/item.decision.warn", links=None, marks=None)),
    "places without checked": ("server_message", changed("phone/item.decision.warn", checked=None)),
    "a decision that shows itself to the other person": (
        "server_message",
        changed(
            "phone/item.decision.warn",
            ui={**EXAMPLES["phone/item.decision.warn"]["ui"], "show_to_other_party": True},
        ),
    ),
    "an ended call without a reason": ("server_message", changed("phone/call.ended", end_reason=None)),
    "a running call with an end reason": ("server_message", changed("phone/call", end_reason="failed")),
    "a chat message without text": ("server_message", changed("phone/item.message", text=None)),
    "a voice note with text": ("server_message", changed("phone/item.message.voice_note", text="Hello")),
    "an email in a contact.gone": ("server_message", changed("phone/item.contact.gone", email="a@mail.example")),
}


@pytest.mark.parametrize("case", WRONG)
def test_a_wrong_phone_message_is_refused(case):
    union, value = WRONG[case]
    assert not fits(PHONE, union, value)


WRONG_LISTENER = {
    "a segment of a call and of a note": changed("listener/segment.call", note_id="x", part=1),
    "a segment of nothing": changed("listener/segment.call", call_id=None),
    "a segment of a note without its part": changed("listener/segment.note", part=None),
    "a note that is done and failed": changed("listener/note.done", failed=True),
    "a note that is neither": changed("listener/note.done", parts=None),
}


@pytest.mark.parametrize("case", WRONG_LISTENER)
def test_a_wrong_listener_message_is_refused(case):
    assert not fits(LISTENER, "listener_message", WRONG_LISTENER[case])
