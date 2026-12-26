import asyncio
import uuid

import pytest
from edrak_server.config import Settings
from edrak_server.errors import ApiError
from edrak_server.guard import Guard, RateLimit
from edrak_server.main import create_app
from fastapi import Request
from fastapi.testclient import TestClient
from pydantic import BaseModel


class Clock:
    now = 0.0

    def __call__(self) -> float:
        return self.now


class Body(BaseModel):
    number: int


def client(**settings) -> TestClient:
    app = create_app(Settings(**settings))

    @app.post("/v1/size")
    async def size(request: Request) -> dict:
        return {"size": len(await request.body())}

    @app.post("/v1/notes")
    async def notes(request: Request) -> dict:
        return {"size": len(await request.body())}

    @app.post("/v1/number")
    async def number(body: Body) -> dict:
        return {"number": body.number}

    @app.get("/v1/ours")
    async def ours() -> None:
        raise ApiError(400, "code_wrong", retry_after_s=7)

    @app.get("/v1/broken")
    async def broken() -> None:
        raise TimeoutError("the database is slow")

    return TestClient(app)


def error(answer) -> tuple:
    body = answer.json()
    assert set(body) == {"error"}
    assert set(body["error"]) == {"code", "retry_after_s"}
    return answer.status_code, body["error"]["code"], body["error"]["retry_after_s"]


def test_every_error_has_the_one_shape():
    phone = client()
    assert error(phone.get("/v1/ours")) == (400, "code_wrong", 7)
    assert phone.get("/v1/ours").headers["retry-after"] == "7"
    assert error(phone.get("/v1/nothing")) == (404, "not_found", 0)
    assert error(phone.delete("/v1/health")) == (405, "bad_request", 0)
    assert error(phone.post("/v1/number", json={"number": "x"})) == (422, "bad_request", 0)
    assert error(phone.post("/v1/number", content=b"{")) == (422, "bad_request", 0)
    assert error(phone.get("/v1/broken")) == (500, "server_error", 0)


def test_every_answer_has_an_id_for_the_logs():
    phone = client()
    ids = [phone.get(path).headers["x-request-id"] for path in ("/v1/health", "/v1/nothing", "/v1/broken")]
    assert len({uuid.UUID(one) for one in ids}) == 3


def test_a_request_can_be_too_large():
    phone = client(max_body_bytes=100, max_note_bytes=200)
    assert phone.post("/v1/size", content=b"a" * 100).json() == {"size": 100}
    assert error(phone.post("/v1/size", content=b"a" * 101)) == (413, "too_large", 0)
    # Only a voice note may be larger.
    assert phone.post("/v1/notes", content=b"a" * 200).json() == {"size": 200}
    assert error(phone.post("/v1/notes", content=b"a" * 201)) == (413, "too_large", 0)


def test_a_request_without_a_length_counts_too():
    phone = client(max_body_bytes=100)
    assert phone.post("/v1/size", content=iter([b"a" * 60, b"a" * 40])).json() == {"size": 100}
    assert error(phone.post("/v1/size", content=iter([b"a" * 60, b"a" * 41]))) == (413, "too_large", 0)


@pytest.mark.parametrize("length", [b"-1", b"many", b"9" * 30])
def test_a_wrong_length_is_refused(length):
    scope = {"type": "http", "method": "POST", "path": "/v1/size", "headers": [(b"content-length", length)]}
    assert asyncio.run(_ask(scope, []))[0]["status"] == 413


def test_a_phone_that_sends_too_slowly_gets_an_answer():
    scope = {"type": "http", "method": "POST", "path": "/v1/size", "headers": []}
    assert asyncio.run(_ask(scope, [], body_timeout_s=0.05))[0]["status"] == 408


def test_a_phone_that_goes_away_while_it_sends_gets_none():
    scope = {"type": "http", "method": "POST", "path": "/v1/size", "headers": []}
    sent = [{"type": "http.request", "body": b"a", "more_body": True}, {"type": "http.disconnect"}]
    assert asyncio.run(_ask(scope, sent)) == []


async def _ask(scope, messages, **settings) -> list:
    """A request by hand, for what a normal client never does. After [messages] nothing comes any more."""
    answers = []

    async def receive():
        if messages:
            return messages.pop(0)
        await asyncio.sleep(5)

    async def send(message):
        answers.append(message)

    async def app(*_):
        raise AssertionError("the request must not get through")

    await Guard(app, Settings(**settings))(scope, receive, send)
    return answers


def test_too_many_requests_are_told_when_to_come_back():
    phone = client(requests_at_once=3, requests_per_minute=6)
    assert [phone.get("/v1/health").status_code for _ in range(3)] == [200] * 3
    status, code, wait = error(phone.get("/v1/health"))
    assert (status, code) == (429, "slow_down")
    assert 9 <= wait <= 11


def test_the_limit_fills_up_again():
    clock = Clock()
    limit = RateLimit(per_minute=60, at_once=2, clock=clock)
    assert [limit.wait_for("a") for _ in range(3)] == [0, 0, 1]
    assert limit.wait_for("b") == 0
    clock.now = 1
    assert [limit.wait_for("a") for _ in range(2)] == [0, 1]
    clock.now = 100
    assert [limit.wait_for("a") for _ in range(3)] == [0, 0, 1]


def test_whoever_comes_back_when_told_gets_through():
    for per_minute in (1, 7, 60, 600):
        clock = Clock()
        limit = RateLimit(per_minute=per_minute, at_once=1, clock=clock)
        for _ in range(20):
            clock.now += 0.37
            wait = limit.wait_for("a")
            clock.now += wait
            if wait:
                assert limit.wait_for("a") == 0


def test_the_limit_forgets_who_is_gone():
    clock = Clock()
    limit = RateLimit(per_minute=60, at_once=10, clock=clock)
    for number in range(1000):
        limit.wait_for(str(number))
    clock.now = 11
    limit.wait_for("new")
    assert len(limit) == 1
