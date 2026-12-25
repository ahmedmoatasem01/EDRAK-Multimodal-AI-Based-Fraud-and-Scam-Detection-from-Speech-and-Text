"""Tokens as in rule R1 (task 4.4)."""

import json
import uuid
from base64 import urlsafe_b64decode, urlsafe_b64encode
from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta

import jwt
import pytest
from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.errors import ApiError
from sqlalchemy import select

NOUR = "nour@mail.example"


def renew(server, token: str):
    return server.client.post("/v1/auth/refresh", json={"refresh": token})


def new_tokens(server, token: str) -> dict:
    answer = renew(server, token)
    assert answer.status_code == 200, answer.text
    return answer.json()


def refused(server, token: str) -> str:
    answer = renew(server, token)
    assert answer.status_code == 401, answer.text
    return answer.json()["error"]["code"]


def who(server, access: str) -> str:
    """The account of an access token, or the reason why there is none."""

    async def ask() -> str:
        try:
            return str((await server.tools.tokens.who(access, server.time)).account_id)
        except ApiError as error:
            assert error.status == 401
            return error.code

    return server.client.portal.call(ask)


def close(server, account_id: str, status: str) -> None:
    async def change(db) -> None:
        (await db.get(m.AccountRow, uuid.UUID(account_id))).status = status

    server.db(change)


def test_an_access_token_lives_fifteen_minutes(server):
    me = server.join(NOUR)
    server.later(minutes=14, seconds=59)
    assert who(server, me["access"]) == me["account_id"]
    server.later(seconds=1)
    assert who(server, me["access"]) == "signed_out"
    assert who(server, new_tokens(server, me["refresh"])["access"]) == me["account_id"]


def test_a_refresh_token_lives_thirty_days_after_each_use(server):
    token = server.join(NOUR)["refresh"]
    for _ in range(3):
        server.later(days=29, hours=23)
        token = new_tokens(server, token)["refresh"]
    server.later(days=30)
    assert refused(server, token) == "expired"


def test_a_token_is_used_once(server):
    me = server.join(NOUR)
    tokens = [me["refresh"]]
    for _ in range(4):
        server.later(minutes=15)
        tokens.append(new_tokens(server, tokens[-1])["refresh"])
    assert len(set(tokens)) == 5


@pytest.mark.parametrize("age", [1, 2, 3])
def test_a_stolen_token_signs_everybody_out(server, age):
    """The thief was first. When the real phone comes with its token, both are out."""
    stolen = thief = server.join(NOUR)["refresh"]
    for _ in range(age):
        server.later(minutes=5)
        answer = new_tokens(server, thief)
        thief = answer["refresh"]
    server.later(seconds=61)
    assert refused(server, stolen) == "expired"
    assert refused(server, thief) == "expired"
    assert who(server, answer["access"]) == "expired"


def test_an_old_token_that_a_thief_tries_later(server):
    stolen = server.join(NOUR)["refresh"]
    mine = new_tokens(server, stolen)
    server.later(seconds=61)
    assert refused(server, stolen) == "expired"
    assert refused(server, mine["refresh"]) == "expired"


def test_an_answer_that_was_lost_on_the_way(server):
    me = server.join(NOUR)
    lost = new_tokens(server, me["refresh"])
    server.later(seconds=60)
    again = new_tokens(server, me["refresh"])
    assert again["refresh"] == lost["refresh"]
    assert who(server, again["access"]) == me["account_id"]
    server.later(minutes=10)
    assert new_tokens(server, again["refresh"])


def test_asking_again_does_not_make_the_sixty_seconds_longer(server):
    first = server.join(NOUR)["refresh"]
    new_tokens(server, first)
    for _ in range(2):
        server.later(seconds=30)
        new_tokens(server, first)
    server.later(seconds=1)
    assert refused(server, first) == "expired"


def test_the_same_token_many_times_at_once(server):
    token = server.join(NOUR)["refresh"]
    with ThreadPoolExecutor(8) as pool:
        answers = list(pool.map(lambda _: new_tokens(server, token)["refresh"], range(8)))
    assert len(set(answers)) == 1
    server.later(minutes=5)
    assert new_tokens(server, answers[0])


def test_a_second_phone_signs_out_the_first(server):
    first = server.join(NOUR)
    second = server.sign_in(NOUR)
    assert who(server, first["access"]) == "other_phone"
    assert refused(server, first["refresh"]) == "other_phone"
    assert who(server, second["access"]) == first["account_id"]


@pytest.mark.parametrize(("status", "why"), [("suspended", "suspended"), ("deleting", "deleted")])
def test_a_closed_account_is_out_at_once(server, status, why):
    me = server.join(NOUR)
    close(server, me["account_id"], status)
    assert who(server, me["access"]) == why
    assert refused(server, me["refresh"]) == why


def test_signing_out(server):
    me = server.join(NOUR)

    async def push(db) -> None:
        (await db.scalar(select(m.Device))).push_token = "a-push-address"

    async def device(db) -> tuple:
        one = await db.scalar(select(m.Device))
        return one.active, one.push_token

    server.db(push)
    answer = server.client.post("/v1/auth/logout", json={"refresh": me["refresh"]})
    assert (answer.status_code, answer.content) == (204, b"")
    assert who(server, me["access"]) == "expired"
    assert refused(server, me["refresh"]) == "expired"
    assert server.db(device) == (False, None)
    assert server.sign_in(NOUR)["account_id"] == me["account_id"]


def test_signing_out_with_an_old_or_unknown_token_changes_nothing(server):
    me = server.join(NOUR)
    now = new_tokens(server, me["refresh"])
    server.later(minutes=2)
    for token in (me["refresh"], f"{uuid.uuid4()}.abc", "abc", me["refresh"].split(".")[0]):
        assert server.client.post("/v1/auth/logout", json={"refresh": token}).status_code == 204
    assert who(server, now["access"]) == me["account_id"]


def test_tokens_that_nobody_gave_out(server):
    me = server.join(NOUR)
    for token in ("abc", ".", f"{uuid.uuid4()}.{'a' * 43}", me["access"]):
        assert refused(server, token) == "expired"

    head, claims, sign = me["access"].split(".")
    real = json.loads(urlsafe_b64decode(claims + "=="))
    later = urlsafe_b64encode(json.dumps(real | {"exp": real["exp"] + 9999}).encode()).rstrip(b"=").decode()
    none = urlsafe_b64encode(b'{"alg":"none","typ":"JWT"}').rstrip(b"=").decode()
    key = Settings().token_key
    wrong = [
        "",
        "abc",
        me["refresh"],
        f"{head}.{later}.{sign}",
        f"{none}.{claims}.",
        jwt.encode(real, "another-key-of-thirty-two-letters", "HS256"),
        jwt.encode(real | {"use": "ring"}, key, "HS256"),
        jwt.encode({"exp": real["exp"], "use": "access"}, key, "HS256"),
        jwt.encode(real | {"sid": 5}, key, "HS256"),
    ]
    assert {who(server, token) for token in wrong} == {"signed_out"}
    assert who(server, jwt.encode(real, key, "HS256")) == me["account_id"]
    unknown = jwt.encode(real | {"sid": str(uuid.uuid4())}, key, "HS256")
    assert who(server, unknown) == "expired"


def test_the_clock_of_the_server_decides(server):
    """The token says when it ends in whole seconds, and nothing of the account."""
    me = server.join(NOUR)
    claims = jwt.decode(me["access"], options={"verify_signature": False})
    assert set(claims) == {"sid", "use", "exp"}
    assert claims["exp"] == (server.time + timedelta(minutes=15)).timestamp()
