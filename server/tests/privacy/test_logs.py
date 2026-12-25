"""Task 4.1: private values are sent everywhere, and nothing of them is found in the logs or in an answer."""

import io
import json
import logging
import os
import re
import socket
import subprocess
import sys
import time
import urllib.parse
import uuid

import httpx
import pytest
from edrak_server.config import Settings
from edrak_server.logging import log, set_up_logs
from edrak_server.main import create_app
from fastapi import WebSocket
from fastapi.testclient import TestClient
from pydantic import BaseModel
from sqlalchemy.exc import StatementError
from websockets.sync.client import connect

# All made up. Each is one piece, so that a search finds it also inside another text.
PRIVATE = {
    "message": "transfer-the-money-to-Karim-tonight",
    "arabic": "ابعتلي-الكود",
    "email": "nour.hassan@mail.example",
    "code": "551802",
    "card": "4111111111111111",
    # In pieces, so that the secret scan does not take it for a real one.
    "token": ".".join(["eyJhbGciOiJI", "c2VjcmV0", "c2lnbmF0"]),
    "password": "Blue-Falcon-77",
}


def found_in(text: str) -> list[str]:
    """Also when the value was written in another way: for an address, for JSON, or in small letters."""
    text = text.lower()
    return [
        name
        for name, value in PRIVATE.items()
        for form in {value, urllib.parse.quote(value, safe=""), json.dumps(value)[1:-1]}
        if form.lower() in text
    ]


@pytest.fixture
def logs():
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


class Everything(BaseModel, extra="forbid"):
    number: int


def app_that_breaks():
    app = create_app(Settings(max_body_bytes=2000))

    @app.post("/v1/check/{name}")
    async def check(name: str, body: Everything) -> dict:
        return {}

    @app.post("/v1/break")
    async def breaks(body: dict) -> None:
        try:
            raise ValueError(f"cannot read {body}")
        except ValueError as error:
            raise StatementError("wrong", "INSERT INTO t VALUES (:v)", body, error) from error

    @app.websocket("/v1/socket")
    async def talk(socket: WebSocket) -> None:
        await socket.accept()
        raise RuntimeError(await socket.receive_text())

    return app


def send_everywhere(phone, value: str) -> list[str]:
    """Into every place that a request has. Gives back everything that the server answered."""
    quoted = urllib.parse.quote(value, safe="")
    headers = {"Authorization": f"Bearer {quoted}", "Cookie": f"a={quoted}", "User-Agent": quoted, f"X-{quoted}": "1"}
    if not value.isascii() or "@" in value:
        headers.pop(f"X-{quoted}")
    answers = [
        phone.get(f"/v1/health?email={quoted}", headers=headers),
        phone.get(f"/v1/{quoted}", headers=headers),
        phone.request("PATCH", f"/v1/health/{quoted}", headers=headers),
        phone.post(f"/v1/check/{quoted}", json={"number": value, value: value}, headers=headers),
        phone.post(f"/v1/check/{quoted}", content=f'{{"number": {value}', headers=headers),
        phone.post("/v1/check/a", content=value.encode() * 1000, headers=headers),
        phone.post("/v1/break", json={"text": value, value: 1}, headers=headers),
        phone.post("/v1/check/a", files={"file": (value, value.encode(), "text/plain")}, headers=headers),
    ]
    return [f"{one.status_code} {one.headers} {one.text}" for one in answers]


def test_the_search_finds_every_value():
    """Without this, a search that finds nothing would prove nothing."""
    for name, value in PRIVATE.items():
        for text in (value, urllib.parse.quote(value), json.dumps({"a": value}), value.upper()):
            assert found_in(f"before {text} after") == [name] * len(found_in(f"before {text} after"))
            assert found_in(f"before {text} after")


def test_nothing_private_is_logged_or_answered(logs):
    phone = TestClient(app_that_breaks())
    answers = [text for value in PRIVATE.values() for text in send_everywhere(phone, value)]
    for value in PRIVATE.values():
        with pytest.raises(Exception) as closed, phone.websocket_connect(f"/v1/socket?token={value}") as socket:
            socket.send_text(value)
            socket.receive_text()
        answers.append(repr(closed.value))
    written = logs.getvalue()
    assert found_in(written) == []
    assert found_in("\n".join(answers)) == []

    # The logs are still of use: every request has a line, and an error says what and where.
    lines = [json.loads(line) for line in written.splitlines()]
    requests = [line for line in lines if line.get("event") == "request"]
    assert len(requests) == 8 * len(PRIVATE)
    assert {line["status"] for line in requests} == {200, 404, 413, 422, 500}
    assert {line["route"] for line in requests} == {"/v1/health", "/v1/check/{name}", "/v1/break", "/unknown"}
    failed = [line for line in lines if line.get("event") == "request_failed"]
    assert {line["error"] for line in failed} == {"StatementError"}
    assert all("breaks" in line["where"][-1] for line in failed)
    assert {line["request_id"] for line in failed} < {line["request_id"] for line in requests}
    assert [line["error"] for line in lines if line.get("event") == "socket_failed"] == ["RuntimeError"] * len(PRIVATE)


def test_a_field_takes_only_what_it_is_for(logs):
    known = str(uuid.uuid4())
    for value in PRIVATE.values():
        log("test", account_id=value, code=value, route=f"/v1/{value}", status=value, text=value, method=value)
        log(value)
        logging.getLogger("some.package").error("cannot send %s", value)
        logging.getLogger("uvicorn.error").info(value)
        logging.getLogger("uvicorn.access").info(value)
    assert found_in(logs.getvalue()) == []
    log("test", account_id=known, status=204, route="/v1/contacts/{account_id}")
    line = json.loads(logs.getvalue().splitlines()[-1])
    assert (line["account_id"], line["status"], line["route"]) == (known, 204, "/v1/contacts/{account_id}")


def test_nothing_private_in_the_output_of_the_running_server(tmp_path):
    """The same with the command of the README, because the web server writes lines of its own."""
    with socket.socket() as free:
        free.bind(("127.0.0.1", 0))
        port = free.getsockname()[1]
    command = [sys.executable, "-m", "uvicorn", "edrak_server.main:app", "--port", str(port)]
    output = tmp_path / "output.txt"
    with output.open("wb") as file:
        server = subprocess.Popen(command, stdout=file, stderr=subprocess.STDOUT, env={**os.environ, "PYTHONUTF8": "1"})  # noqa: S603
    try:
        with httpx.Client(base_url=f"http://127.0.0.1:{port}") as phone:
            for _ in range(100):
                try:
                    phone.get("/v1/health")
                    break
                except httpx.ConnectError:
                    time.sleep(0.1)
            answers = [text for value in PRIVATE.values() for text in send_everywhere(phone, value)]
        for value in PRIVATE.values():
            address = f"ws://127.0.0.1:{port}/v1/ws/{urllib.parse.quote(value)}?token={urllib.parse.quote(value)}"
            with pytest.raises(Exception), connect(address):  # noqa: B017
                pass
        # Not even HTTP.
        for value in PRIVATE.values():
            with socket.create_connection(("127.0.0.1", port)) as raw:
                raw.sendall(value.encode() + b"\r\n\r\n")
                answers.append(raw.recv(1000).decode(errors="replace"))
    finally:
        server.terminate()
        server.wait(timeout=10)
    written = output.read_text(encoding="utf-8")
    assert found_in(written) == []
    assert found_in("\n".join(answers)) == []
    assert re.search(r'"event": "request"', written)
