"""A fresh database for each test that asks for one. It is made next to the one of EDRAK_TEST_DATABASE_URL and removed
afterwards, so the data of a laptop stays as it is. Without that variable these tests are skipped, but never in CI."""

import asyncio
import io
import json
import logging
import os
import re
import uuid
from collections.abc import Awaitable, Callable, Iterator
from contextlib import contextmanager
from datetime import UTC, datetime, timedelta
from email.parser import BytesParser
from email.policy import HTTP
from pathlib import Path
from typing import Any

import jwt
import pytest
from alembic import command
from alembic.config import Config
from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.logging import set_up_logs
from edrak_server.main import create_app
from edrak_server.services.crypto import invite_hash, new_invite
from fastapi.testclient import TestClient
from httpx import Request, Response
from jsonschema import Draft202012Validator
from jsonschema.exceptions import best_match
from referencing import Registry, Resource
from sqlalchemy import make_url, text
from sqlalchemy.ext.asyncio import AsyncSession, create_async_engine
from starlette.testclient import WebSocketTestSession

SERVER = Path(__file__).resolve().parent.parent
_CONTRACTS = [json.loads(path.read_text("utf-8")) for path in (SERVER.parent / "contracts").glob("*.schema.json")]
_REGISTRY = Registry().with_resources((one["$id"], Resource.from_contents(one)) for one in _CONTRACTS)
_PHONE = next(one["$id"] for one in _CONTRACTS if "rest_exchange" in one["$defs"])
_PATHS = {
    one["properties"]["path"]["const"]
    for schema in _CONTRACTS
    for one in schema["$defs"].get("rest_exchange", {"oneOf": []})["oneOf"]
}
_EXCHANGE = Draft202012Validator({"$ref": f"{_PHONE}#/$defs/rest_exchange"}, registry=_REGISTRY)
_SENT = Draft202012Validator({"$ref": f"{_PHONE}#/$defs/phone_message"}, registry=_REGISTRY)
_RECEIVED = Draft202012Validator({"$ref": f"{_PHONE}#/$defs/server_message"}, registry=_REGISTRY)
_ERROR = Draft202012Validator({"$ref": f"{_PHONE}#/$defs/error"}, registry=_REGISTRY)
URL = os.environ.get("EDRAK_TEST_DATABASE_URL")


def _migrate(url: str, direction: str, revision: str) -> None:
    config = Config(toml_file=SERVER / "pyproject.toml")

    async def run() -> None:
        engine = create_async_engine(url)
        async with engine.begin() as connection:

            def go(plain) -> None:
                config.attributes["connection"] = plain
                getattr(command, direction)(config, revision)

            await connection.run_sync(go)
        await engine.dispose()

    asyncio.run(run())


def _admin(*statements: str) -> None:
    async def run() -> None:
        engine = create_async_engine(URL, isolation_level="AUTOCOMMIT")
        async with engine.connect() as connection:
            for statement in statements:
                await connection.execute(text(statement))
        await engine.dispose()

    asyncio.run(run())


def _address(name: str) -> str:
    return make_url(URL).set(database=name).render_as_string(hide_password=False)


def _need_database() -> None:
    if not URL:
        assert not os.environ.get("CI"), "CI must set EDRAK_TEST_DATABASE_URL"
        pytest.skip("EDRAK_TEST_DATABASE_URL is not set")


@pytest.fixture
def migrate() -> Callable[[str, str, str], None]:
    return _migrate


@pytest.fixture
def admin() -> Callable[..., None]:
    """Commands for the database server itself."""
    return _admin


@pytest.fixture
def empty_database() -> Iterator[str]:
    _need_database()
    name = f"edrak_test_{uuid.uuid4().hex}"
    _admin(f"CREATE DATABASE {name}")
    yield _address(name)
    _admin(f"DROP DATABASE {name} WITH (FORCE)")


@pytest.fixture(scope="session")
def _pattern() -> Iterator[str]:
    """Migrated once. A copy of it takes a moment, the migrations take longer."""
    _need_database()
    name = f"edrak_test_{uuid.uuid4().hex}"
    _admin(f"CREATE DATABASE {name}")
    _migrate(_address(name), "upgrade", "head")
    yield name
    _admin(f"DROP DATABASE {name} WITH (FORCE)")


