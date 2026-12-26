"""The way of a speech model into EDRAK (task 9.3), for voice notes and for live calls. It cuts the sound as the design
says (9.1, D-095):

- A stretch of speech ends at a pause of 0.5 s, or after 30 s. Its reading is final.
- While somebody goes on speaking, the stretch is read again from its start every 2 s. The words on which two readings
  in a row agree, and every word before them, are provisional.
- A stretch with voice in less than 30 % of it, or that the model itself takes for no speech, has no words.

A new model needs only `SpeechModel`: sound in, words out. It keeps nothing, and nothing is written to the disk.
"""

from __future__ import annotations

import math
import threading
from collections.abc import Callable, Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import Protocol

import numpy as np
import onnxruntime

from edrak_ai.interfaces import LiveSegment, SlotKind, Transcript, Word

RATE = 16_000
LONGEST_S = 30
PAUSE_S = 0.5
AGAIN_S = 2.0
# Kept from before the first voice, so that the first letter is not lost.
LEAD_S = 0.3
VOICE_FROM, VOICE_UNTIL = 0.5, 0.35
LEAST_SHARE = 0.3
# A knock on the table is shorter.
LEAST_VOICE_S = 0.09
MOST_NO_SPEECH = 0.6

_WINDOW = 512
_WINDOW_S = _WINDOW / RATE
_WINDOW_BYTES = 2 * _WINDOW


@dataclass(frozen=True)
class Heard:
    """`words` count their times from the start of the sound. `no_speech` is what some models say about themselves."""

    words: Sequence[Word]
    no_speech: float = 0.0


class SpeechModel(Protocol):
    name: str
    version: str
    kind: SlotKind

    def transcribe(self, sound: np.ndarray) -> Heard:
        """`sound`: float32 between -1 and 1, 16 kHz, one channel, 30 seconds at most. Called by one at a time."""
        ...


class Voices(Protocol):
    """Finds out where somebody speaks."""

    def start(self) -> Callable[[np.ndarray], float]:
        """For one stream of sound. Each call gets the next 512 samples, and gives the probability of a voice."""
        ...


class SileroVoices:
    """Silero VAD, version 5 or later, from its file `silero_vad.onnx`."""

    _BEFORE = 64

    def __init__(self, file: Path) -> None:
        options = onnxruntime.SessionOptions()
        options.intra_op_num_threads = options.inter_op_num_threads = 1
        self._session = onnxruntime.InferenceSession(str(file), options, providers=["CPUExecutionProvider"])

    def start(self) -> Callable[[np.ndarray], float]:
        state = np.zeros((2, 1, 128), np.float32)
        before = np.zeros(self._BEFORE, np.float32)

        def voice(window: np.ndarray) -> float:
            nonlocal state, before
            given = {"input": np.concatenate([before, window])[None], "state": state, "sr": np.array(RATE, np.int64)}
            sure, state = self._session.run(["output", "stateN"], given)
            before = window[-self._BEFORE :]
            return float(sure[0][0])

        return voice


class LoudVoices:
    """Takes everything loud for a voice. Only for trying, without a file."""

    def start(self) -> Callable[[np.ndarray], float]:
        return lambda window: float(np.sqrt(np.mean(window**2)) > 0.01)


class Recogniser:
    """A speech model as both speech slots of EDRAK: `recognise` for voice notes, `start` for live calls."""

    def __init__(self, model: SpeechModel, voices: Voices) -> None:
        self.name, self.version, self.kind = model.name, model.version, model.kind
        self._model, self._voices = model, voices
        self._one = threading.Lock()

    def recognise(self, pcm: bytes) -> Transcript:
        stream = _Stream(self, live=False)
        found = [*stream.feed(pcm), *stream.finish()]
        words = tuple(word for one in found for word in one.transcript.words)
        return self.transcript(words, stream.voice_share)

    def start(self, speaker: str) -> _Stream:
        return _Stream(self, live=True)

    def read(self, pcm: bytes, begin_s: float) -> tuple[Word, ...]:
        """The words with times that count from the first sound of the stream, where this sound began at [begin_s]."""
        sound = _samples(pcm)
        with self._one:
            heard = self._model.transcribe(sound)
        if heard.no_speech > MOST_NO_SPEECH:
            return ()
        end, words = len(sound) / RATE, []
        for one in heard.words:
            if not (math.isfinite(one.start_s) and math.isfinite(one.end_s) and 0 <= one.conf <= 1):
                raise ValueError("the speech model gave something that is no number")
            start = min(max(one.start_s, 0.0), end)
            stop = min(max(one.end_s, start), end)
            # One word for each word, whatever the model takes for one.
            said = one.w.split()
            step = (stop - start) / max(len(said), 1)
            words += [
                Word(w, round(begin_s + start + n * step, 3), round(begin_s + start + (n + 1) * step, 3), one.conf)
                for n, w in enumerate(said)
            ]
        return tuple(words)

    def voice(self) -> Callable[[np.ndarray], float]:
        return self._voices.start()

    def transcript(self, words: tuple[Word, ...], share: float) -> Transcript:
        mean = sum(one.conf for one in words) / len(words) if words else None
        return Transcript(words, mean, share, self.name)


