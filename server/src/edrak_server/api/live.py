"""The live connection, `/v1/ws` (Appendix C).

The first message of the phone holds its access token. The token never stands in the address, because addresses end up
in the logs of the machines on the way. After that the phone sends a `ping` when it has nothing else to say, and the
server closes a connection on which nothing came for a while.
"""

import asyncio
import json
import time
import uuid
from contextlib import suppress
from datetime import UTC, datetime
from typing import Annotated, Any, Literal

from fastapi import APIRouter, WebSocket, WebSocketDisconnect
from pydantic import BaseModel, Field, StringConstraints, ValidationError

from edrak_server.api.config import PROTOCOL
from edrak_server.api.parts import AppVersion, Services, Token
from edrak_server.errors import ApiError
from edrak_server.guard import RateLimit
from edrak_server.logging import log
from edrak_server.services.feedback import UnknownDecision
from edrak_server.services.live import SILENT, TOO_LARGE, WRONG, Connection, error_message, refusal
from edrak_server.services.messages import Refused, plain_text
from edrak_server.services.ticks import status
from edrak_server.services.tokens import Who

router = APIRouter()

# So many items are on their way to a phone at the same time. The next ones follow when it saved some.
_ON_THE_WAY = 200

# So long the last message may take on a bad network.
_LAST_WORDS_S = 10


class Hello(BaseModel):
    type: Literal["hello"]
    token: Token
    device_id: Annotated[str, StringConstraints(max_length=36)]
    app_version: AppVersion
    protocol: int


class _Send(BaseModel, extra="forbid"):
    type: Literal["message.send"]
    client_id: uuid.UUID
    conversation_id: uuid.UUID
    text: str


class _Ack(BaseModel, extra="forbid"):
    type: Literal["ack"]
    item_ids: Annotated[list[uuid.UUID], Field(min_length=1)]


class _Read(BaseModel, extra="forbid"):
    type: Literal["read"]
    conversation_id: uuid.UUID
    up_to_seq: Annotated[int, Field(ge=0, lt=2**63)]


class _Typing(BaseModel, extra="forbid"):
    type: Literal["typing"]
    conversation_id: uuid.UUID
    on: bool


class _Feedback(BaseModel, extra="forbid"):
    type: Literal["feedback"]
    client_id: uuid.UUID
    card_id: Annotated[str, StringConstraints(max_length=200)]
    revision: Annotated[int, Field(ge=0, lt=2**31)]
    slot_id: Annotated[str, StringConstraints(max_length=20)] | None
    kind: Literal["displayed", "dismiss", "already_did_it", "mark_false_alarm", "report_missed_scam", "block_contact"]
    # By the clock of the phone, moved by what `ready` told it about ours. An old phone sends its own time.
    at: Annotated[float, Field(ge=1_500_000_000, le=5_000_000_000)]


class _Gone(Exception):
    """The phone closed the connection, or the network did."""


class _TooLarge(Exception):
    pass


class _NotJson(Exception):
    pass


@router.websocket("/ws")
async def live(socket: WebSocket) -> None:
    await socket.accept()
    await _Talk(socket).run()


