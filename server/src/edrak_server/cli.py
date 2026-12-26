"""The commands of the team. How to use them stands in docs/RUNBOOK.md.

uv run python -m edrak_server.cli --member NAME invites 5
"""

import argparse
import asyncio
import json
import re
import sys
import uuid
from datetime import UTC, date, datetime, time

from edrak_ai.releases import BadRelease
from sqlalchemy import select
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.api.parts import Services
from edrak_server.config import Settings, SettingsError, load_settings, needs_a_real_model
from edrak_server.db.models import AccountRow, Release
from edrak_server.db.session import make_engine, make_sessions
from edrak_server.engine.releases import Releases, active_id, put_into_use
from edrak_server.services.pilot import as_text, report
from edrak_server.services.restored import after_restore, read_list
from edrak_server.services.team import Refused, Reported, Team

_WITH_ACCOUNT = {
    "show": "show an account",
    "verify": "mark a verified business and its official sites",
    "unverify": "take the mark away",
    "suspend": "close an account and sign its phone out. Its open reports are done then",
    "close-reports": "the open reports about an account are done, and it stays open",
    "restore": "open a suspended account again",
    "delete": "delete an account for ever",
}


def _member(typed: str) -> str:
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9 ._-]{1,39}", typed):
        raise argparse.ArgumentTypeError("2 to 40 letters")
    return typed


def _number(most: int):
    def number(typed: str) -> int:
        if not typed.isdecimal() or not 1 <= int(typed) <= most:
            raise argparse.ArgumentTypeError(f"a number from 1 to {most}")
        return int(typed)

    return number


def _account_id(typed: str) -> str:
    """No email here: the terminal keeps every command that was typed."""
    try:
        return str(uuid.UUID(typed))
    except ValueError:
        raise argparse.ArgumentTypeError("an account id. Leave it out to be asked for the email") from None


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="edrak_server.cli", description="The commands of the EDRAK team.")
    parser.add_argument("--member", type=_member, required=True, help="your own name. It is written down")
    commands = parser.add_subparsers(dest="command", required=True)
    invites = commands.add_parser("invites", help="make invites for new accounts")
    invites.add_argument("count", type=_number(100))
    invites.add_argument("--days", type=_number(90), default=14, help="how long they work (14)")
    commands.add_parser("reports", help="the open reports, for each account together")
    commands.add_parser("after-restore", help="only for infra/backup/restore.sh")
    commands.add_parser("releases", help="the releases that are there, and which one is in use")
    pilot = commands.add_parser("pilot-report", help="the numbers of the pilot for O1, O4 and O5, without any text")
    pilot.add_argument(
        "--since", type=date.fromisoformat, default=date(2026, 1, 1), help="the first day, as 2027-03-01"
    )
    pilot.add_argument("--json", action="store_true", help="for a program")
    release = commands.add_parser("release", help="use another release. The server takes it while it runs")
    release.add_argument("release_id", help="its id, `back` for the one before, or `own` for the stand-ins")
    for name, text in _WITH_ACCOUNT.items():
        one = commands.add_parser(name, help=text)
        one.add_argument("account", type=_account_id, nargs="?", help="its id. Without it the email is asked for")
        if name == "verify":
            one.add_argument("--sites", nargs="+", required=True, help="the official sites, such as bank.com.eg")
    return parser


def _describe(account: AccountRow) -> str:
    lines = [
        f"account   {account.account_id}",
        f"name      {account.display_name}",
        f"status    {account.status}",
        f"verified  {'yes: ' + ', '.join(account.official_domains) if account.verified_business else 'no'}",
    ]
    return "\n".join(lines)


def _report(one: Reported) -> str:
    why = [f"{reason.replace('_', ' ')} {count}" for reason, count in one.reasons.items()]
    if one.missed:
        why.append(f"scam messages that were not checked {one.missed}")
    lines = [
        _describe(one.account),
        f"reports   {one.reports} from {one.people} {'person' if one.people == 1 else 'people'}: {', '.join(why)}",
        f"last      {one.last:%Y-%m-%d %H:%M} UTC",
        f"warnings  EDRAK warned the other person in {one.warned} of {one.chats} chats",
    ]
    return "\n".join(lines)


