"""Task 6.3: the live cards against those of the reference, on the whole golden set."""

import json
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest
from edrak_ai.interfaces import Language, Transcript, Word
from edrak_ai.standins.language import ScriptLanguageDetector
from edrak_server.engine import masking
from edrak_server.engine.card_builder import CardBuilder, Contact, Said, contact_facts
from edrak_server.engine.links import load_brands
from edrak_server.engine.reference import edrak_floor as floor

CONTRACTS = Path(__file__).parents[3] / "contracts"
GOLDEN = json.loads((CONTRACTS / "golden/EDRAK_golden_v0.json").read_text("utf-8"))
SCHEMA = json.loads((CONTRACTS / "edrak_contracts.schema.json").read_text("utf-8"))
CARD = floor.validators(SCHEMA)["card"]
REFERENCE_BRANDS = floor.parse_brands(GOLDEN["conventions"])
BRANDS = load_brands()
START = datetime(2026, 12, 25, tzinfo=UTC)


class Told:
    """The language that the golden set gives."""

    name, kind = "golden", "stand-in"

    def __init__(self, tag: str) -> None:
        self.tag = tag

    def detect(self, masked_text: str) -> Language:
        return Language(self.tag, 1.0)


def contact_of(setup: dict, at: datetime) -> Contact:
    other, known = setup["O"], setup.get("known_person")
    keys = [b for b in BRANDS if b.key in other["display_name"].lower()]
    return Contact(
        display_name=other["display_name"],
        verified_business=other["verified_business"],
        official_domains=tuple(site for b in keys for site in b.sites) if other["verified_business"] else (),
        saved_name=other["display_name"] if other["in_contacts"] else None,
        first_message_at=at - timedelta(days=other["history_days"]),
        other_saved_names=(known["display_name"],) if known else (),
    )


def said_of(conversation: str, event: dict, at: datetime) -> Said:
    channel, text = event["channel"], event.get("text", "") or ""
    transcript = segment = None
    if channel in ("call_segment", "voice_note", "call_audio"):
        segment = (0.0, float(event.get("duration_s", 10)))
        if channel != "voice_note":
            segment = (float(event["start_s"]), float(event["end_s"]))
        sure = float(event.get("asr_conf", 0.92))
        words = text.split() if channel != "call_audio" else []
        transcript = Transcript(
            tuple(Word(w, float(i), float(i + 1), sure) for i, w in enumerate(words)),
            sure if words else None,
            0.9 if words else 0.0,
            "mock-asr (floor test)",
        )
    return Said(
        event_id=f"{conversation}-e{event['seq']}",
        conversation_id=conversation,
        seq=event["seq"],
        channel=channel,
        sender=event["from"],
        occurred_at=at,
        text=text,
        transcript=transcript,
        segment=segment,
        call_id=f"{conversation}-call" if channel.startswith("call") else None,
        note_id=f"{conversation}-n{event['seq']:02d}" if channel == "voice_note" else None,
        part=1 if channel == "voice_note" else None,
    )


def without_times(card: dict) -> dict:
    card = json.loads(json.dumps(card))
    for name in ("occurred_at", "available_at", "provenance"):
        del card[name]
    for word in (card["speech"] or {}).get("words", []):
        del word["start_s"], word["end_s"]
    return card


@pytest.mark.parametrize("conversation", GOLDEN["conversations"], ids=lambda c: c["id"])
def test_the_same_cards_as_the_reference(conversation):
    tracker, registry, last = floor.Tracker(), {}, {"U": "", "O": ""}
    cid = conversation["id"]
    for event in conversation["events"]:
        sender, other = event["from"], "U" if event["from"] == "O" else "O"
        context = floor.cue_context(last[other], tracker, sender)
        card_id, revision = f"{cid}-{event['seq']:02d}", 1 if event.get("revision_of") else 0
        expected, _ = floor.build_card(conversation, event, REFERENCE_BRANDS, context, card_id, revision)

        at = START + timedelta(seconds=event["t_s"])
        builder = CardBuilder(Told(event.get("language", "en")), BRANDS)
        ready = builder.prepare(said_of(cid, event, at), masking.Asked.by(context))
        if world := event.get("world"):
            looked = world.get("lookups", {"domain_age": "done", "reputation": "done"})
            facts = {
                "age_days": world["domain_age_days"],
                "reputation": world["reputation"],
                "age_lookup": looked["domain_age"],
                "reputation_lookup": looked["reputation"],
            }
            ready = ready.with_links([link.later(**facts) for link in ready.links], BRANDS)
        contact = contact_of(conversation["setup"], at)
        card = builder.card(ready, "U", contact, now=at, revision=revision, card_id=card_id)
        assert not [e.message for e in CARD.iter_errors(card)]
        got, wanted = without_times(card), without_times(expected)
        if card_id == "G22-04":  # the plan asks for one mask more: the expiry date (task 6.1)
            assert got.pop("text")["masked"] == "<CARD_1>, <CARD_2>"
            assert len(got.pop("masks")) == 2
            del wanted["text"], wanted["masks"]
        assert got == wanted

        if event.get("text") and not event.get("revision_of"):
            last[sender] = event["text"]
        output, refs = floor.oracle_s1(expected, event, registry)
        tracker.step(expected, output, refs)


