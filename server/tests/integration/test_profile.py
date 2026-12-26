"""Consent, age, profile and one active phone (task 4.6)."""

import uuid

import pytest
from edrak_server.db import models as m
from edrak_server.errors import ApiError
from sqlalchemy import select

NOUR = "nour@mail.example"
YES = {"version": "2026-12", "age_ok": True, "accepted": True}


def error(answer) -> tuple[int, str]:
    return answer.status_code, answer.json()["error"]["code"]


def row(server, table, **where):
    return server.db(lambda db: db.scalar(select(table).filter_by(**where)))


def test_a_new_account_has_agreed_to_nothing(server):
    me = server.join(NOUR)
    assert server.ask(me, "GET", "/v1/me").json() == {
        "account_id": me["account_id"],
        "display_name": "",
        "verified_business": False,
        "status": "active",
        "consent_version": None,
    }


def test_consent_and_name(server):
    me = server.join(NOUR)
    assert server.ask(me, "POST", "/v1/me/consent", YES).json()["consent_version"] == "2026-12"
    assert server.ask(me, "PATCH", "/v1/me", {"display_name": "Nour Hassan"}).json()["display_name"] == "Nour Hassan"
    seen = server.ask(me, "GET", "/v1/me").json()
    assert (seen["consent_version"], seen["display_name"]) == ("2026-12", "Nour Hassan")


def test_the_first_yes_counts_until_the_text_changes(server):
    me = server.join(NOUR)
    first = server.time
    server.ask(me, "POST", "/v1/me/consent", YES)
    server.later(minutes=5)
    server.ask(me, "POST", "/v1/me/consent", YES)
    account = row(server, m.AccountRow)
    assert (account.consent_at, account.age_confirmed_at) == (first, first)
    server.ask(me, "POST", "/v1/me/consent", YES | {"version": "2027-01"})
    account = row(server, m.AccountRow)
    assert (account.consent_at, account.age_confirmed_at) == (server.time, first)


@pytest.mark.parametrize("change", [{"age_ok": False}, {"accepted": False}, {"version": ""}, {"version": "a b"}])
def test_there_is_no_half_yes(server, change):
    me = server.join(NOUR)
    assert error(server.ask(me, "POST", "/v1/me/consent", YES | change)) == (422, "bad_request")
    assert server.ask(me, "GET", "/v1/me").json()["consent_version"] is None


@pytest.mark.parametrize("name", ["", "   ", "\u202e", "\u200b\u2060", "\u3164", "a" * 81])
def test_a_name_that_cannot_be_shown(server, name):
    me = server.join(NOUR)
    assert error(server.ask(me, "PATCH", "/v1/me", {"display_name": name})) == (422, "bad_request")


@pytest.mark.parametrize(
    ("typed", "saved"),
    [
        ("  Nour \n Hassan ", "Nour Hassan"),
        ("نور حسن", "نور حسن"),
        # Shown the wrong way round it would read "Horizon Bank".
        ("\u202eknaB noziroH", "knaB noziroH"),
        # A family of four is one picture, held together by signs that nobody sees.
        ("Mona \U0001f468\u200d\U0001f469\u200d\U0001f467", "Mona \U0001f468\u200d\U0001f469\u200d\U0001f467"),
    ],
)
def test_a_name_is_saved_without_tricks(server, typed, saved):
    me = server.join(NOUR)
    assert server.ask(me, "PATCH", "/v1/me", {"display_name": typed}).json()["display_name"] == saved


def test_a_second_phone_signs_out_the_first_and_says_why(server):
    first = server.join(NOUR)
    second = server.sign_in(NOUR)
    assert error(server.ask(first, "GET", "/v1/me")) == (401, "other_phone")
    assert server.ask(second, "GET", "/v1/me").status_code == 200


