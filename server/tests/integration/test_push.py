"""Task 5.7: what wakes a phone that is not connected. Google and Apple are played by small servers in this file."""

import hashlib
import json
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, HTTPServer
from types import SimpleNamespace

import httpx
import jwt
import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec, rsa
from edrak_server.config import Settings, SettingsError, load_settings
from edrak_server.db import models as m
from edrak_server.services.push import AddressGone, Busy, Push
from edrak_server.services.push_apns import Apple, AppleRefused
from edrak_server.services.push_fcm import Firebase
from firebase_admin.messaging import _MessagingService
from sqlalchemy import select

CHAT = uuid.UUID("a01513fb-f2fc-5953-9ddd-bfab590a5dce")
PUSH = Push("New message", "message", CHAT)


def pem(key) -> str:
    kind = serialization.PrivateFormat.PKCS8
    return key.private_bytes(serialization.Encoding.PEM, kind, serialization.NoEncryption()).decode()


# --- When there is a push ---


class Post:
    """Instead of Google or Apple: remembers what it should send."""

    def __init__(self) -> None:
        self.sent: list[tuple[str, Push]] = []
        self.problems: list[Exception] = []

    async def send(self, address: str, push: Push) -> None:
        if self.problems:
            raise self.problems.pop(0)
        self.sent.append((address, push))

    async def close(self) -> None:
        pass


@pytest.fixture
def two(server) -> SimpleNamespace:
    nour, mona = server.person("Nour"), server.person("Mona")
    chat = server.ask(nour, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()
    post = Post()
    server.tools.pushes.senders["android"] = post
    server.tools.pushes._after_s = 0.4
    address(server, mona, "mona-phone")
    return SimpleNamespace(nour=nour, mona=mona, chat=chat["conversation_id"], post=post)


def address(server, me: dict, token: str | None) -> None:
    body = {"push_token": token, "voip_token": None, "full_screen_ok": True}
    assert server.ask(me, "PUT", "/v1/me/device", body).status_code == 204


def write(server, two, count: int = 1) -> None:
    with server.live(two.nour) as phone:
        for _ in range(count):
            message = {"client_id": str(uuid.uuid4()), "conversation_id": two.chat, "text": "call me"}
            phone.send({"type": "message.send"} | message)
            assert phone.answer()["type"] == "accepted"


def settled(server) -> None:
    """Every push that is on its way has gone."""
    for _ in range(200):
        if not server.tools.pushes._running:
            return
        time.sleep(0.02)
    raise AssertionError("still running")


def forget_the_quiet_time(server) -> None:
    server.tools.pushes._last.clear()


def test_a_closed_app_gets_one_line_and_ids(server, two):
    write(server, two)
    settled(server)
    [(to, push)] = two.post.sent
    assert (to, push) == ("mona-phone", Push("New message", "message", uuid.UUID(two.chat)))
    assert push.ids() == {"type": "message", "conversation_id": two.chat}


def test_an_open_app_gets_none(server, two):
    with server.live(two.mona) as phone:
        write(server, two)
        item = phone.next()
        phone.send({"type": "ack", "item_ids": [item["item_id"]]})
        assert phone.ping() == {"type": "pong"}
        settled(server)
    assert two.post.sent == []


def test_a_connection_that_says_nothing_gets_it_a_little_later(server, two):
    with server.live(two.mona) as phone:
        write(server, two)
        assert phone.next()["type"] == "item"
        # It has not said that it saved the message. Perhaps nobody is there any more.
        assert two.post.sent == []
        settled(server)
        assert len(two.post.sent) == 1


def test_many_messages_are_one_sound(server, two):
    write(server, two, 20)
    settled(server)
    assert len(two.post.sent) == 1
    # The person looked. The next one makes a sound again.
    with server.live(two.mona) as phone:
        for _ in range(20):
            phone.next()
    write(server, two)
    settled(server)
    assert len(two.post.sent) == 2


def test_no_push_for_somebody_who_is_out(server, two):
    write(server, two)
    settled(server)
    two.post.sent.clear()

    server.ask(two.mona, "PUT", f"/v1/blocks/{two.nour['account_id']}", {})
    forget_the_quiet_time(server)
    write(server, two)
    settled(server)
    server.ask(two.mona, "DELETE", f"/v1/blocks/{two.nour['account_id']}")

    # Signed in on another phone, which has no address yet.
    server.sign_in("mona@mail.example")
    forget_the_quiet_time(server)
    write(server, two)
    settled(server)
    assert two.post.sent == []


def test_an_address_that_is_gone_is_forgotten(server, two):
    two.post.problems = [AddressGone()]
    write(server, two)
    settled(server)

    async def addresses(db):
        return list(await db.scalars(select(m.Device.push_token).where(m.Device.push_token.is_not(None))))

    assert server.db(addresses) == []


def test_it_is_tried_again_when_they_are_busy(server, two, logs, monkeypatch):
    monkeypatch.setattr("edrak_server.services.push._AGAIN_AFTER_S", (0, 0))
    two.post.problems = [Busy(), Busy()]
    write(server, two)
    settled(server)
    assert len(two.post.sent) == 1
    # And given up at the third time. The message itself is not lost.
    forget_the_quiet_time(server)
    two.post.problems = [Busy(), Busy(), Busy()]
    write(server, two)
    settled(server)
    assert len(two.post.sent) == 1
    assert '"push_failed"' in logs.getvalue()
    assert "mona-phone" not in logs.getvalue()


def test_a_voice_note_wakes_the_phone_too(server, two):
    audio = b"\0\0\0\x18ftypM4A " + bytes(100)
    sha256 = hashlib.sha256(audio).hexdigest()
    fields = {"client_id": str(uuid.uuid4()), "conversation_id": two.chat, "duration_s": "2", "sha256": sha256}
    token = {"Authorization": f"Bearer {two.nour['access']}"}
    answer = server.client.post("/v1/notes", data=fields, files={"audio": audio}, headers=token)
    assert answer.status_code == 200
    settled(server)
    assert len(two.post.sent) == 1


# --- Google ---


class _Google(BaseHTTPRequestHandler):
    asked: list[tuple[str, dict]]
    answers: list[tuple[int, dict]]

    def do_POST(self) -> None:
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if self.path == "/token":
            return self._say(200, {"access_token": "of-the-server", "expires_in": 3600, "token_type": "Bearer"})
        assert self.headers["Authorization"] == "Bearer of-the-server"
        self.asked.append((self.path, json.loads(body)))
        return self._say(*(self.answers.pop(0) if self.answers else (200, {"name": "projects/x/messages/1"})))

    def _say(self, status: int, body: dict) -> None:
        text = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(text)))
        self.end_headers()
        self.wfile.write(text)

    def log_message(self, *_) -> None:
        pass


