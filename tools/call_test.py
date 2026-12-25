"""Task 7.3: a call between the app on an emulator and another person, with real sound both ways.

With `app/integration_test/call_test.dart` built as a debug app, and with the server and LiveKit running (README):

    uv run python tools/call_test.py emulator-5554 FIRST_INVITE SECOND_INVITE [SECONDS]

The other person is this program: it takes every call, says yes to the notice, plays a tone, and measures what it hears.
The first call lasts SECONDS. After that it calls back. The app presses its own buttons and says what it saw.
"""

import asyncio
import json
import logging
import math
import re
import sys
import time

from livekit import rtc
from other_phone import APP, ROOT, SERVER, Person, Phone
from websockets.asyncio.client import connect

RATE = 16_000
STEP = RATE // 100
TONE = 440


class Voice:
    """One call of the other person: a tone out, and what comes in."""

    def __init__(self) -> None:
        self.room = rtc.Room()
        # For each second: how many seconds of sound came, and how loud it was.
        self.heard: list[tuple[float, float]] = []
        self._jobs: list[asyncio.Task[None]] = []

    async def start(self, url: str, token: str) -> None:
        self.room.on("track_subscribed", lambda track, *_: self._go(self._listen(track)))
        await self.room.connect(url, token)
        source = rtc.AudioSource(RATE, 1)
        track = rtc.LocalAudioTrack.create_audio_track("microphone", source)
        options = rtc.TrackPublishOptions(source=rtc.TrackSource.SOURCE_MICROPHONE)
        await self.room.local_participant.publish_track(track, options)
        self._go(self._play(source))

    def _go(self, work) -> None:
        self._jobs.append(asyncio.create_task(work))

    async def _play(self, source: rtc.AudioSource) -> None:
        at = 0
        while True:
            wave = [int(9_000 * math.sin(2 * math.pi * TONE * (at + i) / RATE)) for i in range(STEP)]
            at += STEP
            sound = b"".join(one.to_bytes(2, "little", signed=True) for one in wave)
            await source.capture_frame(rtc.AudioFrame(sound, RATE, 1, STEP))

    async def _listen(self, track: rtc.Track) -> None:
        end, count, loud = time.monotonic() + 1, 0, 0.0
        async for event in rtc.AudioStream(track, sample_rate=RATE, num_channels=1):
            wave = event.frame.data
            count += len(wave)
            loud += sum(one * one for one in wave[::8]) * 8
            if time.monotonic() >= end:
                self.heard.append((count / RATE, math.sqrt(loud / count)))
                if len(self.heard) % 60 == 0:
                    print(f"  {len(self.heard)} s of sound", flush=True)
                end, count, loud = end + 1, 0, 0.0

    async def stop(self) -> None:
        for job in self._jobs:
            job.cancel()
        await self.room.disconnect()


async def person(omar: Person, chat: str, phone: Phone, told: list[str]) -> list[Voice]:
    """Takes the first call, waits for its end, and calls back."""
    calls: list[Voice] = []
    async with connect(f"ws://{SERVER}/v1/ws") as line:
        await line.send(json.dumps(omar.hello))
        # The first message brings the chat to the app.
        hello = {"client_id": omar.hello["device_id"], "conversation_id": chat, "text": "Call me when you can."}
        await line.send(json.dumps({"type": "message.send"} | hello))

        async def beat() -> None:
            while True:
                await asyncio.sleep(20)
                await line.send(json.dumps({"type": "ping"}))

        async def ask(call_id: str, what: str, body: dict | None = None) -> dict:
            return (await asyncio.to_thread(omar.ask, "POST", f"/calls/{call_id}/{what}", body)).json()

        beating = asyncio.create_task(beat())
        mine = ""
        async for text in line:
            news = json.loads(text)
            if news["type"] == "item":
                await line.send(json.dumps({"type": "ack", "item_ids": [news["item_id"]]}))
                if news["kind"] == "call":
                    told.append(f"{news['end_reason']} after {news['duration_s']:.0f} s")
                if len(told) == 2:
                    break
            if news["type"] != "call":
                continue
            call_id, state = news["call_id"], news["state"]
            print(f"  {state} {news.get('end_reason', '')}", flush=True)
            if state == "ringing" and call_id != mine:
                await asyncio.sleep(1)
                await ask(call_id, "answer")
                await ask(call_id, "notice", {"accept": True})
            elif state == "connecting":
                access = await ask(call_id, "join")
                calls.append(Voice())
                await calls[-1].start(access["livekit_url"].replace("10.0.2.2", "127.0.0.1"), access["livekit_token"])
            elif state == "connected" and call_id == mine:
                await asyncio.sleep(6)
                await ask(call_id, "end")
            elif state == "ended":
                await calls[-1].stop()
                if not mine:
                    await asyncio.sleep(3)
                    body = {"client_id": omar.hello["device_id"], "conversation_id": chat, "notice_ok": True}
                    answer = await asyncio.to_thread(omar.ask, "POST", "/calls", body)
                    mine = answer.json()["call_id"]
        beating.cancel()
    return calls


def main() -> int:
    logging.getLogger("livekit").setLevel(logging.CRITICAL)
    device, first, second, *more = sys.argv[1:]
    phone = Phone(device)
    phone.install()
    phone.adb("shell", "pm", "grant", APP, "android.permission.RECORD_AUDIO")
    # With the screen off the app draws nothing, and the test in it would stand still.
    phone.adb("shell", "settings", "put", "system", "screen_off_timeout", "1800000")
    phone.give(f"{first} {more[0] if more else 20}")
    phone.start()
    email = phone.wait_for(r"CALL account (\S+)", 40)[1]
    omar = Person("Omar", second)
    chat = omar.chat_with(email)
    told: list[str] = []
    try:
        calls = asyncio.run(person(omar, chat, phone, told))
    finally:
        (ROOT / "app/build/call_test_app.txt").write_text(phone.said(), "utf-8")
    phone.wait_for("CALL done", 30)
    for line in re.findall(r"CALL (.+)", phone.said()):
        if not line.startswith("account"):
            print("  app:", line.strip())
    ok = [one.split()[0] for one in told] == ["hung_up", "hung_up"]
    for number, voice in enumerate(calls, 1):
        seconds = [f"{level:.0f}" for _, level in voice.heard]
        came = [count for count, _ in voice.heard[1:]]
        whole = sum(count > 0.9 for count in came) / max(1, len(came))
        print(
            f"call {number}: {told[number - 1]}, {len(came)} s heard, {whole:.0%} of them whole, loud: {seconds[:40]}"
        )
        ok &= whole > 0.95
    phone.adb("uninstall", APP)
    print("OK" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
