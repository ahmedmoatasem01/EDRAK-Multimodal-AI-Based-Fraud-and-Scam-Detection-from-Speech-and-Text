"""The live card builder (contract `card`, I5): a message is masked once, and then each of the two people gets a card.

The two cards share their masked text (rule L1) and differ in who said it and in what that person knows of the other.
A card holds facts, never a verdict.
"""

import re
import time
import uuid
from collections.abc import Iterable, Sequence
from dataclasses import dataclass, field, replace
from datetime import datetime
from difflib import SequenceMatcher
from typing import Any, Literal

from edrak_ai.interfaces import LanguageDetector, LinkModel, Transcript, Word

from . import links, marks, masking
from .links import Brand, Link
from .reference.edrak_floor import base_name

VERSION = "cards-live@1.0"
NEW_CONTACT_DAYS = 30  # design 9.3

Channel = Literal["chat", "voice_note", "call_segment", "call_audio", "call_started", "call_ended"]
WITH_SPEECH = ("voice_note", "call_segment", "call_audio")


# --- What comes in ----------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Said:
    """One event, raw. It lives in memory only."""

    event_id: uuid.UUID | str
    conversation_id: uuid.UUID | str
    seq: int
    channel: Channel
    sender: uuid.UUID | str
    occurred_at: datetime
    text: str = field(default="", repr=False)
    transcript: Transcript | None = field(default=None, repr=False)
    # Seconds from the start of the voice note or of the call.
    segment: tuple[float, float] | None = None
    call_id: uuid.UUID | str | None = None
    note_id: uuid.UUID | str | None = None
    part: int | None = None

    @property
    def words(self) -> str:
        """What was typed or heard."""
        return " ".join(w.w for w in self.transcript.words) if self.transcript else self.text


@dataclass(frozen=True)
class Contact:
    """What one person knows of the other. The names are private and never logged."""

    display_name: str = field(repr=False)
    verified_business: bool = False
    official_domains: tuple[str, ...] = ()
    # The name under which it is saved. None: not saved.
    saved_name: str | None = field(default=None, repr=False)
    first_message_at: datetime | None = None
    # The names of everybody else that this person has saved.
    other_saved_names: tuple[str, ...] = field(default=(), repr=False)


# --- Once for both ----------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Prepared:
    """The masked event. `masked.values` and the addresses in `links` are the only raw things left."""

    said: Said
    masked: masking.Masked
    language: str
    supported: bool
    source: Literal["typed", "asr", "none"]
    links: tuple[Link, ...]
    words: tuple[Word, ...]
    brand_checks: tuple[dict[str, Any], ...]
    ms: float

    def with_links(self, later: Iterable[Link], brands: Iterable[Brand]) -> "Prepared":
        """The same event after a look at its sites (task 6.8). Its text stays as it is."""
        changed = tuple(later)
        return replace(self, links=changed, brand_checks=_brand_checks(self.masked.text, changed, brands))

    def settled(self, kind: str) -> "Prepared":
        """The same part of speech, after the next one showed what its last digits were."""
        masked = self.masked.settle(kind)
        transcript = self.said.transcript
        return replace(self, masked=masked, words=_masked_words(masked.text, transcript.words if transcript else ()))

    @property
    def places(self) -> dict[str, Any]:
        """Where the links stand in the original text. Numbers only, counted in UTF-16 units as Dart does."""
        text = self.said.text
        return {"links": [[_utf16(text, link.start), _utf16(text, link.end)] for link in self.links]}

    def place_of(self, object_type: str | None) -> tuple[float, float] | None:
        """Where the message names this thing: in the text as above, in speech from second to second."""
        said = self.said
        if said.channel in WITH_SPEECH:
            return marks.time_of(said.transcript.words if said.transcript else (), object_type)
        found = marks.place(said.text, object_type, [(link.start, link.end) for link in self.links])
        return found and (_utf16(said.text, found[0]), _utf16(said.text, found[1]))


