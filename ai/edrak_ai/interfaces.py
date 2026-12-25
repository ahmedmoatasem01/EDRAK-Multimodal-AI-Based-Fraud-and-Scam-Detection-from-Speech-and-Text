"""The AI slots of EDRAK (docs/PLAN.md, phase 9).

An AI model enters EDRAK only through one of these interfaces. Each slot has a stand-in today; a real model replaces it
later without any change in the server, the listener or the app.

Data that crosses to the rules has the shape of contracts/edrak_contracts.schema.json. Text that reaches a slot is
already masked, except audio and the address of a link, which stay in memory only.
"""

from __future__ import annotations

from collections.abc import Sequence
from dataclasses import dataclass, field
from typing import Any, Literal, Protocol, runtime_checkable

Json = dict[str, Any]
SlotKind = Literal["real", "stand-in"]


# --- 1. Text model (EDRAK-S1) -----------------------------------------------------------------------------------------
@dataclass(frozen=True)
class TextReading:
    """`output` follows the contract `s1_output`, with raw probabilities: the cut-offs are applied later (rule L3).

    `refs` holds ids for the requests and updates, in the same order, when the reader knows them. A real model gives
    none, and the engine then makes them (rule L2).
    """

    output: Json
    refs: Json | None = None


@runtime_checkable
class TextModel(Protocol):
    name: str
    # Another version is another release: the engine names both in every release.
    version: str
    kind: SlotKind

    def read(self, card: Json, previous: Json | None, open_requests: Sequence[Json]) -> TextReading:
        """Reads one card. `previous` is the card before it, `open_requests` are contract `slot` objects."""
        ...


# --- 2 and 3. Speech --------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Word:
    w: str
    start_s: float
    end_s: float
    conf: float


@dataclass(frozen=True)
class Transcript:
    """`mean_conf` is None when no word was recognised. `recogniser` names the model that heard it."""

    words: tuple[Word, ...]
    mean_conf: float | None
    speech_ratio: float
    recogniser: str


@dataclass(frozen=True)
class LiveSegment:
    """One stretch of speech. Provisional and final results of the same stretch share `segment_id` (rule L9)."""

    segment_id: str
    final: bool
    transcript: Transcript


@runtime_checkable
class NoteRecogniser(Protocol):
    """Speech, voice notes. Audio is 16 kHz, one channel, 16-bit PCM, in memory only."""

    name: str
    kind: SlotKind

    def recognise(self, pcm: bytes) -> Transcript: ...


class LiveStream(Protocol):
    """One speaker of one call. The times of the words count from the first sound of this stream."""

    def feed(self, pcm: bytes) -> list[LiveSegment]: ...

    def finish(self) -> list[LiveSegment]: ...


@runtime_checkable
class LiveRecogniser(Protocol):
    """Speech, live calls: first provisional and then final segments (D-095)."""

    name: str
    kind: SlotKind

    def start(self, speaker: str) -> LiveStream: ...


# --- 4. Link model ----------------------------------------------------------------------------------------------------
@runtime_checkable
class LinkModel(Protocol):
    name: str
    kind: SlotKind

    def lexical_risk(self, address: str) -> float | None:
        """Risk of the address text, 0 to 1, or None when there is no model. It never opens the address (P17)."""
        ...


# --- 5. Language detection --------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Language:
    """`tag` as in the contract: en, mixed, arz-Arab, arz-Latn or other. Only en and mixed are read (P15)."""

    tag: str
    confidence: float

    @property
    def supported(self) -> bool:
        return self.tag in ("en", "mixed")


@runtime_checkable
class LanguageDetector(Protocol):
    name: str
    kind: SlotKind

    def detect(self, masked_text: str) -> Language: ...


# --- 6. Pattern memory (P22), learning loop, Guardian -----------------------------------------------------------------
@dataclass(frozen=True)
class ConfirmedPattern:
    pattern_id: str
    action: str
    similarity: float


@dataclass(frozen=True)
class ReleaseCheck:
    """The `guardian` part of the contract `release`."""

    verdict: Literal["pass", "fail", "pending"]
    checks: tuple[Json, ...] = field(default=())


@runtime_checkable
class Learning(Protocol):
    name: str
    kind: SlotKind

    def matches(self, action: str, masked_text: str) -> list[ConfirmedPattern]:
        """Confirmed patterns of the same action that look like this request."""
        ...

    def check_release(self, release: Json) -> ReleaseCheck: ...