@pytest.fixture
def database(_pattern: str) -> Iterator[str]:
    """The address of a database with all tables and no rows."""
    name = f"edrak_test_{uuid.uuid4().hex}"
    _admin(f"CREATE DATABASE {name} TEMPLATE {_pattern}")
    yield _address(name)
    _admin(f"DROP DATABASE {name} WITH (FORCE)")


class Live:
    """The live connection of a phone. What goes both ways is compared with the contract."""

    def __init__(self, socket: WebSocketTestSession) -> None:
        self.socket = socket
        # How far the others got. It comes at any moment, so it is kept here and read with `status`.
        self._statuses: list[dict] = []

    def send(self, message: dict) -> None:
        problem = best_match(_SENT.iter_errors(message))
        assert problem is None, problem.message
        self.socket.send_json(message)

    def next(self) -> dict:
        while (message := self._any())["type"] == "status":
            self._statuses.append(message)
        return message

    def status(self) -> tuple[str, int, int]:
        """The next one: the chat, how far it was delivered, how far it was read."""
        found = self._statuses.pop(0) if self._statuses else self._any()
        assert found["type"] == "status", found
        return found["conversation_id"], found["delivered_up_to"], found["read_up_to"]

    def no_status(self) -> None:
        assert self.ping() == {"type": "pong"}
        assert self._statuses == []

    def _any(self) -> dict:
        message = self.socket.receive_json()
        problem = best_match(_RECEIVED.iter_errors(message))
        assert problem is None, f"{message['type']}: {problem.message}"
        return message

    def ping(self) -> dict:
        self.send({"type": "ping"})
        return self.next()

    def answer(self) -> dict:
        """The next message that is not an item of the queue."""
        while (message := self.next())["type"] == "item":
            pass
        return message

    def closed(self) -> int:
        """The number with which the server closed it. Nothing else may come before."""
        end = self.socket.receive()
        assert end["type"] == "websocket.close", end
        return end["code"]


class Server:
    """The server with a database of its own, a clock that the test moves, and a mailbox in memory."""

    def __init__(self, client: TestClient) -> None:
        self.client = client
        client.event_hooks["response"].append(_fits_the_contract)
        self.tools = client.app.state.services
        self.time = datetime(2026, 12, 25, 9, 41, tzinfo=UTC)
        self.mails: list[tuple[str, str]] = []
        self.tools.now = lambda: self.time
        self.tools.mailer = self

    async def send_code(self, email: str, code: str) -> None:
        self.mails.append((email, code))

    def later(self, **time: float) -> None:
        self.time += timedelta(**time)

    def db(self, work: Callable[[AsyncSession], Awaitable[Any]]) -> Any:
        """Does something in the database, in the loop of the server."""

        async def run() -> Any:
            async with self.tools.sessions.begin() as db:
                return await work(db)

        return self.client.portal.call(run)

    def invite(self, **values: Any) -> str:
        code = new_invite()

        async def save(db: AsyncSession) -> None:
            valid = {"expires_at": self.time + timedelta(days=7)} | values
            db.add(m.Invite(code_hash=invite_hash(self.tools.settings.hash_key, code), **valid))

        self.db(save)
        return code

    def code(self, email: str) -> str:
        answer = self.client.post("/v1/auth/email/start", json={"email": email})
        assert (answer.status_code, answer.content) == (204, b"")
        return self.mails[-1][1]

    def verify(self, email: str, code: str, invite: str | None = None, device: uuid.UUID | None = None) -> Response:
        body = {"email": email, "code": code, "device": phone(device)}
        if invite is not None:
            body["invite"] = invite
        return self.client.post("/v1/auth/email/verify", json=body)

    def ask(self, me: dict, method: str, path: str, body: Any = None) -> Response:
        """A request with the access token of somebody who signed in."""
        return self.client.request(method, path, json=body, headers={"Authorization": f"Bearer {me['access']}"})

    @contextmanager
    def socket(self, path: str = "/v1/ws") -> Iterator[Live]:
        with self.client.websocket_connect(path) as one:
            yield Live(one)

    @contextmanager
    def live(self, me: dict) -> Iterator[Live]:
        """A live connection that is ready."""
        with self.socket() as phone:
            phone.send(self.hello(me))
            assert phone.next()["type"] == "ready"
            yield phone

    def hello(self, me: dict, **other: Any) -> dict:
        """The first message of the phone that this token belongs to."""
        session_id = uuid.UUID(jwt.decode(me["access"], options={"verify_signature": False})["sid"])
        session = self.db(lambda db: db.get(m.Session, session_id))
        return {
            "type": "hello",
            "token": me["access"],
            "device_id": str(session.device_id),
            "app_version": "0.1.0",
            "protocol": 1,
        } | other

    def join(self, email: str) -> dict:
        """A new account, signed in."""
        answer = self.verify(email, self.code(email), self.invite())
        assert answer.status_code == 200, answer.text
        return answer.json()

    def person(self, name: str) -> dict:
        """Somebody who has joined completely. The address is made from the name."""
        me = self.join(f"{name.lower()}@mail.example")
        yes = {"version": "2026-12", "age_ok": True, "accepted": True}
        assert self.ask(me, "POST", "/v1/me/consent", yes).status_code == 200
        assert self.ask(me, "PATCH", "/v1/me", {"display_name": name}).status_code == 200
        return me

    def sign_in(self, email: str, device: uuid.UUID | None = None) -> dict:
        answer = self.verify(email, self.code(email), device=device)
        assert answer.status_code == 200, answer.text
        return answer.json()