class CardBuilder:
    def __init__(
        self,
        detector: LanguageDetector,
        brands: Sequence[Brand],
        link_model: LinkModel | None = None,
    ) -> None:
        self._detector, self._link_model = detector, link_model
        self.brands = tuple(brands)

    def prepare(
        self,
        said: Said,
        asked: masking.Asked = masking.NOTHING_ASKED,
        tail: masking.Tail | None = None,
    ) -> Prepared:
        """Masks an event in the context of its sender. `asked` is what the other person wants from the sender."""
        start = time.perf_counter()
        spoken = said.channel in WITH_SPEECH
        text = said.words
        if said.channel in ("call_started", "call_ended", "call_audio"):
            text = ""
        found = tuple(links.find(text, self.brands, self._link_model)) if text and not spoken else ()
        if text.strip():
            masked, language = masking.read(
                text,
                self._detector,
                asked=asked,
                links=[(link.start, link.end) for link in found],
                speech=spoken,
                tail=tail,
            )
            tag, supported = language.tag, language.supported
        else:
            masked, tag, supported = masking.Masked("", ()), "und", False
        source: Literal["typed", "asr", "none"] = "none" if not text.strip() else "asr" if spoken else "typed"
        return Prepared(
            said=said,
            masked=masked,
            language=tag,
            supported=supported,
            source=source,
            links=found,
            words=_masked_words(masked.text, said.transcript.words if said.transcript and text else ()),
            brand_checks=_brand_checks(masked.text, found, self.brands),
            ms=round((time.perf_counter() - start) * 1000, 3),
        )

    def card(
        self,
        event: Prepared,
        viewer: uuid.UUID | str,
        contact: Contact,
        *,
        now: datetime,
        revision: int = 0,
        card_id: str | None = None,
    ) -> dict[str, Any]:
        """The card of one of the two people. `contact` is the other one, as this person knows them."""
        said, masked = event.said, event.masked
        return {
            "schema": "edrak.card/1",
            "card_id": card_id or card_id_of(said.event_id, viewer, said.part),
            "conversation_id": str(said.conversation_id),
            "note_id": str(said.note_id) if said.note_id else None,
            "part": said.part,
            "viewer_account": str(viewer),
            "seq": said.seq,
            "revision": revision,
            "channel": said.channel,
            "sender_role": "U" if str(said.sender) == str(viewer) else "O",
            "call_id": str(said.call_id) if said.call_id else None,
            "occurred_at": said.occurred_at.timestamp(),
            "available_at": now.timestamp(),
            "text": {
                "masked": masked.text,
                "language": {"tag": event.language, "supported": event.supported},
                "source": event.source,
            },
            # The whole link is hidden as <URL_n>. A number in it that is only perhaps private says nothing more.
            "masks": [dict(m) for m in masked.masks if (m["field"], m["type"]) != ("link", "PROVISIONAL")],
            "speech": self._speech(event),
            "links": [link.on_card(n) for n, link in enumerate(event.links, 1)],
            "contact": contact_facts(contact, self.brands, said.occurred_at),
            "checks": {"brand_vs_link": [dict(check) for check in event.brand_checks]},
            "block_status": {
                "text": "present" if masked.text else "absent",
                "speech": "present" if said.channel in WITH_SPEECH else "absent",
                "links": "present" if event.links else "absent",
                "contact": "present",
            },
            "provenance": [
                {"module": "card-builder", "version": VERSION, "latency_ms": event.ms},
                {"module": "masking", "version": masking.VERSION, "latency_ms": 0.0},
                {"module": "links", "version": links.VERSION, "latency_ms": 0.0},
            ],
            "trust": "UNTRUSTED",
        }

    @staticmethod
    def _speech(event: Prepared) -> dict[str, Any] | None:
        said = event.said
        if said.channel not in WITH_SPEECH:
            return None
        heard = said.transcript
        start, end = said.segment or (0.0, 0.0)
        return {
            "segment": {"start_s": float(start), "end_s": float(end)},
            "words": [{"w": w.w, "start_s": w.start_s, "end_s": w.end_s, "conf": w.conf} for w in event.words],
            "mean_conf": heard.mean_conf if heard and event.words else None,
            "speech_ratio": heard.speech_ratio if heard else 0.0,
            "recogniser": heard.recogniser if heard else "none",
            "reviewed": False,
        }


