"""The sound of a voice note, in the form that a speech model reads. It never leaves the memory."""

import io
from collections.abc import Iterator

import av
import numpy as np

# 16 kHz, one channel, 16 bit.
RATE = 16_000
BYTES_PER_S = RATE * 2
# A part of a note is this long at most, and gets its own decision (plan, task 6.7).
PART_S = 30
_LOOK_BACK_S = 10
# The app stops recording after 5 minutes. A small file could unpack to hours of sound.
_LONGEST_S = 5 * 60 + 10


class BadSound(Exception):
    """This is no voice note."""


def sound_of(note: bytes) -> bytes:
    """Raises [BadSound]."""
    out = bytearray()
    try:
        with av.open(io.BytesIO(note), format="mp4") as file:
            # What the app records. FFmpeg can read hundreds of old formats, and every one is a way to attack it.
            if file.streams.audio[0].codec_context.name != "aac":
                raise BadSound
            change = av.AudioResampler(format="s16", layout="mono", rate=RATE)
            for frame in file.decode(audio=0):
                for one in change.resample(frame):
                    out += one.to_ndarray().tobytes()
                if len(out) > _LONGEST_S * BYTES_PER_S:
                    raise BadSound
            for one in change.resample(None):
                out += one.to_ndarray().tobytes()
    except (av.FFmpegError, IndexError, ValueError) as error:
        raise BadSound from error
    if not out:
        raise BadSound
    return bytes(out)


def parts_of(sound: bytes) -> Iterator[tuple[float, bytes]]:
    """Each part with the second in which it begins. It is cut where it is quietest, so that no word is cut."""
    begin, longest = 0, PART_S * BYTES_PER_S
    while begin < len(sound):
        end = begin + longest
        if end < len(sound):
            end = _quietest(sound, end - _LOOK_BACK_S * BYTES_PER_S, end)
        yield begin / BYTES_PER_S, sound[begin:end]
        begin = end


def _quietest(sound: bytes, begin: int, end: int) -> int:
    """The middle of the quietest 0.3 seconds. The last one, when there are more."""
    piece = BYTES_PER_S // 20
    loud = np.abs(np.frombuffer(sound[begin:end], "<i2").astype(np.int32)).reshape(-1, piece // 2).sum(axis=1)
    around = np.convolve(loud, np.ones(6, np.int64), "valid")
    return begin + (len(around) - 1 - int(np.argmin(around[::-1])) + 3) * piece
