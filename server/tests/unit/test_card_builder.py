"""Task 6.3: the live cards against those of the reference, on the whole golden set."""

import json
from datetime import timedelta

import golden_set as golden
import pytest
from edrak_ai.interfaces import Transcript, Word
from edrak_ai.standins.language import ScriptLanguageDetector
from edrak_server.engine import masking
from edrak_server.engine.card_builder import CardBuilder, Contact, Said, contact_facts
from edrak_server.engine.reference import edrak_floor as floor

REFERENCE_BRANDS = floor.parse_brands(golden.GOLDEN["conventions"])
BRANDS, START = golden.BRANDS, golden.START


def without_times(card: dict) -> dict:
    card = json.loads(json.dumps(card))
    for name in ("occurred_at", "available_at", "provenance"):
        del card[name]
    for word in (card["speech"] or {}).get("words", []):
        del word["start_s"], word["end_s"]
    return card


@pytest.mark.parametrize("conversation", golden.CONVERSATIONS, ids=lambda c: c["id"])
def test_the_same_cards_as_the_reference(conversation):
    language = golden.GoldenLanguage()
    tracker, registry, last = floor.Tracker(), {}, {"U": "", "O": ""}
    cid = conversation["id"]
    for event in conversation["events"]:
        sender, other = event["from"], "U" if event["from"] == "O" else "O"
        context = floor.cue_context(last[other], tracker, sender)
        card_id, revision = f"{cid}-{event['seq']:02d}", 1 if event.get("revision_of") else 0
        expected, _ = floor.build_card(conversation, event, REFERENCE_BRANDS, context, card_id, revision)

        language.event, at = event, golden.time_of(event)
        builder = CardBuilder(language, BRANDS)
        ready = builder.prepare(golden.said_of(cid, event), masking.Asked.by(context))
        if facts_of_site := golden.site_facts(event):
            ready = ready.with_links([link.later(**facts_of_site) for link in ready.links], BRANDS)
        contact = golden.contact_of(conversation["setup"], at)
        card = builder.card(ready, "U", contact, now=at, revision=revision, card_id=card_id)
        assert not golden.problems("card", card)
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
def _as_dart(text: str, start: int, end: int) -> str:
    """Dart counts an emoji as two."""
    return text.encode("utf-16-le")[start * 2 : end * 2].decode("utf-16-le")


def test_one_message_two_cards():
    builder = CardBuilder(ScriptLanguageDetector(), BRANDS)
    text = "it is 551802 \U0001f600, see https://horizonbank.shop/x?code=9 and a.com"
    said = Said("e", "c", 7, "chat", "sam", START, text=text)
    ready = builder.prepare(said, masking.Asked.by("send the code"))
    mine = builder.card(ready, "sam", Contact("Mona", saved_name="Mona"), now=START)
    hers = builder.card(ready, "mona", Contact("Sam"), now=START)
    for card in (mine, hers):
        assert not golden.problems("card", card)
        assert card["text"]["masked"] == "it is <OTP_1> \U0001f600, see <URL_1> and <URL_2>"
        assert "551802" not in json.dumps(card)
        assert "/x?" not in json.dumps(card)
    assert (mine["sender_role"], hers["sender_role"]) == ("U", "O")
    assert mine["card_id"] != hers["card_id"]
    assert mine["contact"] != hers["contact"]
    assert [link["registered_domain"] for link in hers["links"]] == ["horizonbank.shop", "a.com"]
    shown = [_as_dart(text, a, b) for a, b in ready.places["links"]]
    assert shown == ["https://horizonbank.shop/x?code=9", "a.com"]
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
    assert not golden.problems("card", card)