def card_id_of(event_id: uuid.UUID | str, viewer: uuid.UUID | str, part: int | None = None) -> str:
    """Names the viewer too, so the two people of a chat never share one. Each part of a voice note has its own."""
    return f"{event_id}:{viewer}" if part is None else f"{event_id}.{part}:{viewer}"


# --- What a person knows of the other ---------------------------------------------------------------------------------
def contact_facts(contact: Contact, brands: Iterable[Brand], now: datetime) -> dict[str, Any]:
    """Design 9.3. Only the rules read this, never a model."""
    known_for = max((now - contact.first_message_at).days, 0) if contact.first_message_at else 0
    saved = contact.saved_name is not None
    new = not saved and known_for < NEW_CONTACT_DAYS
    return {
        "new_contact": new,
        "in_contacts": saved,
        "history_days": known_for,
        "verified_business": contact.verified_business,
        "official_domains": list(contact.official_domains) if contact.verified_business else [],
        "display_name_claims_brand": None if contact.verified_business else claimed_brand(contact.display_name, brands),
        "name_matches_saved_contact": _same_name(contact.display_name, contact.other_saved_names) if new else None,
    }


def claimed_brand(display_name: str, brands: Iterable[Brand]) -> str | None:
    """The protected company that a name speaks of, also as "H0rizon Bank" or with a foreign letter."""
    forms = {_spaces(display_name.lower()), _spaces(links.plain_letters(display_name))}
    forms |= {_spaces(links.look_of(display_name))}
    for brand in brands:
        for key in {brand.key, links.look_of(brand.key)}:
            # A short key such as "cib" counts as a word only, not inside "Cibele".
            rule = rf"(?<!\w){re.escape(key)}(?!\w)" if len(key) <= 4 else re.escape(key)
            if any(re.search(rule, form) for form in forms):
                return brand.name
    return None


def _spaces(text: str) -> str:
    return re.sub(r"[\s_.-]+", " ", text).strip()


def _same_name(display_name: str, saved_names: Iterable[str]) -> str | None:
    """P14: the whole name, without a note in brackets such as "(son)"."""
    mine = _plain_name(display_name)
    return next((name for name in saved_names if mine and _plain_name(name) == mine), None)


def _plain_name(name: str) -> str:
    return _spaces(links.plain_letters(base_name(name)))


def _utf16(text: str, place: int) -> int:
    """An emoji is one letter for Python and two for Dart."""
    return len(text[:place].encode("utf-16-le")) // 2


# --- Small parts ------------------------------------------------------------------------------------------------------
def _brand_checks(masked_text: str, found: Sequence[Link], brands: Iterable[Brand]) -> tuple[dict[str, Any], ...]:
    """A text that speaks of a company, next to a link that is or is not its own."""
    text = masked_text.lower()
    return tuple(
        {"brand": brand.name, "link_ref": f"URL_{n}", "consistent": link.site in brand.sites}
        for brand in brands
        if brand.key in text
        for n, link in enumerate(found, 1)
    )


def _masked_words(masked_text: str, heard: Sequence[Word]) -> tuple[Word, ...]:
    """The words of the masked text with the times of the words that were heard. Nothing raw is taken over: a hidden
    value, and a number that was said in words, gets the time of everything it replaced."""
    if not heard:
        return ()
    shown = masked_text.split()
    before = [w.w.lower() for w in heard]
    words: list[Word] = []
    matcher = SequenceMatcher(None, before, [w.lower() for w in shown], autojunk=False)
    for _, a, b, c, d in matcher.get_opcodes():
        if c == d:
            continue
        if b - a == d - c:
            words += [replace(heard[a + i], w=shown[c + i]) for i in range(d - c)]
            continue
        a, b = (max(a - 1, 0), max(a, 1)) if a == b else (a, b)
        start, end = heard[a].start_s, heard[b - 1].end_s
        step, sure = (end - start) / (d - c), min(w.conf for w in heard[a:b])
        words += [
            Word(shown[c + i], round(start + i * step, 3), round(start + (i + 1) * step, 3), sure) for i in range(d - c)
        ]
    return tuple(words)
