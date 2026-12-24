"""The copied examples fit the copied contract."""

import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator

CONTRACTS = Path(__file__).parents[3] / "contracts"
SCHEMA = json.loads((CONTRACTS / "edrak_contracts.schema.json").read_text(encoding="utf-8"))
EXAMPLES = sorted((CONTRACTS / "fixtures/poc").glob("*.json"))


def errors(name: str, value: object) -> list[str]:
    contract = {"$schema": SCHEMA["$schema"], "$defs": SCHEMA["$defs"], "$ref": f"#/$defs/{name}"}
    return [e.message for e in Draft202012Validator(contract).iter_errors(value)]


def test_the_schema_is_a_valid_schema():
    Draft202012Validator.check_schema(SCHEMA)


def test_there_are_four_examples():
    assert len(EXAMPLES) == 4


@pytest.mark.parametrize("path", EXAMPLES, ids=lambda p: p.stem)
def test_every_part_of_an_example_is_valid(path):
    example = json.loads(path.read_text(encoding="utf-8"))
    for part in ("decision", "card", "s1_output"):
        assert not errors(part, example[part]), part
    for slot in example["slots"]:  # empty in decision_caution: an early tip, before any request
        assert not errors("slot", slot)


def test_golden_conversations_are_valid():
    golden = json.loads((CONTRACTS / "golden/EDRAK_golden_v0.json").read_text(encoding="utf-8"))
    assert golden["conversations"]
    for conversation in golden["conversations"]:
        assert not errors("labelled_conversation", conversation), conversation["id"]
