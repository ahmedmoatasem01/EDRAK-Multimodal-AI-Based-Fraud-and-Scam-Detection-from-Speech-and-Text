"""The listener's end of its connection. What goes both ways is compared with the contract."""

import json
import uuid
from contextlib import contextmanager

import golden_set as golden
from edrak_ai.standins.speech import SECONDS_PER_WORD, transcript_of
from edrak_listener import segments
from edrak_listener.audio import PART_S
from edrak_server.config import Settings
from jsonschema import Draft202012Validator
from referencing import Registry, Resource

_SCHEMAS = [json.loads(one.read_text("utf-8")) for one in golden.CONTRACTS.glob("*.schema.json")]
_REGISTRY = Registry().with_resources((one["$id"], Resource.from_contents(one)) for one in _SCHEMAS)
_ID = next(one["$id"] for one in _SCHEMAS if "listener_message" in one["$defs"])
SENT = Draft202012Validator({"$ref": f"{_ID}#/$defs/listener_message"}, registry=_REGISTRY)
RECEIVED = Draft202012Validator({"$ref": f"{_ID}#/$defs/server_message"}, registry=_REGISTRY)
SOUND = b"\0\0\0\x18ftypM4A " + b"the sound itself" * 100


def answers(note_id: str, words: str) -> list[dict]:
    """What the listener says about one note."""
    said, size = words.split(), int(PART_S / SECONDS_PER_WORD)
    parts = [" ".join(said[n : n + size]) for n in range(0, len(said), size)]
    if not parts:
        return [{"type": "note.done", "note_id": note_id, "failed": True}]
    heard = [
        segments.of_note(uuid.UUID(note_id), n, transcript_of(one), 1796407371.0, (n - 1) * PART_S)
        for n, one in enumerate(parts, 1)
    ]
    return [*heard, {"type": "note.done", "note_id": note_id, "parts": len(parts)}]


class Ears:
    """The listener's end of the connection. What goes both ways is compared with the contract."""

    def __init__(self, socket) -> None:
        self.socket = socket
        self.ready: dict = {}

    def send(self, message: dict) -> None:
        assert not [error.message for error in SENT.iter_errors(message)]
        self.socket.send_json(message)

    def next(self) -> dict:
        message = self.socket.receive_json()
        assert not [error.message for error in RECEIVED.iter_errors(message)]
        return message

    def note(self) -> str:
        """Waits for a note. Gives back its id."""
        message = self.next()
        assert message["type"] == "note.check"
        assert self.socket.receive_bytes() == SOUND
        return message["note_id"]

    def hears(self, words: str) -> None:
        for answer in answers(self.note(), words):
            self.send(answer)


def hello(**other) -> dict:
    return {
        "type": "hello",
        "service_token": Settings().listener_key,
        "listener_id": "test",
        "recogniser": "typed-words",
        "live": False,
        "notes": True,
    } | other


@contextmanager
def listener(server, **other):
    with server.client.websocket_connect("/v1/listener") as socket:
        ears = Ears(socket)
        ears.send(hello(**other))
        ears.ready = ears.next()
        assert ears.ready["type"] == "ready"
        yield ears
