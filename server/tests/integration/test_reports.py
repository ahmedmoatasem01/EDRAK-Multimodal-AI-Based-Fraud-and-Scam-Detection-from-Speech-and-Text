"""Reports about a person reach the team, and the team can suspend (task 8.5)."""

import uuid
from dataclasses import replace

import pytest
from chat_world import chat_of, decision, everything, says
from edrak_server.cli import main
from edrak_server.db import models as m
from sqlalchemy import select

ASK = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"


class Mailbox:
    def __init__(self) -> None:
        self.told = 0

    async def tell_the_team(self) -> None:
        self.told += 1

    async def send_code(self, email: str, code: str) -> None: ...


@pytest.fixture
def team(server, capsys):
    def run(*command: str) -> tuple[int, str]:
        code = main(["--member", "Sara", *command], settings=server.tools.settings)
        shown = capsys.readouterr()
        return code, (shown.out + shown.err).strip()

    return run


def about(other: dict, reason: str = "scam", **more) -> dict:
    return {
        "kind": "person",
        "client_id": str(uuid.uuid4()),
        "account_id": other["account_id"],
        "reason": reason,
    } | more


def rows(server) -> list[m.AccountReport]:
    async def read(db):
        return list(await db.scalars(select(m.AccountReport).order_by(m.AccountReport.at)))

    return server.db(read)


def error(answer) -> tuple[int, str]:
    return answer.status_code, answer.json()["error"]["code"]


def test_a_report_about_a_person_is_kept_once(server):
    sam, mona = server.person("Sam"), server.person("Mona")
    chat_of(server, mona, sam)
    report = about(sam, "fake_identity")
    first = server.ask(mona, "POST", "/v1/reports", report)
    again = server.ask(mona, "POST", "/v1/reports", report)
    assert first.status_code == 200
    assert first.json() == again.json()
    [row] = rows(server)
    assert first.json() == {"report_id": str(row.report_id)}
    assert (str(row.reported_id), row.kind, row.reason, row.status) == (
        sam["account_id"],
        "person",
        "fake_identity",
        "open",
    )


def test_a_stranger_cannot_be_reported_and_nobody_learns_that_there_is_one(server):
    sam, mona = server.person("Sam"), server.person("Mona")
    answers = [server.ask(mona, "POST", "/v1/reports", about(who)) for who in (sam, {"account_id": str(uuid.uuid4())})]
    assert [error(one) for one in answers] == [(404, "not_found")] * 2
    assert rows(server) == []


@pytest.mark.parametrize(
    "wrong",
    [{"reason": "my secret 551802"}, {"note": "my secret 551802"}, {"kind": "chat"}, {"account_id": "x"}],
)
def test_no_free_text_gets_in(server, wrong):
    sam, mona = server.person("Sam"), server.person("Mona")
    chat_of(server, mona, sam)
    answer = server.ask(mona, "POST", "/v1/reports", about(sam) | wrong)
    assert answer.status_code == 422
    assert "551802" not in answer.text + everything(server)


def test_a_scam_that_nobody_checked(server):
    sam, mona, omar = (server.person(name) for name in ("Sam", "Mona", "Omar"))
    chat = chat_of(server, sam, mona)
    with server.live(sam) as phone:
        event = says(phone, chat, ASK)["event_id"]
    report = {"kind": "missed_scam", "conversation_id": chat, "event_id": event, "reason": "scam"}

    def asks(me: dict, **more) -> tuple[int, str]:
        answer = server.ask(me, "POST", "/v1/reports", report | {"client_id": str(uuid.uuid4())} | more)
        return (200, "") if answer.status_code == 200 else error(answer)

    assert asks(mona) == (200, "")
    # The own message, somebody else's chat, and a message that does not belong to the chat.
    assert asks(sam) == asks(omar) == asks(mona, event_id=str(uuid.uuid4())) == (404, "not_found")
    other = chat_of(server, mona, omar)
    assert asks(mona, conversation_id=other) == (404, "not_found")
    [row] = rows(server)
    assert (str(row.reported_id), str(row.event_id)) == (sam["account_id"], event)


def test_an_angry_person_is_slowed_down_and_the_team_gets_one_email(server):
    sam, mona = server.person("Sam"), server.person("Mona")
    mailbox = server.tools.mailer = Mailbox()
    server.tools.settings = replace(server.tools.settings, team_email="team@mail.example")
    chat_of(server, mona, sam)
    most = server.tools.settings.reports_per_hour
    answers = [server.ask(mona, "POST", "/v1/reports", about(sam)) for _ in range(most + 1)]
    assert [one.status_code for one in answers] == [200] * most + [429]
    assert error(answers[-1])[1] == "too_many_tries"
    assert mailbox.told == 1


def test_the_team_sees_the_reports_and_closes_them(server, team):
    assert team("reports") == (0, "No open reports.")
    sam, mona, omar = (server.person(name) for name in ("Sam", "Mona", "Omar"))
    for me, reason in ((mona, "scam"), (mona, "abuse"), (omar, "scam")):
        chat_of(server, me, sam)
        server.ask(me, "POST", "/v1/reports", about(sam, reason))
    chat_of(server, sam, omar)
    server.ask(sam, "POST", "/v1/reports", about(omar, "other"))
    code, shown = team("reports")
    first, second = shown.split("\n\n")
    assert code == 0
    assert f"account   {sam['account_id']}" in first
    assert "reports   3 from 2 people: scam 2, abuse 1" in first
    assert "reports   1 from 1 person: other 1" in second
    # The team needs no email of anybody, and not who reported.
    assert "@" not in shown
    assert mona["account_id"] not in shown

    assert team("close-reports", omar["account_id"])[0] == 0
    assert team("close-reports", omar["account_id"]) == (1, "There is no open report about this account.")
    assert omar["account_id"] not in team("reports")[1]
    assert server.ask(omar, "GET", "/v1/me").status_code == 200


def test_the_team_sees_in_how_many_chats_edrak_warned(checking_server, capsys):
    server = checking_server
    sam, mona, omar = (server.person(name) for name in ("Sam", "Mona", "Omar"))
    chat = chat_of(server, sam, mona)
    chat_of(server, sam, omar)
    with server.live(sam) as from_phone, server.live(mona) as to_phone:
        event = says(from_phone, chat, ASK)["event_id"]
        assert decision(to_phone, event)["level"] == "WARN"
    server.ask(mona, "POST", "/v1/reports", about(sam))
    assert main(["--member", "Sara", "reports"], settings=server.tools.settings) == 0
    shown = capsys.readouterr().out
    assert "EDRAK warned the other person in 1 of 2 chats" in shown
    assert "Horizon" not in shown


def test_a_suspended_phone_hears_why_at_once_and_the_reports_are_done(server, team):
    sam, mona = server.person("Sam"), server.person("Mona")
    chat_of(server, mona, sam)
    server.ask(mona, "POST", "/v1/reports", about(sam))
    with server.live(sam) as phone:
        assert team("suspend", sam["account_id"])[0] == 0
        phone.send({"type": "ping"})
        assert phone.next() == {"type": "signed_out", "why": "suspended"}
    assert error(server.ask(sam, "GET", "/v1/me")) == (401, "suspended")
    [row] = rows(server)
    assert (row.status, row.closed_at is None) == ("closed", False)
    assert team("reports") == (0, "No open reports.")
