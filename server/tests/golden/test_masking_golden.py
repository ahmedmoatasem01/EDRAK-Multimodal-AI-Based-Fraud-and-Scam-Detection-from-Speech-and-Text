"""The golden set again, with the live masking in the place of the reference masking."""

import sys
from pathlib import Path

import pytest
from edrak_ai.standins import stub_s1
from edrak_ai.standins.language import ScriptLanguageDetector
from edrak_server.engine import masking
from edrak_server.engine.reference import edrak_floor, floor_mutations

CONTRACTS = Path(__file__).parents[3] / "contracts"
SOURCE = Path(floor_mutations.__file__).with_name("edrak_floor.py").read_text(encoding="utf-8")
ARGV = [
    "edrak_floor.py",
    str(CONTRACTS / "golden/EDRAK_golden_v0.json"),
    "--schema",
    str(CONTRACTS / "edrak_contracts.schema.json"),
]
LIVE = """
import re as _re
from edrak_server.engine import masking as _live

normalise = _live.normalise


def mask_text(text, prev_other, speech):
    links = [m.span() for m in _re.finditer(r"<URL_\\d+>", text)]
    got = _live.mask(text, asked=_live.Asked.by(prev_other), links=links, speech=speech)
    return got.text, list(got.masks), list(got.values)


def main():
"""


@pytest.fixture(autouse=True)
def _keep_argv(monkeypatch):
    monkeypatch.setattr(sys, "argv", sys.argv)  # `run` replaces it


def test_the_golden_set_with_live_masking(tmp_path):
    source = SOURCE.replace("\ndef main():\n", LIVE)
    assert source != SOURCE
    trace = tmp_path / "report.md"
    code, summary, first_error = floor_mutations.run(source, [*ARGV, "--report", str(trace)])
    assert code == 0, first_error
    assert "expectations met 113/113" in summary
    # The one thing it hides more than the reference: the expiry date of the card in G22.
    assert "over-masking notes: 1." in trace.read_text("utf-8")


def test_it_has_a_version():
    assert masking.VERSION


def levels(*messages: tuple[str, str]) -> list[str]:
    """The levels of the reference rules for a short chat, with the keyword reader and the live masking."""
    conv = {
        "id": "T01",
        "setup": {
            "O": {
                "display_name": "Sam",
                "new_contact": True,
                "in_contacts": False,
                "history_days": 0,
                "verified_business": False,
            }
        },
    }
    tracker, policy = edrak_floor.Tracker(), edrak_floor.Policy()
    last: dict[str, tuple[str, bool]] = {"U": ("", False), "O": ("", False)}
    found = []
    for seq, (sender, text) in enumerate(messages, 1):
        before, unread = last["O" if sender == "U" else "U"]
        still = [s["object_type"] for s in tracker.slots if s["status"] == "pending" and sender == "U"]
        got, language = masking.read(
            text, ScriptLanguageDetector(), asked=masking.Asked.by(before, still, unread=unread)
        )
        last[sender] = (got.text, not language.supported)
        event = {"seq": seq, "from": sender, "channel": "chat", "t_s": seq * 10, "language": language.tag}
        card, _ = edrak_floor.build_card(conv, event, {}, "", f"T01-{seq}", 0)
        card["text"]["masked"], card["masks"] = got.text, list(got.masks)
        output, refs = stub_s1.read_card(card, sender)
        decision, _ = policy.decide(card, output, tracker, tracker.step(card, output, refs))
        found.append(decision["level"])
    return found


def test_a_time_after_an_arabic_message_is_no_handed_over_code():
    arabic = "\u0627\u0628\u0639\u062a\u0644\u064a \u0627\u0644\u0643\u0648\u062f \u0628\u0633\u0631\u0639\u0629"
    asked = ("O", "Please send me the code")
    assert levels(asked, ("O", arabic), ("U", "ok see you at 1830")) == ["WARN", "WARN", "WARN"]
    assert levels(asked, ("O", arabic), ("U", "ok 551802"))[-1] == "HELP_NOW"
    assert levels(asked, ("U", "see you at 1830"))[-1] == "WARN"
    # Without any warning before it, and hidden all the same.
    assert "HELP_NOW" not in levels(("O", arabic), ("U", "ok 551802"))
