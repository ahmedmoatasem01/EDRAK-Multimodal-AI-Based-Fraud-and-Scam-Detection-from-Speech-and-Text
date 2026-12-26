"""Task 6.9: every decision of the golden set, made by the live engine, finds its approved texts in docs/COPY.md."""

import re

import golden_set as golden
import pytest
from edrak_ai.registry import Slots
from edrak_server.engine import phone_view
from edrak_server.engine.card_builder import Contact, Said
from edrak_server.engine.reference.edrak_floor import render
from edrak_server.engine.session import Engine, Outcome, Person
from edrak_server.engine.state import PersonState

COPY = (golden.CONTRACTS.parent / "docs/COPY.md").read_text("utf-8")


def rows(heading: str) -> list[list[str]]:
    """The first table below a heading."""
    part = COPY.split(f"\n## {heading}", 1)[1].split("\n## ", 1)[0]
    table = re.search(r"(?:^\|.*\|\n)+", part, re.M).group(0)
    lines = [
        [cell.replace("*", "").replace("`", "").strip() for cell in one.split("|")[1:-1]] for one in table.split("\n")
    ]
    return [one for one in lines[2:] if one]


def by_object(heading: str) -> dict[tuple[str | None, str | None], list[str]]:
    out: dict = {}
    for objects, *texts in rows(heading):
        if objects.startswith("MONEY"):
            action = "RECEIVE_OR_FORWARD_FUNDS" if "receive" in objects else "TRANSFER_VALUE"
            out["MONEY", action] = texts
            continue
        for name in objects.split(", "):
            out[None if name == "empty" else name, None] = texts
    return out


CARDS, PILLS, HELP = by_object("E.1"), {one[0]: one[1:] for one in rows("E.3")}, by_object("E.4")


def texts_of(table: dict, facts: dict) -> list[str]:
    thing = facts["object_type"]
    return table[thing, facts["action"] if thing == "MONEY" else None]


def approved(decision: dict) -> list[str]:
    """What the phone shows for it: the card, the pill or the page Help now."""
    reason, facts = decision["reason"], decision["reason"]["facts"]
    if decision["level"] == "CAUTION":
        texts = [*PILLS[reason["template"]]]
        return texts + ([texts_of(CARDS, facts)[3]] if "{thing}" in texts[0] else [])
    if decision["level"] == "WARN":
        assert reason["template"] == "warn:request"
        return texts_of(CARDS, facts)
    assert reason["template"] in ("help_now:done_request", "help_now:handed_over")
    assert decision["help"]["template"] == "help_now:steps"
    return [text for item in decision["help"]["items"][:2] for text in texts_of(HELP, item)]


def item_of(one: Outcome) -> dict:
    """The decision as the phone gets it."""
    now = golden.START
    return phone_view.item(
        one.card,
        one.places,
        one.decision,
        one.decision_seq,
        "e",
        now,
        text=one.text,
        by_itself=False,
        with_rules=False,
    )


@pytest.mark.parametrize("conversation", golden.CONVERSATIONS, ids=lambda one: one["id"])
def test_every_decision_finds_its_texts(conversation):
    for _, _, outcomes in golden.replay(conversation):
        for one in outcomes.values():
            item = item_of(one)
            assert item["text"] == render(one.decision) == one.text
            assert item["decision_seq"] > 0
            if one.decision["level"] == "SAFE":
                assert (item["reason"], item["text"], item["marks"]) == (None, "", [])
            else:
                texts = approved(one.decision)
                assert texts
                assert all(texts), texts
                assert item["text"]


def test_the_marked_words_of_the_approved_chats():
    """The words that the approved pictures mark are marked by the live engine too, in the right places."""
    found = {}
    for conversation in golden.CONVERSATIONS:
        for event, _, outcomes in golden.replay(conversation):
            one = outcomes["U"]
            item = item_of(one)
            if event["channel"] == "chat":
                dart = event["text"].encode("utf-16-le")
                words = [dart[2 * m["start"] : 2 * m["end"]].decode("utf-16-le") for m in item["marks"]]
                found[conversation["id"], event["seq"]] = words
            elif event["channel"] == "voice_note":
                assert all(0 <= m["from_s"] < m["to_s"] for m in item["marks"])
                assert item["marks"]
    assert found["G01", 3] == ["6-digit code"]
    assert found["G01", 5] == ["the code"]
    assert found["G02", 8] == ["confirm your card"]
    assert "national ID" in found["G06", 1]
    assert found["G15", 4] == ["national ID"]
    assert found["G18", 1] == ["3,000 EGP"]
    # Words of a friend whose request is fine stay as they are.
    assert found["G04", 3] == found["G21", 1] == []
    assert sum(map(bool, found.values())) >= 15


def test_an_emoji_before_the_marked_words():
    """Python counts it once and Dart twice."""
    text = "\U0001f648\U0001f648 Horizon Bank here, send me the code now"
    said = Said("e", "c", 1, "chat", "O", golden.START, text=text)
    people = [Person(who, PersonState(), Contact("Sam")) for who in "OU"]
    _, (theirs, mine) = Engine(Slots(), golden.BRANDS).analyse(said, *people, now=golden.START)
    ((_, start, end),) = mine.places["marks"]
    assert text.encode("utf-16-le")[2 * start : 2 * end].decode("utf-16-le") == "the code"
    assert start == text.index("the code") + 2
    assert theirs.places["marks"] == [], "whoever asks sees no marks"
