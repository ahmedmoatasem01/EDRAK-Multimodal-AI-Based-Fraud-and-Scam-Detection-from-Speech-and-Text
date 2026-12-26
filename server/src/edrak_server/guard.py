"""Stands in front of everything: the size of a request, a simple limit for one address, one log line for each request,
and an answer for every error."""

import asyncio
import logging
import math
import time
import uuid
from collections import Counter
from collections.abc import AsyncIterator, Callable
from contextlib import asynccontextmanager, suppress
from ipaddress import IPv6Address, IPv6Network

from starlette.types import ASGIApp, Message, Receive, Scope, Send

from edrak_server.config import Settings
from edrak_server.errors import ApiError, error_answer
from edrak_server.logging import log

_VERSION = "/v1"
_NOTES = f"{_VERSION}/notes"
# At the same moment. A phone sends one after the other. All of them together are 240 MB at most.
_NOTES_OF_ONE = 3
_NOTES_OF_ALL = 40


class RateLimit:
    """For each key [at_once] requests at once, and [per_minute] over time. It lives in memory: there is one server
    process (plan, section 4)."""

    def __init__(self, per_minute: float, at_once: int, clock: Callable[[], float] = time.monotonic) -> None:
        self._per_second = per_minute / 60
        self._at_once = at_once
        self._clock = clock
        self._left: dict[str, tuple[float, float]] = {}
        self._cleaned = clock()

    def wait_for(self, key: str) -> int:
        """0 when the request may go on, otherwise the seconds until the next one."""
        now = self._clock()
        self._clean(now)
        left, at = self._left.get(key, (float(self._at_once), now))
        left = min(self._at_once, left + (now - at) * self._per_second)
        if left < 1:
            self._left[key] = (left, now)
            return max(1, math.ceil((1 - left) / self._per_second))
        self._left[key] = (left - 1, now)
        return 0

    def _clean(self, now: float) -> None:
        """Who has the full number again is the same as somebody new."""
        full_after = self._at_once / self._per_second
        if now - self._cleaned < full_after:
            return
        self._cleaned = now
        self._left = {key: one for key, one in self._left.items() if now - one[1] < full_after}

    def __len__(self) -> int:
        return len(self._left)


class _TooMany(Exception):
    """This person sends more voice notes at the same moment than a phone does."""


class _TooLarge(Exception):
    pass


class _TooSlow(Exception):
    pass


class _Gone(Exception):
    """The phone closed the connection while it was still sending."""


