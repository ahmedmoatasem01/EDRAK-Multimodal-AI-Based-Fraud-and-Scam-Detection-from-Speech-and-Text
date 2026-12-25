"""Task 7.8: the server, LiveKit and the listener as programs of their own, with two people without an app.

With LiveKit, the database and Mailpit running (README), and nothing on port 8000:

    uv run python tools/listener_test.py FIRST_INVITE SECOND_INVITE

Sara calls Omar. The listener comes into the call, is stopped in the middle, and comes again. Then Sara sends a note.
"""

import asyncio
import hashlib
import io
import json
import logging
import os
import subprocess
import sys
import tempfile
import time
import uuid
from collections.abc import Callable
from pathlib import Path

import av
import httpx
import numpy as np
from call_test import Voice
from other_phone import ROOT, SERVER, Person
from websockets.asyncio.client import connect

SCAM = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"


class Listener:
    """`tools/say.py`, with a folder of its own for temporary files. Nothing may appear in it."""

    def __init__(self, folder: str) -> None:
        env = os.environ | {"TMP": folder, "TEMP": folder, "TMPDIR": folder}
        command = [sys.executable, str(ROOT / "tools/say.py")]
        self._out = open(ROOT / "app/build/listener.txt", "ab")
        self.program = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=self._out, stderr=self._out, env=env)

    def type(self, line: str) -> None:
        self.program.stdin.write(f"{line}\n".encode())
        self.program.stdin.flush()

    def kill(self) -> None:
        self.program.kill()
        self.program.wait()
        self._out.close()


def note(seconds: int) -> bytes:
    """As the app records it."""
    out = io.BytesIO()
    with av.open(out, "w", format="ipod") as file:
        stream = file.add_stream("aac", rate=16_000, layout="mono", bit_rate=32_000)
        for number in range(seconds * 16_000 // 1024):
            frame = av.AudioFrame.from_ndarray(np.zeros((1, 1024), "f4"), format="fltp", layout="mono")
            frame.sample_rate, frame.pts = 16_000, number * 1024
            file.mux(stream.encode(frame))
        file.mux(stream.encode(None))
    return out.getvalue()


async def soon(what: Callable[[], object], seconds: float = 15) -> bool:
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if what():
            return True
        await asyncio.sleep(0.05)
    return False


class Test:
    def __init__(self, sara: Person, omar: Person, folder: str) -> None:
        self.sara, self.omar, self.folder = sara, omar, folder
        self.ok = True
        self.news: dict[str, list[dict]] = {"sara": [], "omar": []}

    def check(self, what: str, is_so: object) -> None:
        print("  ok  " if is_so else "  NOT ", what, flush=True)
        self.ok &= bool(is_so)

    async def follow(self, name: str, who: Person) -> None:
        async with connect(f"ws://{SERVER}/v1/ws") as line:
            await line.send(json.dumps(who.hello))
            async for text in line:
                self.news[name].append(json.loads(text))

    def checked(self, now: bool) -> bool:
        """What both phones show."""
        last = [[one for one in news if one["type"] == "call"][-1:] for news in self.news.values()]
        return all(one and one[0]["state"] == "connected" and one[0]["checked"] is now for one in last)

    async def ask(self, who: Person, path: str, body: dict | None = None) -> dict:
        return (await asyncio.to_thread(who.ask, "POST", path, body)).json()

    async def run(self) -> None:
        follows = [asyncio.create_task(self.follow(*one)) for one in (("sara", self.sara), ("omar", self.omar))]
        chat = (await self.ask(self.sara, "/conversations", {"account_id": self.omar.account_id}))["conversation_id"]
        listener = Listener(self.folder)
        voices = [Voice(), Voice()]
        try:
            body = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "notice_ok": True}
            call_id = (await self.ask(self.sara, "/calls", body))["call_id"]
            await self.ask(self.omar, f"/calls/{call_id}/answer")
            await self.ask(self.omar, f"/calls/{call_id}/notice", {"accept": True})
            for voice, who in zip(voices, (self.sara, self.omar), strict=True):
                access = await self.ask(who, f"/calls/{call_id}/join")
                await voice.start(access["livekit_url"], access["livekit_token"])
            self.check("they talk, and the listener hears both", await soon(lambda: self.checked(True)))
            await asyncio.sleep(3)
            listener.kill()
            self.check("the listener is stopped: not checked", await soon(lambda: self.checked(False)))
            await asyncio.sleep(12)
            state = (await asyncio.to_thread(self.sara.ask, "GET", f"/calls/{call_id}")).json()["state"]
            self.check("12 seconds later they still talk", state == "connected")
            whole = [sum(count > 0.8 for count, _ in voice.heard) for voice in voices]
            self.check(f"and hear each other ({whole} whole seconds)", min(whole) >= 13)
            listener = Listener(self.folder)
            self.check("it comes again: checked", await soon(lambda: self.checked(True), 25))
            await self.ask(self.sara, f"/calls/{call_id}/end")
            for voice in voices:
                await voice.stop()

            sound, listener_asks = note(7), "A voice note"
            fields = {
                "client_id": str(uuid.uuid4()),
                "conversation_id": chat,
                "duration_s": "7",
                "sha256": hashlib.sha256(sound).hexdigest(),
            }
            sends = {"data": fields, "files": {"audio": ("note.m4a", sound, "audio/mp4")}}
            headers = {"Authorization": f"Bearer {self.sara.hello['token']}"}
            answer = await asyncio.to_thread(httpx.post, f"http://{SERVER}/v1/notes", headers=headers, **sends)
            self.check("a voice note is sent", answer.status_code == 200)
            out = ROOT / "app/build/listener.txt"
            self.check("the listener has it", await soon(lambda: listener_asks in out.read_text("utf-8")))
            listener.type(SCAM)

            def decision() -> dict | None:
                items = [one for one in self.news["omar"] if one["type"] == "item" and one["kind"] == "decision"]
                return next((one for one in items if one["event_id"] == answer.json()["event_id"]), None)

            self.check("its words came back: a warning", await soon(lambda: (decision() or {}).get("level") == "WARN"))
            self.check("no file is left on its disk", not list(Path(self.folder).iterdir()))
            log = [one for one in out.read_text("utf-8").splitlines() if one.startswith("{")]
            self.check(f"no word in its log ({len(log)} lines)", log and "Horizon" not in str(log))
        finally:
            listener.kill()
            for one in follows:
                one.cancel()


def main() -> int:
    logging.getLogger("livekit").setLevel(logging.CRITICAL)
    first, second = sys.argv[1:]
    (ROOT / "app/build/listener.txt").unlink(missing_ok=True)
    command = [sys.executable, "-m", "uvicorn", "edrak_server.main:app", "--port", "8000"]
    with open(ROOT / "app/build/server.txt", "wb") as out, tempfile.TemporaryDirectory() as folder:
        server = subprocess.Popen(command, stdout=out, stderr=out)
        try:
            for _ in range(100):
                try:
                    httpx.get(f"http://{SERVER}/v1/health")
                    break
                except httpx.TransportError:
                    time.sleep(0.2)
            test = Test(Person("Sara", first), Person("Omar", second), folder)
            asyncio.run(test.run())
        finally:
            server.terminate()
            server.wait()
    print("OK" if test.ok else "FAILED")
    return 0 if test.ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
