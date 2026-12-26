"""The connection of the listener, `/v1/listener` (Appendix C). It shows its key in the first message."""

import asyncio
import hmac
import json
import uuid
from contextlib import suppress
from datetime import UTC, datetime
from typing import Annotated, Any, Literal

from edrak_ai.interfaces import Transcript, Word
from fastapi import APIRouter, WebSocket, WebSocketDisconnect
from pydantic import BaseModel, Field, FiniteFloat, StringConstraints, TypeAdapter, ValidationError

from edrak_server.api.parts import Services
from edrak_server.logging import log
from edrak_server.services.listeners import Listener
from edrak_server.services.live import REPLACED, SILENT, WRONG
from edrak_server.worker import Spoken

router = APIRouter()

# It says every 3 seconds that it is there. After this, the phones show "Not checked".
_SILENCE_S = 10

Part = Annotated[float, FiniteFloat, Field(ge=0, le=1)]
Seconds = Annotated[float, FiniteFloat, Field(ge=0)]
Text = Annotated[str, StringConstraints(max_length=200)]


class _Hello(BaseModel, extra="forbid"):
    type: Literal["hello"]
    service_token: str
    listener_id: Text
    recogniser: Text | None
    live: bool
    notes: bool


class _Word(BaseModel, extra="forbid"):
    w: Annotated[str, StringConstraints(min_length=1, max_length=200)]
    start_s: Seconds
    end_s: Seconds
    conf: Part


class _Segment(BaseModel, extra="forbid"):
    type: Literal["segment"]
    note_id: uuid.UUID | None = None
    call_id: uuid.UUID | None = None
    part: Annotated[int, Field(ge=1, le=1000)] | None = None
    speaker: uuid.UUID
    segment_id: Text
    final: bool
    words: Annotated[list[_Word], Field(max_length=2000)]
    mean_conf: Part | None
    speech_ratio: Part
    recogniser: Text
    start_at: FiniteFloat
    end_at: FiniteFloat

    def transcript(self) -> Transcript:
        words = tuple(Word(one.w, one.start_s, one.end_s, one.conf) for one in self.words)
        return Transcript(words, self.mean_conf if words else None, self.speech_ratio, self.recogniser)

    def spoken(self, now: datetime) -> Spoken:
        def at(seconds: float) -> datetime:
            """What it says about the time is never far away."""
            return datetime.fromtimestamp(min(max(seconds, now.timestamp() - 600), now.timestamp()), UTC)

        return Spoken(
            call_id=self.call_id,
            speaker=self.speaker,
            segment_id=self.segment_id,
            final=self.final,
            transcript=self.transcript(),
            start_at=at(self.start_at),
            end_at=at(self.end_at),
        )


class _Done(BaseModel, extra="forbid"):
    type: Literal["note.done"]
    note_id: uuid.UUID
    parts: Annotated[int, Field(ge=0, le=1000)] | None = None
    failed: Literal[True] | None = None


class _Heartbeat(BaseModel, extra="forbid"):
    type: Literal["heartbeat"]
    calls: list[uuid.UUID]
    clock: FiniteFloat


_FROM_IT = TypeAdapter(Annotated[_Segment | _Done | _Heartbeat, Field(discriminator="type")])


@router.websocket("/listener")
async def listener(socket: WebSocket) -> None:
    tools: Services = socket.app.state.services
    await socket.accept()
    # The network can end it at any moment. The listener comes again.
    with suppress(WebSocketDisconnect):
        hello = await _hello(socket, tools)
        if hello is None:
            log("listener_refused")
            await socket.close(WRONG)
            return
        one = Listener(
            lambda message, sound: _send(socket, message, sound),
            recogniser=hello.recogniser,
            live=hello.live,
            notes=hello.notes,
            host=socket.url.hostname or "",
        )
        await socket.send_json(
            {"type": "ready", "server_time": tools.now().timestamp(), "release_id": tools.listeners.release_id}
        )
        tools.listeners.enter(one)
        log("listener_open")
        try:
            await socket.close(await _listen(socket, tools, one))
        finally:
            tools.listeners.leave(one)
            log("listener_closed")


async def _hello(socket: WebSocket, tools: Services) -> _Hello | None:
    try:
        async with asyncio.timeout(tools.settings.hello_timeout_s):
            hello = _Hello.model_validate(await _next(socket))
    except (TimeoutError, ValueError):
        return None
    right = tools.settings.listener_key.encode()
    return hello if hmac.compare_digest(hello.service_token.encode(errors="replace"), right) else None


async def _listen(socket: WebSocket, tools: Services, one: Listener) -> int:
    """Until it is silent, says something wrong, or another one takes its place. Gives back the reason."""
    replaced = asyncio.create_task(one.replaced.wait())
    try:
        while True:
            message = asyncio.create_task(_next(socket))
            await asyncio.wait({message, replaced}, timeout=_SILENCE_S, return_when=asyncio.FIRST_COMPLETED)
            if not message.done():
                message.cancel()
                return REPLACED if replaced.done() else SILENT
            try:
                _take(tools, one, _FROM_IT.validate_python(await message))
            except (ValidationError, ValueError):
                # Without the text of the error: it repeats the words.
                log("listener_wrong")
                return WRONG
    finally:
        replaced.cancel()


def _take(tools: Services, one: Listener, message: _Segment | _Done | _Heartbeat) -> None:
    if isinstance(message, _Heartbeat):
        tools.listeners.beat(one, message.calls)
    elif isinstance(message, _Segment) and message.call_id is not None:
        chat = tools.calls.chat_of(message.call_id, message.speaker)
        if chat is not None and tools.worker is not None:
            tools.worker.heard_in_call(chat, message.spoken(tools.now()))
    elif isinstance(message, _Segment) and message.note_id is not None and message.part is not None:
        # The parts of a note are only sent when they are final.
        if message.final:
            one.part(message.note_id, message.part, message.transcript())
    elif isinstance(message, _Done):
        one.done(message.note_id, None if message.failed else message.parts)


async def _send(socket: WebSocket, message: dict, sound: bytes | None) -> None:
    try:
        await socket.send_json(message)
        if sound is not None:
            await socket.send_bytes(sound)
    except (WebSocketDisconnect, RuntimeError):
        # It has gone at this moment. `leave` tells whoever waits.
        log("listener_gone")


async def _next(socket: WebSocket) -> Any:
    """Raises [ValueError] for something that is no JSON."""
    return json.loads(await socket.receive_text())