def test_push_addresses_belong_to_the_active_phone(server):
    old_phone, new_phone = uuid.uuid4(), uuid.uuid4()
    me = server.join(NOUR)
    old = server.sign_in(NOUR, old_phone)
    addresses = {"push_token": "push-old", "voip_token": None, "full_screen_ok": True}
    answer = server.ask(old, "PUT", "/v1/me/device", addresses)
    assert (answer.status_code, answer.content) == (204, b"")
    saved = row(server, m.Device, device_id=old_phone)
    assert (saved.push_token, saved.voip_token, saved.full_screen_ok) == ("push-old", None, True)
    # Somebody else must not ring on the old phone.
    new = server.sign_in(NOUR, new_phone)
    saved = row(server, m.Device, device_id=old_phone)
    assert (saved.active, saved.push_token) == (False, None)
    assert error(server.ask(old, "PUT", "/v1/me/device", addresses)) == (401, "other_phone")
    server.ask(new, "PUT", "/v1/me/device", addresses | {"push_token": "push-new"})
    assert row(server, m.Device, active=True).push_token == "push-new"
    assert me["account_id"] == new["account_id"]


@pytest.mark.parametrize("address", ["", "../../other", "a?b=c", "a b", "a\n", "\u0627", "a" * 4097])
def test_a_push_address_leads_nowhere_else(server, address):
    """It becomes a part of an address at Apple (task 8.8)."""
    me = server.join(NOUR)
    good = {"push_token": "aB1:_-", "voip_token": None, "full_screen_ok": True}
    assert server.ask(me, "PUT", "/v1/me/device", good).status_code == 204
    for name in ("push_token", "voip_token"):
        assert error(server.ask(me, "PUT", "/v1/me/device", good | {name: address})) == (422, "bad_request")


def test_one_phone_two_accounts(server):
    """Somebody signs out and gives the phone to somebody else. The pushes of the first must not come any more."""
    phone = uuid.uuid4()
    server.join(NOUR)
    nour = server.sign_in(NOUR, phone)
    server.ask(nour, "PUT", "/v1/me/device", {"push_token": "push", "voip_token": None, "full_screen_ok": True})
    server.join("mona@mail.example")
    mona = server.sign_in("mona@mail.example", phone)
    server.ask(mona, "PUT", "/v1/me/device", {"push_token": "push", "voip_token": None, "full_screen_ok": True})

    async def owners(db) -> list:
        return [str(one) for one in await db.scalars(select(m.Device.account_id).where(m.Device.push_token == "push"))]

    assert server.db(owners) == [mona["account_id"]]


def test_deleting_the_account_signs_out_at_once(server):
    me = server.join(NOUR)
    server.ask(me, "PUT", "/v1/me/device", {"push_token": "push", "voip_token": "voip", "full_screen_ok": True})
    assert server.ask(me, "DELETE", "/v1/me").json() == {"status": "deleting"}
    assert error(server.ask(me, "GET", "/v1/me")) == (401, "deleted")
    saved = row(server, m.Device)
    assert (saved.active, saved.push_token, saved.voip_token) == (False, None, None)
    assert error(server.verify(NOUR, server.code(NOUR))) == (403, "deleted")


def test_nothing_is_called_checked_when_nothing_checks(server):
    """Rule R10."""
    parts = server.client.get("/v1/config").json()["parts"]
    assert parts == {"chats": "off", "links": "off", "voice_notes": "off", "calls": "off"}


def test_without_a_token_nothing_is_answered(server):
    server.join(NOUR)
    for headers in ({}, {"Authorization": "abc"}, {"Authorization": "Basic abc"}, {"Authorization": "Bearer "}):
        for method, path in (("GET", "/v1/me"), ("DELETE", "/v1/me"), ("PUT", "/v1/me/device")):
            assert error(server.client.request(method, path, headers=headers)) == (401, "signed_out")


def test_who_has_not_joined_completely_cannot_go_on(server):
    me = server.join(NOUR)

    async def may_go_on() -> bool:
        try:
            await server.tools.profiles.need_member(uuid.UUID(me["account_id"]))
        except ApiError as error:
            assert (error.status, error.code) == (403, "join_first")
            return False
        return True

    assert not server.client.portal.call(may_go_on)
    server.ask(me, "POST", "/v1/me/consent", YES)
    assert not server.client.portal.call(may_go_on)
    server.ask(me, "PATCH", "/v1/me", {"display_name": "Nour"})
    assert server.client.portal.call(may_go_on)
