"""Sign-in with an email code (task 4.3)."""

import os
import smtplib
import time
import uuid
from concurrent.futures import ThreadPoolExecutor

import httpx
import pytest
from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.services import crypto
from edrak_server.services.email import SUBJECT, Mailer
from sqlalchemy import func, select

NOUR = "nour@mail.example"
MAILBOX = "http://127.0.0.1:8025/api/v1"


def error(answer) -> tuple[int, str, int]:
    body = answer.json()["error"]
    return answer.status_code, body["code"], body["retry_after_s"]


def count(server, table) -> int:
    return server.db(lambda db: db.scalar(select(func.count()).select_from(table)))


def wrong(code: str) -> str:
    return f"{(int(code) + 1) % 1_000_000:06d}"


def test_a_new_account_needs_an_invite(server):
    code, invite = server.code(NOUR), server.invite()
    assert error(server.verify(NOUR, code)) == (403, "invite_needed", 0)
    assert error(server.verify(NOUR, code, "WRONG-INVITE")) == (403, "invite_wrong", 0)
    assert count(server, m.AccountRow) == 0
    # The same code still works, because the app comes again with the invite.
    answer = server.verify(NOUR, code, invite)
    assert answer.status_code == 200
    assert set(answer.json()) == {"access", "refresh", "account_id", "is_new"}
    assert answer.json()["is_new"] is True


def test_an_old_account_needs_none(server):
    first = server.join(NOUR)
    again = server.sign_in(NOUR)
    assert again["account_id"] == first["account_id"]
    assert again["is_new"] is False


def test_an_invite_works_once(server):
    invite = server.invite()
    assert server.verify(NOUR, server.code(NOUR), invite).status_code == 200
    mona = "mona@mail.example"
    assert error(server.verify(mona, server.code(mona), invite)) == (403, "invite_wrong", 0)


def test_an_old_invite_does_not_work(server):
    invite = server.invite(expires_at=server.time)
    assert error(server.verify(NOUR, server.code(NOUR), invite)) == (403, "invite_wrong", 0)


def test_an_invite_can_be_typed_loosely(server):
    invite = server.invite()
    assert server.verify(NOUR, server.code(NOUR), f" {invite.lower().replace('-', ' ')} ").status_code == 200


def test_a_wrong_code(server):
    code = server.code(NOUR)
    assert error(server.verify(NOUR, wrong(code), server.invite())) == (400, "code_wrong", 0)
    assert server.verify(NOUR, code, server.invite()).status_code == 200


def test_an_old_code(server):
    code = server.code(NOUR)
    server.later(minutes=9, seconds=59)
    assert error(server.verify(NOUR, code)) == (403, "invite_needed", 0)
    server.later(seconds=1)
    assert error(server.verify(NOUR, code, server.invite())) == (400, "code_expired", 0)


def test_a_reused_code(server):
    code = server.code(NOUR)
    assert server.verify(NOUR, code, server.invite()).status_code == 200
    assert error(server.verify(NOUR, code)) == (400, "code_expired", 0)


def test_a_newer_code_replaces_the_older_one(server):
    old = server.code(NOUR)
    server.later(seconds=30)
    new = server.code(NOUR)
    if old != new:
        assert error(server.verify(NOUR, old, server.invite())) == (400, "code_wrong", 0)
    assert server.verify(NOUR, new, server.invite()).status_code == 200


def test_the_code_of_somebody_else(server):
    code = server.code("mona@mail.example")
    assert error(server.verify(NOUR, code)) == (400, "code_wrong", 0)


def test_five_tries_for_a_code(server):
    code = server.code(NOUR)
    for _ in range(5):
        assert error(server.verify(NOUR, wrong(code))) == (400, "code_wrong", 0)
    server.later(minutes=2)
    # Also the right one comes too late now, and the phone learns how long.
    assert error(server.verify(NOUR, code, server.invite())) == (429, "too_many_tries", 480)
    assert server.verify(NOUR, server.code(NOUR), server.invite()).status_code == 200


def test_many_tries_at_once_are_not_more_tries(server):
    code = server.code(NOUR)
    with ThreadPoolExecutor(12) as pool:
        answers = list(pool.map(lambda _: error(server.verify(NOUR, wrong(code)))[1], range(12)))
    assert sorted(answers) == ["code_wrong"] * 5 + ["too_many_tries"] * 7


def test_an_address_gets_five_codes_an_hour_and_fifteen_a_day(server):
    def ask():
        return server.client.post("/v1/auth/email/start", json={"email": NOUR})

    for _ in range(3):
        for _ in range(5):
            assert ask().status_code == 204
        server.later(minutes=20)
        assert error(ask()) in [(429, "too_many_tries", 2400), (429, "too_many_tries", 86400 - 2 * 3600 - 1200)]
        server.later(minutes=40)
    status, code, wait = error(ask())
    assert (status, code, wait) == (429, "too_many_tries", 21 * 3600)
    assert len(server.mails) == 15
    server.later(seconds=wait)
    assert ask().status_code == 204
    # Somebody else is not touched by it.
    assert server.code("mona@mail.example")


