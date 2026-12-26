"""Signing in with Google (task 4.5). The keys are made here, so Google is never asked."""

import json
import time
import uuid

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.services.google import Google
from sqlalchemy import select

NOUR = "nour@mail.example"
CLIENT = "123-web.apps.googleusercontent.com"
KEY, OTHER_KEY = (rsa.generate_private_key(public_exponent=65537, key_size=2048) for _ in range(2))


class Keys(jwt.PyJWKClient):
    """Google's list of keys, without the internet."""

    def __init__(self) -> None:
        super().__init__("https://keys.example")

    def fetch_data(self) -> dict:
        public = json.loads(jwt.algorithms.RSAAlgorithm.to_jwk(KEY.public_key()))
        return {"keys": [public | {"kid": "1", "use": "sig", "alg": "RS256"}]}


@pytest.fixture
def google(server):
    server.tools.google = Google(Settings(google_client_id=CLIENT), Keys())

    def proof(key=KEY, kid: str = "1", method: str = "RS256", **changes) -> str:
        now = int(server.time.timestamp())
        claims = {
            "iss": "https://accounts.google.com",
            "aud": CLIENT,
            "azp": "123-android.apps.googleusercontent.com",
            "sub": "1001",
            "email": NOUR,
            "email_verified": True,
            "iat": now,
            "exp": now + 3600,
        } | changes
        return jwt.encode({k: v for k, v in claims.items() if v is not None}, key, method, headers={"kid": kid})

    return proof


def sign_in(server, token: str, invite: str | None = None):
    device = {"device_id": str(uuid.uuid4()), "platform": "android", "app_version": "0.1.0"}
    body = {"id_token": token, "device": device} | ({"invite": invite} if invite else {})
    return server.client.post("/v1/auth/google", json=body)


def error(answer) -> tuple[int, str]:
    return answer.status_code, answer.json()["error"]["code"]


def test_google_and_a_code_give_the_same_account(server, google):
    by_code = server.join(NOUR)
    by_google = sign_in(server, google()).json()
    assert (by_google["account_id"], by_google["is_new"]) == (by_code["account_id"], False)
    assert server.sign_in(NOUR)["account_id"] == by_code["account_id"]


def test_the_other_way_round(server, google):
    by_google = sign_in(server, google(email="Nour@Mail.Example"), server.invite()).json()
    assert by_google["is_new"] is True
    assert server.sign_in(NOUR)["account_id"] == by_google["account_id"]


def test_a_new_account_needs_an_invite_here_too(server, google):
    token = google()
    assert error(sign_in(server, token)) == (403, "invite_needed")
    assert error(sign_in(server, token, "WRONG")) == (403, "invite_wrong")
    assert sign_in(server, token, server.invite()).status_code == 200


def test_a_new_address_at_google_is_still_the_same_person(server, google):
    first = sign_in(server, google(), server.invite()).json()
    moved = sign_in(server, google(email="nour.new@mail.example")).json()
    assert moved["account_id"] == first["account_id"]
    # The account keeps the address by which people find it.
    assert server.sign_in(NOUR)["account_id"] == first["account_id"]


def test_the_address_decides_when_both_are_known(server, google):
    nour = sign_in(server, google(), server.invite()).json()
    mona = server.join("mona@mail.example")
    assert sign_in(server, google(email="mona@mail.example")).json()["account_id"] == mona["account_id"]
    assert sign_in(server, google(sub="2002")).json()["account_id"] == nour["account_id"]

    async def subjects(db) -> dict:
        return dict((await db.execute(select(m.AccountRow.email, m.AccountRow.google_sub))).all())

    assert server.db(subjects) == {NOUR: "2002", "mona@mail.example": "1001"}


@pytest.mark.parametrize(
    "changes",
    [
        {"aud": "another-app.apps.googleusercontent.com"},
        {"aud": None},
        {"iss": "https://accounts.example"},
        {"exp": 1_000_000_000},
        {"exp": None},
        {"iat": 4_000_000_000, "exp": 4_000_003_600},
        {"sub": None},
        {"email_verified": False},
        {"email_verified": None},
        {"email_verified": "true"},
        {"email": None},
        {"email": "not an address"},
        {"key": OTHER_KEY},
        {"kid": "2"},
        {"key": "a-key-of-at-least-thirty-two-letters", "method": "HS256"},
    ],
    ids=str,
)
def test_a_wrong_proof(server, google, changes):
    server.join(NOUR)
    status, code = error(sign_in(server, google(**changes)))
    assert status in (401, 403)
    assert code == "google_wrong"


@pytest.mark.parametrize("token", ["abc", "a.b.c", "é.é.é"])
def test_what_is_no_proof_at_all(server, google, token):
    assert error(sign_in(server, token)) == (401, "google_wrong")


def test_without_the_ids_of_the_team_it_is_off(server):
    assert error(sign_in(server, "abc")) == (403, "google_off")


def test_when_google_does_not_answer(server, google, logs):
    server.tools.google = Google(Settings(google_client_id=CLIENT), jwt.PyJWKClient("http://127.0.0.1:1/", timeout=1))
    started = time.monotonic()
    assert error(sign_in(server, google())) == (503, "server_error")
    assert time.monotonic() - started < 5
    assert "google_keys_failed" in logs.getvalue()
    assert NOUR not in logs.getvalue()


def test_a_closed_account_does_not_come_back(server, google):
    account_id = uuid.UUID(server.join(NOUR)["account_id"])

    async def close(db) -> None:
        (await db.get(m.AccountRow, account_id)).status = "suspended"

    server.db(close)
    assert error(sign_in(server, google())) == (403, "suspended")
