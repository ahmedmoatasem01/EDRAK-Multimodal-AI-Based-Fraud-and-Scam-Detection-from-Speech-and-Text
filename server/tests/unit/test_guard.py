import asyncio
import time
import uuid

import jwt
import pytest
from edrak_server.config import Settings
from edrak_server.errors import ApiError
from edrak_server.guard import Guard, RateLimit, one_place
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
    me = {"authorization": f"Bearer {token()}"}
    assert error(phone.post("/v1/notes", content=b"a" * 201, headers=me)) == (413, "too_large", 0)


def token(session: uuid.UUID | None = None) -> str:
    """Of a session that the database does not have to know: the guard does not ask there."""
    settings = Settings()
    claims = {"sid": str(session or uuid.uuid4()), "use": "access", "exp": time.time() + 60}
    return jwt.encode(claims, settings.token_key, "HS256")


@pytest.mark.parametrize("header", ["", "Bearer x", f"Basic {token()}", f"Bearer {token()}x"])
def test_the_voice_note_of_a_stranger_is_not_kept(header):
    """Task 8.8: 6 MB from anybody, 400 at the same time, would fill the memory."""
    kept = []

    guard_body = Guard._body

    async def watched(self, scope, receive, keep):
        body = await guard_body(self, scope, receive, keep)
        kept.append((keep, len(body)))
        return body

    headers = [(b"authorization", header.encode())]
    scope = {"type": "http", "method": "POST", "path": "/v1/notes", "headers": headers}
    parts = [dict(type="http.request", body=b"a" * 1000, more_body=n < 9) for n in range(10)]
    with pytest.MonkeyPatch.context() as patch:
        patch.setattr(Guard, "_body", watched)
        assert asyncio.run(_ask(scope, parts))[0]["status"] == 401
    # To its end, so that the phone hears the answer, and nothing of it stays.
    assert (parts, kept) == ([], [(False, 0)])


def test_nobody_sends_many_voice_notes_at_once():
    async def go() -> None:
        sam, mona = uuid.uuid4(), uuid.uuid4()
        waiting, open_now = asyncio.Event(), []

        async def app(scope, receive, send):
            open_now.append(scope)
            await waiting.wait()
            await send({"type": "http.response.start", "status": 200, "headers": []})
            await send({"type": "http.response.body", "body": b""})

        guard = Guard(app, Settings(), uuid.UUID)

        async def note(who: uuid.UUID) -> int:
            answers = []

            async def receive():
                return {"type": "http.request", "body": b"a", "more_body": False}

            async def send(message):
                answers.append(message)

            headers = [(b"authorization", f"Bearer {who}".encode())]
            await guard({"type": "http", "method": "POST", "path": "/v1/notes", "headers": headers}, receive, send)
            return answers[0]["status"]

        first = [asyncio.create_task(note(sam)) for _ in range(5)]
        other = asyncio.create_task(note(mona))
        while len(open_now) < 4:
            await asyncio.sleep(0)
        waiting.set()
        assert sorted(await asyncio.gather(*first)) == [200, 200, 200, 429, 429]
        assert await other == 200
        # And then again.
        assert await note(sam) == 200
        assert not guard._sending

    asyncio.run(go())


def test_a_block_of_new_addresses_counts_as_one():
    assert one_place("2001:db8:1:2::1") == one_place("2001:db8:1:2:ffff:1:2:3") != one_place("2001:db8:1:3::1")
    assert one_place("::ffff:192.0.2.7") == one_place("192.0.2.7") == "192.0.2.7"
    assert one_place("testclient") == "testclient"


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

    def nobody(_: str) -> uuid.UUID:
        raise ApiError(401, "signed_out")

    await Guard(app, Settings(**settings), nobody)(scope, receive, send)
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
