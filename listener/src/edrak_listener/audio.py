"""The sound of a voice note, in the form that a speech model reads. It never leaves the memory."""

import io
from collections.abc import Iterator

import av

# 16 kHz, one channel, 16 bit.
RATE = 16_000
BYTES_PER_S = RATE * 2
# A part of a note is this long at most, and gets its own decision (plan, task 6.7).
PART_S = 30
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


def parts_of(sound: bytes) -> Iterator[bytes]:
    for begin in range(0, len(sound), PART_S * BYTES_PER_S):
        yield sound[begin : begin + PART_S * BYTES_PER_S]