class _Stream:
    """One speaker of one call, or one voice note."""

    def __init__(self, recogniser: Recogniser, *, live: bool) -> None:
        self._recogniser, self._live = recogniser, live
        self._voice = recogniser.voice()
        self._rest = b""
        self._windows = self._voiced = self._count = 0
        # Where `_sound` begins, in bytes from the start of the stream.
        self._begin = 0
        self._sound = bytearray()
        self._new_stretch()

    @property
    def voice_share(self) -> float:
        return self._voiced / self._windows if self._windows else 0.0

    def feed(self, pcm: bytes) -> list[LiveSegment]:
        sound, found = self._rest + pcm, []
        whole = len(sound) - len(sound) % _WINDOW_BYTES
        self._rest = sound[whole:]
        for at in range(0, whole, _WINDOW_BYTES):
            found += self._window(sound[at : at + _WINDOW_BYTES])
        # Only at the end of all that is there: when it is behind, it does not read what is old already.
        if self._live and self._speaks and len(self._sound) - self._read_at >= _bytes(AGAIN_S):
            found += self._read_again()
        return found

    def finish(self) -> list[LiveSegment]:
        found = self.feed(bytes(-len(self._rest) % _WINDOW_BYTES)) if self._rest else []
        return found + (self._end() if self._speaks else [])

    def _new_stretch(self) -> None:
        self._speaks = False
        # In windows, from the first voice of the stretch on.
        self._length = self._with_voice = self._quiet = 0
        self._read_at = 0
        self._last: tuple[Word, ...] = ()
        self._agreed = 0

    def _window(self, window: bytes) -> list[LiveSegment]:
        sure = self._voice(_samples(window))
        if not 0 <= sure <= 1:
            # Silence would be the wrong guess: then nobody would be checked.
            raise ValueError("the finder of voices gave no probability")
        voice = sure >= (VOICE_UNTIL if self._speaks else VOICE_FROM)
        self._windows += 1
        self._voiced += voice
        self._sound += window
        if not self._speaks:
            if not voice:
                self._forget(len(self._sound) - _bytes(LEAD_S))
                return []
            self._speaks = True
        self._length += 1
        self._with_voice += voice
        self._quiet = 0 if voice else self._quiet + 1
        if self._quiet * _WINDOW_S >= PAUSE_S or len(self._sound) + _WINDOW_BYTES > _bytes(LONGEST_S):
            return self._end()
        return []

    def _forget(self, count: int) -> None:
        if count > 0:
            del self._sound[:count]
            self._begin += count

    def _share(self) -> float:
        """Of voice, without the pause at the end."""
        return self._with_voice / (self._length - self._quiet)

    def _read(self) -> tuple[Word, ...]:
        if self._share() < LEAST_SHARE or self._with_voice * _WINDOW_S < LEAST_VOICE_S:
            return ()
        return self._recogniser.read(bytes(self._sound), self._begin / (2 * RATE))

    def _read_again(self) -> list[LiveSegment]:
        self._read_at = len(self._sound)
        before, self._last = self._last, self._read()
        agreed = 0
        for old, new in zip(before, self._last, strict=False):
            if _plain(old.w) != _plain(new.w):
                break
            agreed += 1
        if agreed <= self._agreed:
            return []
        self._agreed = agreed
        return [self._segment(self._last[:agreed], final=False)]

    def _end(self) -> list[LiveSegment]:
        words = self._read()
        # Provisional words that were wrong are taken back by a final reading without words.
        found = [self._segment(words, final=True)] if words or self._agreed else []
        self._count += 1
        self._forget(len(self._sound) - (_bytes(LEAD_S) if self._quiet * _WINDOW_S >= LEAD_S else 0))
        self._new_stretch()
        return found

    def _segment(self, words: tuple[Word, ...], *, final: bool) -> LiveSegment:
        return LiveSegment(str(self._count), final, self._recogniser.transcript(words, self._share()))


def _bytes(seconds: float) -> int:
    return 2 * int(RATE * seconds)


def _samples(pcm: bytes) -> np.ndarray:
    return np.frombuffer(pcm, "<i2").astype(np.float32) / 32768


def _plain(word: str) -> str:
    return "".join(one for one in word.lower() if one.isalnum()) or word