def _as_in_the_contract(path: str) -> str:
    """`/v1/contacts/0cb3…` is `/v1/contacts/{account_id}` there."""
    return next((one for one in _PATHS if re.fullmatch(re.sub(r"\{\w+\}", "[0-9a-f-]{36}", one), path)), path)


def _fields(request: Request, asked: bytes) -> dict:
    kind = request.headers["content-type"]
    if not kind.startswith("multipart/"):
        return json.loads(asked)
    parts = BytesParser(policy=HTTP).parsebytes(f"Content-Type: {kind}\r\n\r\n".encode() + asked).iter_parts()
    fields = {one.get_param("name", header="content-disposition"): one.get_payload(decode=True) for one in parts}
    assert fields.pop("audio")
    return {name: float(value) if name == "duration_s" else value.decode() for name, value in fields.items()}


def _fits_the_contract(answer: Response) -> None:
    """Every answer in these tests has the shape that the app expects (contracts/phone_protocol.schema.json)."""
    answer.read()
    if answer.request.url.path == "/v1/livekit":
        return  # not for phones
    # A sound is no JSON.
    is_sound = answer.headers.get("content-type") == "audio/mp4"
    body = answer.json() if answer.content and not is_sound else None
    if answer.is_success:
        asked = answer.request.read()
        body = {
            "method": answer.request.method,
            "path": _as_in_the_contract(answer.request.url.path),
            "request": _fields(answer.request, asked) if asked else None,
            "answer": body,
        }
    problem = best_match((_EXCHANGE if answer.is_success else _ERROR).iter_errors(body))
    assert problem is None, f"{answer.request.method} {answer.request.url.path}: {problem.message}"


def phone(device: uuid.UUID | None = None) -> dict:
    return {"device_id": str(device or uuid.uuid4()), "platform": "android", "app_version": "0.1.0"}


@pytest.fixture
def logs() -> Iterator[io.StringIO]:
    """The real logs of the server, in memory. The logs of the other tests come back afterwards."""
    root = logging.getLogger()
    names = [root, *(logging.getLogger(name) for name in list(logging.root.manager.loggerDict))]
    before = [(one, one.handlers[:], one.level, one.propagate, one.disabled) for one in names]
    stream = io.StringIO()
    set_up_logs(stream)
    yield stream
    for one, handlers, level, propagate, disabled in before:
        one.handlers[:], one.propagate, one.disabled = handlers, propagate, disabled
        one.setLevel(level)


@pytest.fixture
def start(database: str, tmp_path: Path) -> Callable[..., Any]:
    """Starts a server with the database of this test. After it stopped, the next one goes on with the same data."""

    @contextmanager
    def run(**settings: Any) -> Iterator[Server]:
        notes, keys = str(tmp_path / "notes"), str(tmp_path / "keys")
        many = {"requests_at_once": 10_000, "sign_ins_at_once": 10_000}
        # No test asks anybody outside.
        values = (
            {"database_url": database, "note_dir": notes, "queue_key_dir": keys, "site_age": "off"} | many | settings
        )
        with TestClient(create_app(Settings(**values))) as client:
            yield Server(client)

    return run


@pytest.fixture
def server(start: Callable[..., Any]) -> Iterator[Server]:
    """Without the engine: messages are only carried from phone to phone."""
    with start(checking="off") as one:
        yield one


@pytest.fixture
def checking_server(start: Callable[..., Any]) -> Iterator[Server]:
    """The whole server. Everybody also gets decisions."""
    with start() as one:
        yield one