# --- What the golden set gives ready-made -----------------------------------------------------------------------------
def facts(**known) -> dict:
    return contact_facts(Contact(**{"display_name": "Sam", **known}), BRANDS, START)


@pytest.mark.parametrize(
    ("days", "saved", "new"),
    [(None, None, True), (0, None, True), (29, None, True), (30, None, False), (365, None, False), (0, "Sam", False)],
)
def test_a_new_contact(days, saved, new):
    first = None if days is None else START - timedelta(days=days)
    got = facts(saved_name=saved, first_message_at=first)
    assert (got["new_contact"], got["in_contacts"], got["history_days"]) == (new, saved is not None, days or 0)


def test_a_known_contact():
    """365 days: the rule pack reads it from `history_days`."""
    last_day = facts(first_message_at=START - timedelta(days=365, seconds=-1))
    known = facts(first_message_at=START - timedelta(days=365))
    assert last_day["history_days"] < floor.KNOWN_CONTACT_DAYS <= known["history_days"]


def test_a_name_like_a_saved_contact():
    names = ("Mona", "Karim (son)")
    assert facts(display_name="Karim", other_saved_names=names)["name_matches_saved_contact"] == "Karim (son)"
    assert facts(display_name="\u041aarim ", other_saved_names=names)["name_matches_saved_contact"] == "Karim (son)"
    assert facts(display_name="Karima", other_saved_names=names)["name_matches_saved_contact"] is None
    # Whoever is saved, or has written for long, is no stranger with a known name.
    assert facts(display_name="Karim", saved_name="K", other_saved_names=names)["name_matches_saved_contact"] is None


@pytest.mark.parametrize(
    ("name", "brand"),
    [
        ("Horizon Bank Security", "Horizon Bank"),
        ("H0rizon Bank", "Horizon Bank"),
        ("Horiz\u043en Bank", "Horizon Bank"),
        ("Digital-Services", "National Digital Services"),
        ("Mona", None),
    ],
)
def test_a_name_that_claims_a_company(name, brand):
    assert facts(display_name=name)["display_name_claims_brand"] == brand
    assert facts(display_name=name, verified_business=True)["display_name_claims_brand"] is None


# --- One message, two cards -------------------------------------------------------------------------------------------
def test_one_message_two_cards():
    builder = CardBuilder(ScriptLanguageDetector(), BRANDS)
    said = Said("e", "c", 7, "chat", "sam", START, text="it is 551802, see https://horizonbank.shop/x?code=9 and a.com")
    ready = builder.prepare(said, masking.Asked.by("send the code"))
    mine = builder.card(ready, "sam", Contact("Mona", saved_name="Mona"), now=START)
    hers = builder.card(ready, "mona", Contact("Sam"), now=START)
    for card in (mine, hers):
        assert not [e.message for e in CARD.iter_errors(card)]
        assert card["text"]["masked"] == "it is <OTP_1>, see <URL_1> and <URL_2>"
        assert "551802" not in json.dumps(card)
        assert "/x?" not in json.dumps(card)
    assert (mine["sender_role"], hers["sender_role"]) == ("U", "O")
    assert mine["card_id"] != hers["card_id"]
    assert mine["contact"] != hers["contact"]
    assert [link["registered_domain"] for link in hers["links"]] == ["horizonbank.shop", "a.com"]
    assert [said.text[a:b] for a, b in ready.places["links"]] == ["https://horizonbank.shop/x?code=9", "a.com"]
    assert "551802" not in repr(ready)


def test_the_words_of_speech_are_masked_and_keep_their_times():
    builder = CardBuilder(ScriptLanguageDetector(), BRANDS)
    heard = "the code is five five one eight zero two thank you".split()
    words = tuple(Word(w, float(i), i + 0.8, 0.9 if i != 5 else 0.4) for i, w in enumerate(heard))
    said = Said("e", "c", 1, "voice_note", "sam", START, transcript=Transcript(words, 0.8, 0.9, "x"), segment=(0, 11))
    card = builder.card(builder.prepare(said), "mona", Contact("Sam"), now=START)
    shown = card["speech"]["words"]
    assert [w["w"] for w in shown] == ["the", "code", "is", "<OTP_1>", "thank", "you"]
    assert (shown[3]["start_s"], shown[3]["end_s"], shown[3]["conf"]) == (3.0, 8.8, 0.4)
    assert (shown[4]["start_s"], shown[5]["end_s"]) == (9.0, 10.8)
    assert not [e.message for e in CARD.iter_errors(card)]