class _Talk:
    def __init__(self, socket: WebSocket) -> None:
        self._socket = socket
        self._tools: Services = socket.app.state.services
        settings = self._tools.settings
        self._limit = RateLimit(settings.live_messages_per_minute, settings.live_messages_at_once)

    async def run(self) -> None:
        try:
            who = await self._hello()
        except _Gone:
            return
        except ApiError as error:
            log("live_refused", code=error.code)
            code, last = refusal(error)
            with suppress(WebSocketDisconnect):
                await self._socket.send_json(last)
                await self._socket.close(code)
            return
        await self._go_on(Connection(who))

    async def _hello(self) -> Who:
        """Who this is. Raises an [ApiError] when the phone may not come in."""
        try:
            async with asyncio.timeout(self._tools.settings.hello_timeout_s):
                hello = Hello.model_validate(await self._next())
        except (TimeoutError, _NotJson, _TooLarge, ValidationError) as error:
            raise ApiError(400, "bad_request") from error
        if hello.protocol != PROTOCOL:
            raise ApiError(400, "update_needed")
        who = await self._tools.tokens.who(hello.token, self._tools.now())
        if str(who.device_id) != hello.device_id.lower():
            raise ApiError(401, "signed_out")
        return who

    async def _go_on(self, connection: Connection) -> None:
        started = time.monotonic()
        who, here = connection.who, self._tools.live
        ready = {"type": "ready", "account_id": str(who.account_id), "server_time": self._tools.now().timestamp()}
        connection.send(ready)
        log("live_open", account_id=who.account_id)
        jobs: list[asyncio.Task] = []
        try:
            await here.enter(connection)
            self._tools.pushes.is_back(who.account_id)
            if call := await self._tools.calls.now_for(who.account_id):
                connection.send(call)
            parts = (self._read(connection), self._write(connection), self._deliver(connection))
            jobs = [asyncio.create_task(part) for part in parts]
            done, _ = await asyncio.wait(jobs, return_when=asyncio.FIRST_COMPLETED)
            for one in done:
                one.result()
        finally:
            here.leave(connection)
            for one in jobs:
                one.cancel()
            # Before the wait: when the server itself stops, nothing after it runs.
            log(
                "live_closed",
                account_id=who.account_id,
                status=connection.code or 0,
                ms=round((time.monotonic() - started) * 1000),
            )
            if jobs:
                # Not `gather`: when it is cancelled too, it forgets by whom. Then that looks like an error.
                ended, _ = await asyncio.wait(jobs)
                for one in ended:
                    if not one.cancelled():
                        one.exception()

    async def _write(self, connection: Connection) -> None:
        # The network can end it at any moment. The phone comes again.
        with suppress(WebSocketDisconnect):
            code = await connection.write(self._socket.send_text)
            await self._socket.close(code)

    async def _read(self, connection: Connection) -> None:
        """Until the phone is gone. When the server ends it, this waits until the last words went out."""
        settings = self._tools.settings
        while connection.code is None:
            try:
                async with asyncio.timeout(settings.silence_timeout_s):
                    message = await self._next()
            except _Gone:
                return
            except TimeoutError:
                connection.end(SILENT)
            except _TooLarge:
                connection.end(TOO_LARGE)
            except _NotJson:
                connection.end(WRONG, error_message("bad_request"))
            else:
                # Too many: they wait here, and with them the phone. Nothing is thrown away.
                await asyncio.sleep(self._limit.wait_for(""))
                await self._take(connection, message)
        await asyncio.sleep(_LAST_WORDS_S)

    async def _deliver(self, connection: Connection) -> None:
        """Every waiting item, then how far the others got, and then each new item.

        It never ends by itself: the last words must still go out.
        """
        unreadable: set[uuid.UUID] = set()
        told = False
        on_the_way = connection.on_the_way
        while True:
            await connection.news.wait()
            connection.news.clear()
            room = _ON_THE_WAY - len(on_the_way)
            if room <= 0 or connection.code is not None:
                continue
            found = await self._tools.queue.waiting(
                connection.who.account_id, on_the_way | unreadable, room, self._tools.now()
            )
            for item_id, item in found:
                if item is None:
                    unreadable.add(item_id)
                else:
                    on_the_way.add(item_id)
                    connection.send(item)
            if found:
                connection.news.set()
            elif not told:
                told = True
                for chat in await self._tools.people.conversations(connection.who):
                    connection.send(status(chat["conversation_id"], chat["delivered_up_to"], chat["read_up_to"]))

    async def _next(self) -> Any:
        event = await self._socket.receive()
        if event["type"] == "websocket.disconnect":
            raise _Gone
        content = event.get("text") or event.get("bytes") or b""
        size = len(content.encode()) if isinstance(content, str) else len(content)
        if size > self._tools.settings.max_body_bytes:
            raise _TooLarge
        try:
            return json.loads(content)
        except (ValueError, RecursionError) as error:
            raise _NotJson from error

    async def _take(self, connection: Connection, message: Any) -> None:
        match message:
            case {"type": "ping"}:
                # A suspension by the team comes from another program, so the server asks the database here.
                await self._tools.live.check(connection.who.account_id)
                connection.send({"type": "pong"})
                connection.news.set()
            case {"type": "message.send"}:
                await self._message(connection, message)
            case {"type": "ack"}:
                await self._saved(connection, message)
            case {"type": "read"}:
                await self._was_read(connection, message)
            case {"type": "typing"}:
                await self._writes(connection, message)
            case {"type": "feedback"}:
                await self._feedback(connection, message)
            case _:
                connection.send(error_message("bad_request"))

    async def _message(self, connection: Connection, message: dict) -> None:
        """Answers `accepted` or `rejected`. When the database is away there is no answer, and the phone sends again."""
        try:
            body = _Send.model_validate(message)
        except ValidationError:
            # With its id the phone can say "Not sent" at the right message.
            connection.send(_rejected(message.get("client_id"), "bad_request"))
            return
        try:
            answer = await self._tools.messages.send(
                connection.who, body.client_id, body.conversation_id, plain_text(body.text), self._tools.now()
            )
        except Refused as refused:
            connection.send(_rejected(str(body.client_id), refused.code))
            if refused.code == "suspended":
                await self._tools.live.check(connection.who.account_id)
            return
        connection.send(
            {
                "type": "accepted",
                "client_id": str(body.client_id),
                "event_id": str(answer.event_id),
                "seq": answer.seq,
                "at": answer.at.timestamp(),
            }
        )
        self._tools.announce(answer, body.conversation_id)

    async def _feedback(self, connection: Connection, message: dict) -> None:
        try:
            body = _Feedback.model_validate(message)
            await self._tools.feedbacks.save(
                connection.who.account_id,
                client_id=body.client_id,
                card_id=body.card_id,
                revision=body.revision,
                slot_id=body.slot_id,
                kind=body.kind,
                at=datetime.fromtimestamp(body.at, UTC),
                now=self._tools.now(),
            )
        except ValidationError:
            connection.send(error_message("bad_request"))
            return
        except UnknownDecision:
            # With its id, or the phone would send it again for ever.
            connection.send({"type": "rejected", "client_id": str(body.client_id), "code": "bad_request"})
            return
        connection.send({"type": "feedback.saved", "client_id": str(body.client_id)})

    async def _saved(self, connection: Connection, message: dict) -> None:
        try:
            items = _Ack.model_validate(message).item_ids
        except ValidationError:
            connection.send(error_message("bad_request"))
            return
        ticks = await self._tools.queue.saved(connection.who.account_id, items, self._tools.now())
        connection.on_the_way.difference_update(items)
        connection.news.set()
        for one in ticks:
            self._tools.live.send(one.to, one.message())

    async def _was_read(self, connection: Connection, message: dict) -> None:
        try:
            body = _Read.model_validate(message)
        except ValidationError:
            connection.send(error_message("bad_request"))
            return
        moved = await self._tools.ticks.read(connection.who.account_id, body.conversation_id, body.up_to_seq)
        if moved is not None:
            self._tools.live.send(moved.to, moved.message())

    async def _writes(self, connection: Connection, message: dict) -> None:
        """Stored nowhere. Whoever is not connected does not hear it."""
        try:
            body = _Typing.model_validate(message)
        except ValidationError:
            connection.send(error_message("bad_request"))
            return
        other = await self._tools.ticks.hears_typing(connection.who.account_id, body.conversation_id)
        if other is not None:
            answer = {"type": "typing", "conversation_id": str(body.conversation_id), "on": body.on}
            self._tools.live.send(other, answer)


def _rejected(client_id: object, code: str) -> dict:
    try:
        return {"type": "rejected", "client_id": str(uuid.UUID(client_id)), "code": code}
    except (ValueError, TypeError, AttributeError):
        return error_message("bad_request")