async def _run(settings: Settings, given: argparse.Namespace, ask) -> str:
    now = datetime.now(UTC)
    engine = make_engine(settings)
    try:
        team = Team(make_sessions(engine), settings, given.member)
        if given.command == "invites":
            return "\n".join(await team.make_invites(given.count, given.days, now))
        if given.command == "reports":
            return "\n\n".join(_report(one) for one in await team.reports(now)) or "No open reports."
        if given.command == "releases":
            await team.write_down("releases", now)
            return await _releases(settings, make_sessions(engine))
        if given.command == "pilot-report":
            await team.write_down("pilot-report", now)
            found = await report(make_sessions(engine), datetime.combine(given.since, time(), UTC))
            return json.dumps(found, indent=2) if given.json else as_text(found)
        if given.command == "release":
            return await _release(settings, make_sessions(engine), team, given.release_id, now)
        if given.command == "after-restore":
            return await _after_restore(settings, team, now)
        who = given.account or ask("Email of the account: ")
        if given.command == "verify":
            return _describe(await team.verify(who, given.sites, now))
        if given.command == "delete":
            print(_describe(await team.show(who, now)))
            if ask("This cannot be taken back. Type DELETE to go on: ") != "DELETE":
                raise Refused("Nothing was deleted.")
        return _describe(await getattr(team, given.command.replace("-", "_"))(who, now))
    finally:
        await engine.dispose()


async def _releases(settings: Settings, sessions: async_sessionmaker[AsyncSession]) -> str:
    there, active = Releases(settings.releases_dir), await active_id(sessions)
    names = [there.own.release_id, *there.folders()]
    if active is not None and active not in names:
        names.append(active)
    async with sessions() as db:
        used = {row.release_id: row for row in await db.scalars(select(Release))}
    lines = []
    for name in names:
        what = [text for text, yes in (("in use", name == active), ("own", name == there.own.release_id)) if yes]
        if name in used:
            what.append(f"first used {used[name].created_at:%Y-%m-%d %H:%M} UTC")
        lines.append(f"{name}  {', '.join(what)}".rstrip())
    return "\n".join(lines)


async def _release(
    settings: Settings, sessions: async_sessionmaker[AsyncSession], team: Team, wanted: str, now: datetime
) -> str:
    """Loads it here first, so that something wrong with it is seen here and not in the running server."""
    there = Releases(settings.releases_dir, only_real_text=needs_a_real_model(settings))
    active = await active_id(sessions)
    if wanted == "own":
        wanted = there.own.release_id
    elif wanted == "back":
        async with sessions() as db:
            before = await db.scalar(select(Release.parent_release_id).where(Release.active))
        if before is None:
            raise Refused("There is no release before this one.")
        wanted = before
    await put_into_use(sessions, there.find(wanted), now)
    await team.write_down("release", now)
    if wanted == active:
        return f"{wanted} is in use already."
    return f"{wanted} is chosen. A running server takes it in a few seconds: /v1/health shows its id."


async def _after_restore(settings: Settings, team: Team, now: datetime) -> str:
    try:
        deleted = read_list(sys.stdin)
    except ValueError:
        raise Refused("The list of deleted accounts cannot be read. Nothing was changed.") from None
    services = Services(settings)
    try:
        again = await after_restore(services.sessions, settings, services.deletion, deleted, now)
    finally:
        await services.close()
    await team.write_down("after-restore", now)
    return f"Deleted again: {again} accounts, of {len(deleted)} in the list."


def main(arguments: list[str] | None = None, *, settings: Settings | None = None, ask=input) -> int:
    given = _parser().parse_args(arguments)
    # The console of Windows cannot write every letter, and a name can hold any.
    sys.stdout.reconfigure(errors="backslashreplace")
    try:
        print(asyncio.run(_run(settings or load_settings(), given, ask)))
    except (Refused, SettingsError, BadRelease) as problem:
        print(problem, file=sys.stderr)
        return 1
    except (DBAPIError, OSError) as error:
        # Not its text: a database repeats values in it.
        print(f"The database did not answer as expected ({type(error).__name__}).", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
