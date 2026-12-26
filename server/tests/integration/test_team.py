"""The commands of the team (task 4.8)."""

import argparse
import io
import uuid
from dataclasses import replace
from datetime import UTC, datetime

import pytest
from edrak_server.cli import _parser, main
from edrak_server.db import models as m
from edrak_server.services.crypto import keyed_hash
from sqlalchemy import select

NOUR = "nour@mail.example"


@pytest.fixture
def team(server, capsys):
    """Runs a command like a member of the team. The answers are typed when the command asks."""

    def run(*command: str, answers: tuple[str, ...] = ()) -> tuple[int, str]:
        waiting = list(answers)
        code = main(["--member", "Ahmed", *command], settings=server.tools.settings, ask=lambda _: waiting.pop(0))
        assert waiting == []
        shown = capsys.readouterr()
        return code, (shown.out + shown.err).strip()

    return run


def written_down(server) -> list[tuple]:
    async def read(db) -> list[tuple]:
        kept = select(m.AdminAction.member, m.AdminAction.command, m.AdminAction.target_hash)
        return [tuple(row) for row in await db.execute(kept.order_by(m.AdminAction.action_id))]

    return server.db(read)


def error(answer) -> tuple[int, str]:
    return answer.status_code, answer.json()["error"]["code"]


def test_an_invite_of_the_team_lets_somebody_join(server, team):
    code, shown = team("invites", "3", "--days", "7")
    invites = shown.splitlines()
    assert (code, len(set(invites))) == (0, 3)
    # The commands use the real time, so the server does too.
    server.time = datetime.now(UTC)
    assert server.verify(NOUR, server.code(NOUR), invites[0]).status_code == 200
    server.later(days=7)
    assert error(server.verify("mona@mail.example", server.code("mona@mail.example"), invites[1])) == (
        403,
        "invite_wrong",
    )
    assert written_down(server) == [("Ahmed", "invites", None)]


def test_a_verified_business(server, team):
    nour, bank = server.person("Nour"), server.person("Horizon")
    code, shown = team("verify", bank["account_id"], "--sites", "horizonbank.example", "HORIZON.com.eg")
    assert code == 0
    assert "horizon.com.eg, horizonbank.example" in shown
    saved = {"account_id": bank["account_id"], "saved_name": "My bank"}
    contact = server.ask(nour, "POST", "/v1/contacts", saved).json()
    assert contact["verified_business"] is True
    assert contact["official_domains"] == ["horizon.com.eg", "horizonbank.example"]
    assert team("unverify", bank["account_id"])[0] == 0
    contact = server.ask(nour, "GET", "/v1/contacts").json()[0]
    assert (contact["verified_business"], contact["official_domains"]) == (False, [])


@pytest.mark.parametrize(
    ("site", "says"),
    [
        ("https://bank.com.eg/login", "Write only the name"),
        ("bank", "Write only the name"),
        # The second letter is a Russian one.
        ("b\u0430nk.com.eg", "Write only the name"),
        ("com.eg", "Nobody owns com.eg"),
        ("github.io", "Nobody owns github.io"),
        ("www.bank.com.eg", "Write bank.com.eg"),
    ],
)
def test_a_wrong_site_would_let_a_scam_through(server, team, site, says):
    bank = server.person("Horizon")
    code, shown = team("verify", bank["account_id"], "--sites", "good.example", site)
    assert (code, says in shown) == (1, True), shown
    assert server.ask(bank, "GET", "/v1/me").json()["verified_business"] is False
    assert written_down(server) == []


def test_suspend_and_restore(server, team):
    nour, mona = server.person("Nour"), server.person("Mona")
    assert team("suspend", answers=(NOUR,))[0] == 0
    assert error(server.ask(nour, "GET", "/v1/me")) == (401, "suspended")
    assert error(server.verify(NOUR, server.code(NOUR))) == (403, "suspended")
    search = {"email": NOUR}
    assert error(server.ask(mona, "POST", "/v1/contacts/find", search)) == (404, "not_found")
    assert team("suspend", nour["account_id"]) == (1, "This account is already suspended.")
    assert team("restore", nour["account_id"])[0] == 0
    # The old sign-in does not come back to life.
    assert error(server.ask(nour, "GET", "/v1/me")) == (401, "suspended")
    assert server.sign_in(NOUR)["account_id"] == nour["account_id"]
    assert team("restore", nour["account_id"]) == (1, "This account is active, not suspended.")