def test_nobody_learns_who_has_an_account(server):
    server.join(NOUR)
    answers = [server.client.post("/v1/auth/email/start", json={"email": email}) for email in (NOUR, "x@mail.example")]
    seen = [(one.status_code, one.content, sorted(one.headers)) for one in answers]
    assert seen[0] == seen[1]
    assert [email for email, _ in server.mails[-2:]] == [NOUR, "x@mail.example"]


def test_one_address_is_one_account_however_it_is_typed(server):
    first = server.join(NOUR)
    assert server.sign_in("Nour@Mail.EXAMPLE")["account_id"] == first["account_id"]


@pytest.mark.parametrize(
    "email",
    [
        "",
        "nour",
        "nour@",
        "@mail.example",
        "nour@mail",
        "no ur@mail.example",
        "a@mail.example\nBcc: b@mail.example",
        # The second letter is a Russian one that looks the same.
        "n\u043eur@mail.example",
        "nour@mail.example,b@mail.example",
        "a" * 65 + "@mail.example",
        "a@" + "b" * 260 + ".example",
    ],
)
def test_what_is_not_an_address(server, email):
    assert error(server.client.post("/v1/auth/email/start", json={"email": email})) == (422, "bad_request", 0)
    assert server.mails == []


@pytest.mark.parametrize("status", ["suspended", "deleting"])
def test_a_closed_account_does_not_come_back(server, status):
    account_id = uuid.UUID(server.join(NOUR)["account_id"])

    async def close(db):
        (await db.get(m.AccountRow, account_id)).status = status

    server.db(close)
    code = "deleted" if status == "deleting" else "suspended"
    assert error(server.verify(NOUR, server.code(NOUR))) == (403, code, 0)


def test_only_hashes_are_saved(server):
    signed_in = server.join(NOUR)
    code, invite = server.mails[-1][1], server.invite()

    async def everything(db) -> str:
        rows = [list(await db.execute(select(*table.columns))) for table in m.Base.metadata.sorted_tables]
        return repr(rows)

    saved = server.db(everything)
    assert signed_in["account_id"] in saved
    for value in (code, invite, invite.replace("-", ""), signed_in["access"], signed_in["refresh"].split(".")[1]):
        assert value not in saved


def test_one_phone_after_another(server):
    server.join(NOUR)
    old, new = uuid.uuid4(), uuid.uuid4()
    for device in (old, new, old):
        server.sign_in(NOUR, device)

    async def active(db) -> list:
        return list(await db.scalars(select(m.Device.device_id).where(m.Device.active)))

    assert server.db(active) == [old]


def test_too_many_phones_behind_one_address(server):
    server.tools.sign_in_limit._at_once = 3
    answers = [server.client.post("/v1/auth/email/start", json={"email": f"{n}@mail.example"}) for n in range(4)]
    assert [one.status_code for one in answers] == [204, 204, 204, 429]
    assert error(answers[3])[1] == "slow_down"


@pytest.fixture
def mailbox():
    try:
        # Not /info: for that one Mailpit asks the internet for its newest version.
        httpx.get(f"{MAILBOX}/messages", params={"limit": 1}, timeout=5).raise_for_status()
    except httpx.HTTPError:
        assert not os.environ.get("CI"), "CI must run Mailpit"
        pytest.skip("Mailpit does not run")
    return httpx.Client(base_url=MAILBOX)


def test_the_email_arrives(server, mailbox):
    server.tools.mailer = Mailer(Settings())
    address = f"{uuid.uuid4().hex}@mail.example"
    assert server.client.post("/v1/auth/email/start", json={"email": address}).status_code == 204
    for _ in range(50):
        found = mailbox.get("/search", params={"query": f"to:{address}"}).json()["messages"]
        if found:
            break
        time.sleep(0.1)
    assert [one["Subject"] for one in found] == [SUBJECT]
    text = mailbox.get(f"/message/{found[0]['ID']}").json()["Text"]
    code = text[:6]
    assert text[6:].startswith(" is your EDRAK code.")
    assert server.verify(address, code, server.invite()).status_code == 200


def test_nothing_private_is_logged(server, logs, monkeypatch):
    def refuse(_, message):
        raise smtplib.SMTPRecipientsRefused({message["To"]: (550, message.get_content().encode())})

    signed_in = server.join(NOUR)
    code, invite = server.mails[-1][1], server.invite()
    server.verify(NOUR, wrong(code), invite)
    server.client.post("/v1/auth/email/verify", json={"email": NOUR, "code": code, "invite": invite})
    monkeypatch.setattr(Mailer, "_send", refuse)
    server.tools.mailer = Mailer(Settings())
    monkeypatch.setattr(crypto, "new_code", lambda: "551802")
    server.client.post("/v1/auth/email/start", json={"email": NOUR})
    written = logs.getvalue()
    assert '"event": "email_failed"' in written
    assert "SMTPRecipientsRefused" in written
    for value in ("nour", "mail.example", f'"{code}"', "551802", invite, signed_in["access"], signed_in["refresh"]):
        assert value not in written


def test_a_mail_server_that_is_gone_changes_nothing_for_the_phone(server):
    server.tools.mailer = Mailer(Settings(mail_port=1))
    assert server.client.post("/v1/auth/email/start", json={"email": NOUR}).status_code == 204