class Guard:
    def __init__(self, app: ASGIApp, settings: Settings, session_of: Callable[[str], uuid.UUID]) -> None:
        """[session_of]: who sends, by the access token, without the database. Raises an [ApiError]."""
        self._app = app
        self._settings = settings
        self._session_of = session_of
        # Who is sending a voice note at this moment.
        self._sending: Counter[uuid.UUID] = Counter()
        self._limit = RateLimit(settings.requests_per_minute, settings.requests_at_once)

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] == "http":
            await self._request(scope, receive, send)
        elif scope["type"] == "websocket":
            await self._socket(scope, receive, send)
        else:
            await self._app(scope, receive, send)

    async def _request(self, scope: Scope, receive: Receive, send: Send) -> None:
        started = time.monotonic()
        request_id = str(uuid.uuid4())
        status = 0

        async def answer(message: Message) -> None:
            nonlocal status
            if message["type"] == "http.response.start":
                status = message["status"]
                message = {**message, "headers": [*message["headers"], (b"x-request-id", request_id.encode())]}
            await send(message)

        async def refuse(code: int, retry_after_s: int = 0) -> None:
            await error_answer(code, retry_after_s=retry_after_s)(scope, receive, answer)

        try:
            wait = self._limit.wait_for(_address(scope))
            if wait:
                await refuse(429, wait)
            else:
                async with self._place_for_a_note(scope):
                    body = await self._body_in_time(scope, receive)
                    await self._app(scope, _again(body, receive), answer)
        except ApiError as error:
            # Read to its end, but not kept. Otherwise the phone sees a broken connection and no answer.
            with suppress(_Gone, _TooLarge, _TooSlow):
                await self._body_in_time(scope, receive, keep=False)
            await error_answer(error.status, error.code)(scope, receive, answer)
        except _TooMany:
            with suppress(_Gone, _TooLarge, _TooSlow):
                await self._body_in_time(scope, receive, keep=False)
            await refuse(429, 5)
        except _Gone:
            pass
        except _TooLarge:
            await refuse(413)
        except _TooSlow:
            await refuse(408)
        except Exception as error:
            log("request_failed", level=logging.ERROR, error=error, request_id=request_id)
            if not status:
                await refuse(500)
        finally:
            log(
                "request",
                request_id=request_id,
                method=scope["method"],
                route=_route(scope),
                status=status,
                ms=round((time.monotonic() - started) * 1000),
            )

    async def _socket(self, scope: Scope, receive: Receive, send: Send) -> None:
        request_id = str(uuid.uuid4())
        if self._limit.wait_for(_address(scope)):
            await receive()
            await send({"type": "websocket.close", "code": 1013})
            log("socket_refused", request_id=request_id, code="slow_down")
            return
        try:
            await self._app(scope, receive, send)
        except Exception as error:
            # Written here and not by the web server, whose line holds the text of the error.
            log("socket_failed", level=logging.ERROR, error=error, request_id=request_id, route=_route(scope))
            await _close(send)

    @asynccontextmanager
    async def _place_for_a_note(self, scope: Scope) -> AsyncIterator[None]:
        """A voice note is large and lies in memory while it comes in. So a stranger may not send one at all, and nobody
        many at the same time (task 8.8)."""
        if scope["path"] != _NOTES or scope["method"] != "POST":
            yield
            return
        header = next((value for name, value in scope["headers"] if name == b"authorization"), b"")
        kind, _, token = header.decode("latin-1").partition(" ")
        session = self._session_of(token if kind.lower() == "bearer" else "")
        if self._sending[session] >= _NOTES_OF_ONE or self._sending.total() >= _NOTES_OF_ALL:
            raise _TooMany
        self._sending[session] += 1
        try:
            yield
        finally:
            self._sending[session] -= 1
            self._sending += Counter()

    async def _body_in_time(self, scope: Scope, receive: Receive, *, keep: bool = True) -> bytes:
        try:
            is_note = scope["path"] == _NOTES
            async with asyncio.timeout(self._settings.note_timeout_s if is_note else self._settings.body_timeout_s):
                return await self._body(scope, receive, keep)
        except TimeoutError:
            raise _TooSlow from None

    async def _body(self, scope: Scope, receive: Receive, keep: bool) -> bytes:
        """The whole body, before anything looks at it. The length in the header can be a lie, so bytes count too."""
        most = self._settings.max_note_bytes if scope["path"] == _NOTES else self._settings.max_body_bytes
        for name, value in scope["headers"]:
            if name == b"content-length" and (not value.isdigit() or int(value) > most):
                raise _TooLarge
        parts: list[bytes] = []
        size = 0
        while True:
            message = await receive()
            if message["type"] == "http.disconnect":
                raise _Gone
            part = message.get("body", b"")
            size += len(part)
            if size > most:
                raise _TooLarge
            if keep:
                parts.append(part)
            if not message.get("more_body", False):
                return b"".join(parts)


def _again(body: bytes, receive: Receive) -> Receive:
    """Gives the body that was read already, and after it what still comes."""
    given = False

    async def next_message() -> Message:
        nonlocal given
        if given:
            return await receive()
        given = True
        return {"type": "http.request", "body": body, "more_body": False}

    return next_message


async def _close(send: Send) -> None:
    try:
        await send({"type": "websocket.close", "code": 1011})
    except Exception as error:
        # It was closed already.
        log("socket_was_closed", error=error)


def _address(scope: Scope) -> str:
    client = scope.get("client")
    return one_place(client[0] if client else "")


def one_place(address: str) -> str:
    """Every home gets a whole block of IPv6 addresses (/64). So the block counts as one address."""
    try:
        found = IPv6Address(address.partition("%")[0])
    except ValueError:
        return address
    return str(found.ipv4_mapped or IPv6Network((int(found) >> 64 << 64, 64)))


def _route(scope: Scope) -> str:
    """The pattern, such as `/v1/contacts/{account_id}`. The address itself can hold anything that somebody typed."""
    path = getattr(scope.get("route"), "path", "")
    if not path:
        return "/unknown"
    # A route of a router does not know the part that was put in front of it.
    return path if path.startswith(f"{_VERSION}/") else _VERSION + path
