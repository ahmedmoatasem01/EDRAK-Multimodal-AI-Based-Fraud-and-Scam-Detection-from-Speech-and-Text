"""Typed words take the place of heard words, while there is no speech model. Only for development.

This is the real listener, with a person in the place of the speech model:

    uv run python tools/say.py

It asks for the words of each voice note. An empty line means that it heard nothing; the phone then shows "Not checked".

In a call, each of the two people gets a number, and a line is what one of them says. With a question mark the words are
provisional, as a speech model gives them first. The next line of the same person takes their place:

    1? send me the coat
    1 send me the code

The key and the address of a server that is not on this computer come from EDRAK_LISTENER_KEY and EDRAK_LISTENER_URL.
"""

import asyncio
import os
import queue
import re
import sys
import threading

from edrak_ai.interfaces import LiveStream, SlotKind, Transcript
from edrak_ai.standins.speech import NAME, TypedLiveRecogniser, transcript_of
from edrak_listener.audio import BYTES_PER_S
from edrak_listener.logs import set_up_logs
from edrak_listener.main import Ears, key_and_url, listen
from edrak_server.config import Settings


def show(line: str) -> None:
    print(line, flush=True)


class Typist:
    """Hears a part of a voice note by asking whoever sits here."""

    name = NAME
    kind: SlotKind = "stand-in"

    def __init__(self) -> None:
        self.asks = threading.Event()
        self.typed: queue.Queue[str] = queue.Queue()

    def recognise(self, pcm: bytes) -> Transcript:
        self.asks.set()
        show(f"A voice note, {len(pcm) / BYTES_PER_S:.0f} seconds. What does it say?")
        return transcript_of(self.typed.get())


class Speakers(TypedLiveRecogniser):
    """Gives everybody who is heard a number."""

    def __init__(self) -> None:
        super().__init__()
        self.numbers: dict[str, str] = {}

    def start(self, speaker: str) -> LiveStream:
        number = self.numbers.setdefault(speaker, str(len(self.numbers) + 1))
        show(f"In the call: {number} is {speaker}")
        return super().start(speaker)

    def type(self, line: str) -> bool:
        found = re.fullmatch(r"(\d+)(\??)\s+(.+)", line)
        speaker = next((one for one, number in self.numbers.items() if found and number == found[1]), None)
        if speaker is None:
            return False
        self.say(speaker, found[3], final=not found[2])
        return True


def read(notes: Typist, calls: Speakers) -> None:
    for line in sys.stdin:
        text = line.strip()
        if notes.asks.is_set():
            notes.asks.clear()
            notes.typed.put(text)
        elif text and not calls.type(text):
            show("Begin with the number of somebody in a call, as in: 1 send me the code")
    # Whoever started this has gone.
    os._exit(0)


def main() -> None:
    set_up_logs()
    key, url = key_and_url()
    notes, calls = Typist(), Speakers()
    threading.Thread(target=read, args=(notes, calls), daemon=True).start()
    show("Send a voice note, or call somebody.")
    try:
        asyncio.run(listen(url, key or Settings().listener_key, "say.py", Ears(calls, notes)))
    except KeyboardInterrupt:
        # Python would wait for a question that nobody answers any more.
        os._exit(0)


if __name__ == "__main__":
    main()
