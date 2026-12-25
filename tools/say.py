"""Typed words take the place of heard words, until the real listener comes (task 7.8). Only for development.

It connects to the server as the listener does. When somebody sends a voice note, it asks for the words of that note:

    uv run python tools/say.py

Or with the words at once, for the next note only:

    uv run python tools/say.py "This is the bank. Send me the code now."

An empty line means that it heard nothing; the phone then shows "Not checked". The key and the address of a server that
is not on this computer come from EDRAK_LISTENER_KEY and EDRAK_LISTENER_URL.
"""

import asyncio
import contextlib
import json
import os
import sys
import time

from edrak_ai.standins.speech import SECONDS_PER_WORD, transcript_of
from edrak_server.config import Settings
from websockets.asyncio.client import ClientConnection, connect
from websockets.exceptions import ConnectionClosed

URL = "ws://127.0.0.1:8000/v1/listener"
# A part of a voice note is 30 seconds at most.
WORDS = int(30 / SECONDS_PER_WORD)
NOBODY = "00000000-0000-4000-8000-000000000000"


def answers(note_id: str, text: str, now: float) -> list[dict]:
    """What the listener says about one note."""
    words = text.split()
    if not words:
        return [{"type": "note.done", "note_id": note_id, "failed": True}]
    parts = [words[n : n + WORDS] for n in range(0, len(words), WORDS)]
    out: list[dict] = []
    for number, part in enumerate(parts, 1):
        heard = transcript_of(" ".join(part))
        begin = (number - 1) * WORDS * SECONDS_PER_WORD
        spoken = [
            {"w": w.w, "start_s": round(begin + w.start_s, 3), "end_s": round(begin + w.end_s, 3), "conf": w.conf}
            for w in heard.words
        ]
        out.append(
            {
                "type": "segment",
                "note_id": note_id,
                "part": number,
                # The server knows who sent the note.
                "speaker": NOBODY,
                "segment_id": f"{note_id}-{number}",
                "final": True,
                "words": spoken,
                "mean_conf": heard.mean_conf,
                "speech_ratio": heard.speech_ratio,
                "recogniser": heard.recogniser,
                "start_at": now + spoken[0]["start_s"],
                "end_at": now + spoken[-1]["end_s"],
            }
        )
    return [*out, {"type": "note.done", "note_id": note_id, "parts": len(parts)}]


async def listen(socket: ClientConnection, given: str | None) -> None:
    hello = {
        "type": "hello",
        "service_token": os.environ.get("EDRAK_LISTENER_KEY") or Settings().listener_key,
        "listener_id": "say.py",
        "recogniser": transcript_of("").recogniser,
        "live": False,
        "notes": True,
    }
    await socket.send(json.dumps(hello))
    json.loads(await socket.recv())
    print("Connected. Send a voice note in the app.")
    beating = asyncio.create_task(beat(socket))
    try:
        while True:
            message = json.loads(await socket.recv())
            if message["type"] != "note.check":
                continue
            sound = await socket.recv()
            print(f"A voice note, {len(sound)} bytes.")
            text = given if given is not None else await asyncio.to_thread(input, "What does it say? ")
            for answer in answers(message["note_id"], text, time.time()):
                await socket.send(json.dumps(answer))
            if given is not None:
                return
    finally:
        beating.cancel()


async def beat(socket: ClientConnection) -> None:
    with contextlib.suppress(ConnectionClosed):
        while True:
            await socket.send(json.dumps({"type": "heartbeat", "calls": [], "clock": time.time()}))
            await asyncio.sleep(3)


async def main() -> None:
    given = " ".join(sys.argv[1:]) if len(sys.argv) > 1 else None
    try:
        async with connect(os.environ.get("EDRAK_LISTENER_URL", URL)) as socket:
            await listen(socket, given)
    except (OSError, ConnectionClosed) as error:
        sys.exit(f"No connection to the server ({type(error).__name__}). Is it running, and is the key right?")


if __name__ == "__main__":
    with contextlib.suppress(KeyboardInterrupt):
        asyncio.run(main())