def test_an_arabic_name_can_be_read(server, team):
    mona = server.person("Mona")
    server.ask(mona, "PATCH", "/v1/me", {"display_name": "منى"})
    assert "name      منى" in team("show", mona["account_id"])[1]


def test_delete_asks_first(server, team):
    nour = server.person("Nour")
    code, shown = team("delete", answers=(NOUR, "yes"))
    assert (code, shown.splitlines()[-1]) == (1, "Nothing was deleted.")
    assert server.ask(nour, "GET", "/v1/me").status_code == 200
    assert team("delete", answers=(NOUR, "DELETE"))[0] == 0
    assert error(server.ask(nour, "GET", "/v1/me")) == (401, "deleted")
    assert team("restore", nour["account_id"]) == (1, "This account is deleting, not suspended.")


def test_every_command_is_written_down_without_the_person(server, team):
    nour = server.person("Nour")
    account = nour["account_id"]
    team("show", account)
    team("verify", account, "--sites", "nour.example")
    team("unverify", account)
    team("suspend", account)
    team("restore", account)
    team("delete", account, answers=("DELETE",))
    # A command that was refused did nothing, so there is nothing to write down.
    assert team("show", str(uuid.uuid4())) == (1, "There is no such account.")
    lines = written_down(server)
    commands = ["show", "verify", "unverify", "suspend", "restore", "show", "delete"]
    assert [line[1] for line in lines] == commands
    hashed = keyed_hash(server.tools.settings.hash_key, "account", account)
    assert {(line[0], line[2]) for line in lines} == {("Ahmed", hashed)}


def test_an_email_is_never_typed_into_the_command(server, team, capsys):
    server.person("Nour")
    with pytest.raises(SystemExit):
        team("show", NOUR)
    assert "Leave it out to be asked for the email" in capsys.readouterr().err
    code, shown = team("show", answers=(NOUR,))
    assert code == 0
    assert NOUR not in shown


@pytest.mark.parametrize("arguments", [["invites", "1"], ["--member", "", "invites", "1"]])
def test_nobody_works_without_a_name(arguments):
    with pytest.raises(SystemExit):
        main(arguments)


def test_a_database_that_is_gone(server, capsys):
    gone = replace(server.tools.settings, database_url="postgresql+asyncpg://edrak:edrak_dev@127.0.0.1:1/edrak")
    assert main(["--member", "Ahmed", "invites", "1"], settings=gone) == 1
    assert "edrak_dev" not in capsys.readouterr().err


def test_no_command_works_without_being_written_down(server, team, monkeypatch):
    """Every command there is (task 8.7). A new one that forgets it fails here."""
    commands = next(one for one in _parser()._actions if isinstance(one, argparse._SubParsersAction)).choices
    account = server.person("Nour")["account_id"]
    monkeypatch.setattr("sys.stdin", io.StringIO(""))
    more = {"invites": ("1",), "verify": (account, "--sites", "bank.example"), "reports": (), "after-restore": ()}
    more |= {"releases": (), "release": ("own",), "pilot-report": ()}

    async def report(db) -> None:
        mona = uuid.UUID(mine["account_id"])
        kind = {"kind": "person", "reason": "scam", "client_id": uuid.uuid4(), "report_id": uuid.uuid4()}
        db.add(m.AccountReport(reporter_id=mona, reported_id=uuid.UUID(account), **kind))

    mine = server.person("Mona")
    server.db(report)
    order = sorted(commands, key=lambda one: (one == "delete", one == "restore", one == "suspend", one))
    for command in order:
        answers = ("DELETE",) if command == "delete" else ()
        assert team(command, *more.get(command, (account,)), answers=answers)[0] == 0, command
    assert [one[1] for one in written_down(server) if one[1] != "show"] == [one for one in order if one != "show"]
    assert "show" in {one[1] for one in written_down(server)}