@pytest.fixture
def google(tmp_path, monkeypatch):
    handler = type("Handler", (_Google,), {"asked": [], "answers": []})
    web = HTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=web.serve_forever, daemon=True).start()
    address = f"http://127.0.0.1:{web.server_port}"
    monkeypatch.setattr(_MessagingService, "FCM_URL", address + "/v1/projects/{0}/messages:send")
    file = tmp_path / "made-up.json"
    account = {
        "type": "service_account",
        "project_id": "edrak-test",
        "private_key_id": "1",
        "private_key": pem(rsa.generate_private_key(65537, 2048)),
        "client_email": "push@edrak-test.example",
        "token_uri": f"{address}/token",
    }
    file.write_text(json.dumps(account), "utf-8")
    yield SimpleNamespace(file=str(file), handler=handler)
    web.shutdown()
    web.server_close()


def problem(status: int, code: str, name: str) -> tuple[int, dict]:
    kind = "type.googleapis.com/google.firebase.fcm.v1.FcmError"
    return status, {"error": {"status": name, "message": "x", "details": [{"@type": kind, "errorCode": code}]}}


@pytest.mark.anyio
async def test_what_google_gets(google):
    sender = Firebase(google.file)
    await sender.send("the-address", PUSH)
    [(path, body)] = google.handler.asked
    assert path == "/v1/projects/edrak-test/messages:send"
    assert body["message"] == {
        "fid": "the-address",
        "data": {"type": "message", "conversation_id": str(CHAT)},
        "notification": {"title": "New message"},
        "android": {"priority": "high", "notification": {"tag": str(CHAT), "channel_id": "messages"}},
    }
    # A call has no line, so that the app itself shows it. After 45 seconds nobody rings any more.
    ring = Push("EDRAK call", "call", CHAT, CHAT, "the-token")
    await sender.send("the-address", ring)
    assert google.handler.asked.pop()[1]["message"] == {
        "fid": "the-address",
        "data": {"type": "call", "conversation_id": str(CHAT), "call_id": str(CHAT), "ring_token": "the-token"},
        "android": {"priority": "high", "ttl": "45s"},
    }
    assert "the-token" not in repr(ring)
    google.handler.answers += [
        problem(404, "UNREGISTERED", "NOT_FOUND"),
        problem(403, "SENDER_ID_MISMATCH", "PERMISSION_DENIED"),
        problem(429, "QUOTA_EXCEEDED", "RESOURCE_EXHAUSTED"),
    ]
    for expected in (AddressGone, AddressGone, Busy):
        with pytest.raises(expected):
            await sender.send("the-address", PUSH)
    await sender.close()


