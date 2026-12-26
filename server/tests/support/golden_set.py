"""The golden set for the tests of the live engine: its events, its perfect reader and its language tags.

Only for tests. The perfect reader knows the answers (`oracle_s1` of the reference), so it says nothing about a model.
"""

import json
from collections.abc import Sequence
from datetime import UTC, datetime, timedelta
from pathlib import Path

from edrak_ai.interfaces import Json, Language, TextReading, Transcript, Word
from edrak_ai.registry import Slots
from edrak_server.engine.card_builder import Contact, Said
from edrak_server.engine.links import load_brands
from edrak_server.engine.reference import edrak_floor as floor
from edrak_server.engine.releases import InUse
from edrak_server.engine.session import Engine, Person
from edrak_server.engine.state import PersonState

CONTRACTS = Path(__file__).parents[3] / "contracts"
GOLDEN = json.loads((CONTRACTS / "golden/EDRAK_golden_v0.json").read_text("utf-8"))
CONVERSATIONS = GOLDEN["conversations"]
CHECKS = floor.validators(json.loads((CONTRACTS / "edrak_contracts.schema.json").read_text("utf-8")))
BRANDS = load_brands()
START = datetime(2026, 12, 25, tzinfo=UTC)


def problems(name: str, thing: Json) -> list[str]:
    """What the contract has against it."""
    return [error.message for error in CHECKS[name].iter_errors(thing)]


class GoldenLanguage:
    """Says what the golden set says about the event in `event`."""

    name, kind = "golden", "stand-in"

    def __init__(self) -> None:
        self.event: Json = {}

    def detect(self, masked_text: str) -> Language:
        return Language(self.event.get("language", "en"), 1.0)


class GoldenReader:
    """Reads the labels of the event in `event`, and gives the ids of the golden set (rule L2)."""

    name, version, kind = "oracle-from-gold-labels", "golden-v0.4", "stand-in"

    def __init__(self, conversation: Json) -> None:
        self.event: Json = {}
        self._known = {
            one["id"]: one
            for event in conversation["events"]
            for one in event.get("labels", {}).get("requests", [])
            if "action" in one
        }

    def read(self, card: Json, previous: Json | None, open_requests: Sequence[Json]) -> TextReading:
        return TextReading(*floor.oracle_s1(card, self.event, self._known))


def contact_of(setup: Json, at: datetime) -> Contact:
    """The other person, as U knows them."""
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


def time_of(event: Json) -> datetime:
    return START + timedelta(seconds=event["t_s"])


def said_of(conversation: str, event: Json) -> Said:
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
        event_id=f"{conversation}-e{event.get('revision_of') or event['seq']}",
        conversation_id=conversation,
        seq=event["seq"],
        channel=channel,
        sender=event["from"],
        occurred_at=time_of(event),
        text=text,
        transcript=transcript,
        segment=segment,
        call_id=f"{conversation}-call" if channel.startswith("call") else None,
        note_id=f"{conversation}-n{event['seq']:02d}" if channel == "voice_note" else None,
        part=1 if channel == "voice_note" else None,
    )


def site_facts(event: Json) -> Json | None:
    """What the golden set knows about the site of the link in this event."""
    world = event.get("world")
    if not world:
        return None
    looked = world.get("lookups", {"domain_age": "done", "reputation": "done"})
    return {
        "age_days": world["domain_age_days"],
        "reputation": world["reputation"],
        "age_lookup": looked["domain_age"],
        "reputation_lookup": looked["reputation"],
    }


def replay(conversation: dict, between=lambda state: state, using: InUse | None = None):
    """Every event with the outcomes of both people. `between` gets each state before each event. `using`: a release
    reads, and not the perfect reader."""
    cid = conversation["id"]
    reader, language = GoldenReader(conversation), GoldenLanguage()
    current: dict = {}
    engine = Engine(using or Slots(text=reader, language=language), BRANDS, lambda link: site_facts(current))
    states = {"U": PersonState(), "O": PersonState()}
    revisions: dict[int, int] = {}
    for event in conversation["events"]:
        current.clear()
        current.update(event)
        reader.event = language.event = event
        seq = event.get("revision_of") or event["seq"]
        revisions[seq] = revisions.get(seq, -1) + 1
        at = time_of(event)
        states = {who: between(state) for who, state in states.items()}
        people = {
            "U": Person("U", states["U"], contact_of(conversation["setup"], at)),
            "O": Person("O", states["O"], Contact("Mona", first_message_at=at)),
        }
        sender, other = people[event["from"]], people["U" if event["from"] == "O" else "O"]
        ready, outcomes = engine.analyse(said_of(cid, event), sender, other, now=at, revision=revisions[seq])
        yield event, ready, {one.viewer: one for one in outcomes}
