"""Real sound: a voice note as the app records it, and somebody who speaks in a call."""

import asyncio
import contextlib
import io
import math
from collections.abc import AsyncIterator, Callable

import av
import numpy as np
from edrak_listener import audio
from livekit import rtc


def note(seconds: float, tone: int = 440, codec: str = "aac", silent: tuple[float, float] = (0, 0)) -> bytes:
    """As the app records it: AAC in .m4a, one channel, 16 kHz. Nobody speaks between the two times of [silent]."""
    out = io.BytesIO()
    with av.open(out, "w", format="ipod") as file:
        stream = file.add_stream(codec, rate=audio.RATE, layout="mono", bit_rate=32_000)
        wave = 0.4 * np.sin(2 * np.pi * tone * np.arange(int(seconds * audio.RATE)) / audio.RATE)
        wave[int(silent[0] * audio.RATE) : int(silent[1] * audio.RATE)] = 0
        for begin in range(0, len(wave), 1024):
            piece = wave[begin : begin + 1024].astype("f4").reshape(1, -1)
            frame = av.AudioFrame.from_ndarray(piece, format="fltp", layout="mono")
            frame.sample_rate, frame.pts = audio.RATE, begin
            file.mux(stream.encode(frame))
        file.mux(stream.encode(None))
    return out.getvalue()


@contextlib.asynccontextmanager
async def person(
    url: str, token: str, tone: int, says: Callable[[float], bool] = lambda second: True
) -> AsyncIterator[rtc.Room]:
    """Somebody in a room, whose voice is one tone. [says]: whether they speak in this second of the call."""
    phone, source = rtc.Room(), rtc.AudioSource(48_000, 1)
    await phone.connect(url, token)
    track = rtc.LocalAudioTrack.create_audio_track("microphone", source)
    await phone.local_participant.publish_track(
        track, rtc.TrackPublishOptions(source=rtc.TrackSource.SOURCE_MICROPHONE)
    )

    async def speak() -> None:
        at = 0
        while True:
            loud = 12_000 if says(at / 48_000) else 0
            wave = [int(loud * math.sin(2 * math.pi * tone * (at + i) / 48_000)) for i in range(480)]
            at += 480
            await source.capture_frame(rtc.AudioFrame(np.array(wave, "<i2").tobytes(), 48_000, 1, 480))

    voice = asyncio.create_task(speak())
    try:
        yield phone
    finally:
        voice.cancel()
        await phone.disconnect()
