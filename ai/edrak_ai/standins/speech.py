"""Stand-ins for speech: words typed by a developer take the place of recognised words.

With nothing typed they recognise nothing, which the app shows as "Not checked".
"""

from __future__ import annotations

import numpy as np

from edrak_ai.interfaces import LiveSegment, LiveStream, SlotKind, Transcript, Word
from edrak_ai.models.speech import RATE, Heard

SECONDS_PER_WORD = 0.4
NAME = "typed-words"


def transcript_of(text: str, end_s: float = 0) -> Transcript:
    """[end_s]: when the last word was said, if there was time for so many words."""
    typed = text.split()
    begin = max(0.0, end_s - len(typed) * SECONDS_PER_WORD)
    words = tuple(
        Word(
            w=w,
            start_s=round(begin + i * SECONDS_PER_WORD, 3),
            end_s=round(begin + (i + 1) * SECONDS_PER_WORD, 3),
            conf=1.0,
        )
        for i, w in enumerate(typed)
    )
    return Transcript(
        words=words, mean_conf=1.0 if words else None, speech_ratio=1.0 if words else 0.0, recogniser=NAME
    )


class TypedNoteRecogniser:
    name = NAME
    kind: SlotKind = "stand-in"

    def __init__(self) -> None:
        self._next = ""

    def say(self, text: str) -> None:
        """The words that the next voice note "contains"."""
        self._next = text

    def recognise(self, pcm: bytes) -> Transcript:
        text, self._next = self._next, ""
        return transcript_of(text)


class _TypedStream:
    def __init__(self, speaker: str, waiting: list[tuple[str, bool]]) -> None:
        self._speaker, self._waiting, self._count = speaker, waiting, 0
        self._heard_s = 0.0

    def feed(self, pcm: bytes) -> list[LiveSegment]:
        # 16 kHz, 16 bit.
        self._heard_s += len(pcm) / 32_000
        found = []
        while self._waiting:
            text, final = self._waiting.pop(0)
            found.append(LiveSegment(f"{self._speaker}-{self._count}", final, transcript_of(text, self._heard_s)))
            self._count += final
        return found

    def finish(self) -> list[LiveSegment]:
        return self.feed(b"")


class TypedLiveRecogniser:
    name = NAME
    kind: SlotKind = "stand-in"

    def __init__(self) -> None:
        self._waiting: dict[str, list[tuple[str, bool]]] = {}

    def say(self, speaker: str, text: str, *, final: bool = True) -> None:
        self._waiting.setdefault(speaker, []).append((text, final))

    def start(self, speaker: str) -> LiveStream:
        return _TypedStream(speaker, self._waiting.setdefault(speaker, []))


class FixedWords:
    """A speech model that always hears the same words, spread over the sound (task 9.3). Only for trying the way."""

    name = "fixed-words"
    version = "1"
    kind: SlotKind = "stand-in"

    def __init__(self, text: str = "send me the code now") -> None:
        self._words = text.split()

    def transcribe(self, sound: np.ndarray) -> Heard:
        step = len(sound) / RATE / len(self._words)
        return Heard([Word(w, n * step, (n + 1) * step, 0.9) for n, w in enumerate(self._words)])