# --- Apple ---


@pytest.fixture
def apple(tmp_path):
    key = ec.generate_private_key(ec.SECP256R1())
    file = tmp_path / "made-up.txt"
    file.write_text(pem(key), "ascii")
    settings = Settings(
        apns_key_file=str(file), apns_key_id="KEY", apns_team_id="TEAM", apns_url="https://apple.example"
    )
    asked: list[httpx.Request] = []
    answers: list[httpx.Response | Exception] = []

    def answer(request: httpx.Request) -> httpx.Response:
        asked.append(request)
        one = answers.pop(0) if answers else httpx.Response(200)
        if isinstance(one, Exception):
            raise one
        return one

    sender = Apple(settings, httpx.MockTransport(answer))
    return SimpleNamespace(sender=sender, asked=asked, answers=answers, key=key.public_key(), file=str(file))


@pytest.mark.anyio
async def test_what_apple_gets(apple, logs):
    await apple.sender.send("the-address", PUSH)
    [request] = apple.asked
    assert str(request.url) == "https://apple.example/3/device/the-address"
    assert json.loads(request.content) == {
        "aps": {"alert": {"title": "New message"}, "sound": "default"},
        "type": "message",
        "conversation_id": str(CHAT),
    }
    assert request.headers["apns-topic"] == "com.edrakteam.edrak"
    assert request.headers["apns-push-type"] == "alert"
    assert request.headers["apns-collapse-id"] == str(CHAT)
    proof = request.headers["authorization"].removeprefix("bearer ")
    assert jwt.get_unverified_header(proof) == {"alg": "ES256", "kid": "KEY", "typ": "JWT"}
    claims = jwt.decode(proof, apple.key, algorithms=["ES256"])
    assert claims["iss"] == "TEAM"
    assert abs(claims["iat"] - time.time()) < 5
    # The same proof again: Apple refuses a new one for every push.
    await apple.sender.send("the-address", PUSH)
    assert apple.asked[1].headers["authorization"] == request.headers["authorization"]
    # The address stands in the line that the web package writes.
    assert "the-address" not in logs.getvalue()
    await apple.sender.close()


@pytest.mark.anyio
async def test_a_call_for_an_iphone(apple, logs):
    call = Push("EDRAK call", "call", CHAT, uuid.UUID(int=7), "the-ring-token")
    await apple.sender.send("the-address", call)
    [request] = apple.asked
    # No name and no text: the phone knows who it is.
    assert json.loads(request.content) == {
        "aps": {},
        "type": "call",
        "conversation_id": str(CHAT),
        "call_id": str(uuid.UUID(int=7)),
        "ring_token": "the-ring-token",
    }
    assert request.headers["apns-topic"] == "com.edrakteam.edrak.voip"
    assert request.headers["apns-push-type"] == "voip"
    # Apple keeps it for nobody: a phone that was off must not ring later.
    assert request.headers["apns-expiration"] == "0"
    assert "apns-collapse-id" not in request.headers
    assert "the-address" not in logs.getvalue()
    assert "the-ring-token" not in logs.getvalue()
    await apple.sender.close()


@pytest.mark.anyio
async def test_what_apple_answers(apple):
    cases = [
        (httpx.Response(410, json={"reason": "Unregistered"}), AddressGone),
        (httpx.Response(400, json={"reason": "BadDeviceToken"}), AddressGone),
        (httpx.Response(429, json={"reason": "TooManyRequests"}), Busy),
        (httpx.Response(503, text="<html>"), Busy),
        (httpx.ConnectError("no route"), Busy),
        (httpx.Response(403, json={"reason": "InvalidProviderToken"}), AppleRefused),
        (httpx.Response(403, json={"reason": "ExpiredProviderToken"}), Busy),
    ]
    for answer, expected in cases:
        apple.answers.append(answer)
        with pytest.raises(expected):
            await apple.sender.send("the-address", PUSH)
    # After the last one it makes a new proof.
    assert apple.sender._token == ""
    await apple.sender.close()


def test_the_settings(apple):
    for wrong in (
        {"EDRAK_FIREBASE_FILE": "/nowhere/file.json"},
        {"EDRAK_APNS_KEY_FILE": "/nowhere/key.txt"},
        {"EDRAK_APNS_KEY_FILE": apple.file},
    ):
        with pytest.raises(SettingsError) as error:
            load_settings(wrong)
        assert "/nowhere" not in str(error.value)
    whole = {"EDRAK_APNS_KEY_FILE": apple.file, "EDRAK_APNS_KEY_ID": "K", "EDRAK_APNS_TEAM_ID": "T"}
    assert load_settings(whole).apns_team_id == "T"
