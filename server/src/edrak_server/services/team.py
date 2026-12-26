"""What only the team may do. Each command and its line in `admin_actions` are saved together or not at all."""

import re
import uuid
from collections import Counter
from dataclasses import dataclass
from datetime import datetime, timedelta

from publicsuffixlist import PublicSuffixList
from sqlalchemy import func, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.services import crypto
from edrak_server.services.deletion import account_hash
from edrak_server.services.tokens import sign_out_everywhere

_SITE = re.compile(r"([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]")
_SUFFIXES = PublicSuffixList()


class Refused(Exception):
    """The command changes nothing. The text is for the member of the team."""


@dataclass(frozen=True)
class Reported:
    """What the team sees of the open reports about one account."""

    account: m.AccountRow
    reports: int
    people: int
    last: datetime
    reasons: dict[str, int]
    missed: int
    # In how many of the chats of this account the other person got a warning, in the last 90 days.
    warned: int
    chats: int


class Team:
    def __init__(self, sessions: async_sessionmaker[AsyncSession], settings: Settings, member: str) -> None:
        self._sessions = sessions
        self._settings = settings
        self._member = member

    async def make_invites(self, count: int, days: int, now: datetime) -> list[str]:
        """The invites themselves are shown once. Only their hashes are saved."""
        invites = [crypto.new_invite() for _ in range(count)]
        async with self._sessions.begin() as db:
            for invite in invites:
                hashed = crypto.invite_hash(self._settings.hash_key, invite)
                db.add(m.Invite(code_hash=hashed, created_at=now, expires_at=now + timedelta(days=days)))
            self._write_down(db, "invites", None, now)
        return invites

    async def write_down(self, command: str, now: datetime) -> None:
        async with self._sessions.begin() as db:
            self._write_down(db, command, None, now)

    async def show(self, who: str, now: datetime) -> m.AccountRow:
        async with self._sessions.begin() as db:
            return await self._account(db, "show", who, now)

    async def verify(self, who: str, sites: list[str], now: datetime) -> m.AccountRow:
        checked = sorted({_site(one) for one in sites})
        if not checked:
            raise Refused("A verified business needs at least one official site.")
        async with self._sessions.begin() as db:
            account = await self._account(db, "verify", who, now)
            if account.status != "active" or not account.display_name:
                raise Refused("Only an active account with a name can be verified.")
            account.verified_business, account.official_domains = True, checked
            return account

    async def unverify(self, who: str, now: datetime) -> m.AccountRow:
        async with self._sessions.begin() as db:
            account = await self._account(db, "unverify", who, now)
            account.verified_business, account.official_domains = False, []
            return account

    async def suspend(self, who: str, now: datetime) -> m.AccountRow:
        async with self._sessions.begin() as db:
            account = await self._account(db, "suspend", who, now)
            if account.status != "active":
                raise Refused(f"This account is already {account.status}.")
            account.status = "suspended"
            await _close_reports(db, account.account_id, now)
            await sign_out_everywhere(db, account.account_id, "suspended", now)
            return account

    async def restore(self, who: str, now: datetime) -> m.AccountRow:
        async with self._sessions.begin() as db:
            account = await self._account(db, "restore", who, now)
            if account.status != "suspended":
                raise Refused(f"This account is {account.status}, not suspended.")
            account.status = "active"
            return account

    async def delete(self, who: str, now: datetime) -> m.AccountRow:
        """The same as deleting it in the app: step 1 of rule R9. Nobody can take it back."""
        async with self._sessions.begin() as db:
            account = await self._account(db, "delete", who, now)
            if account.status == "deleting":
                raise Refused("This account is already being deleted.")
            account.status = "deleting"
            await sign_out_everywhere(db, account.account_id, "deleted", now)
            return account

    async def reports(self, now: datetime) -> list[Reported]:
        """The open ones, for each account together. Whom the most people reported comes first."""
        async with self._sessions.begin() as db:
            self._write_down(db, "reports", None, now)
            opened: dict[uuid.UUID, list[m.AccountReport]] = {}
            for one in await db.scalars(select(m.AccountReport).where(m.AccountReport.status == "open")):
                opened.setdefault(one.reported_id, []).append(one)
            found = [await _reported(db, account_id, about) for account_id, about in opened.items()]
        return sorted(found, key=lambda one: (one.people, one.last), reverse=True)

    async def close_reports(self, who: str, now: datetime) -> m.AccountRow:
        """The team looked, and the account stays open."""
        async with self._sessions.begin() as db:
            account = await self._account(db, "close-reports", who, now)
            if not await _close_reports(db, account.account_id, now):
                raise Refused("There is no open report about this account.")
            return account

    async def _account(self, db: AsyncSession, command: str, who: str, now: datetime) -> m.AccountRow:
        """By its id or by its email."""
        try:
            found = m.AccountRow.account_id == uuid.UUID(who)
        except ValueError:
            found = m.AccountRow.email == who.strip().lower()
        account = await db.scalar(select(m.AccountRow).where(found).with_for_update())
        if account is None:
            raise Refused("There is no such account.")
        self._write_down(db, command, account.account_id, now)
        return account

    def _write_down(self, db: AsyncSession, command: str, target: uuid.UUID | None, now: datetime) -> None:
        # A hash, because this list lives longer than the account.
        hashed = None if target is None else account_hash(self._settings, target)
        db.add(m.AdminAction(member=self._member, command=command, target_hash=hashed, at=now))


async def _close_reports(db: AsyncSession, account_id: uuid.UUID, now: datetime) -> int:
    opened = (m.AccountReport.reported_id == account_id, m.AccountReport.status == "open")
    closed = await db.execute(update(m.AccountReport).where(*opened).values(status="closed", closed_at=now))
    return closed.rowcount


async def _reported(db: AsyncSession, account_id: uuid.UUID, about: list[m.AccountReport]) -> Reported:
    chats = select(m.Conversation.conversation_id).where(
        or_(m.Conversation.account_a_id == account_id, m.Conversation.account_b_id == account_id)
    )
    warned = select(func.count(m.DecisionRow.conversation_id.distinct())).where(
        m.DecisionRow.conversation_id.in_(chats),
        m.DecisionRow.viewer_account_id != account_id,
        m.DecisionRow.level.in_(("WARN", "HELP_NOW")),
    )
    return Reported(
        account=await db.get_one(m.AccountRow, account_id),
        reports=len(about),
        people=len({one.reporter_id for one in about}),
        last=max(one.at for one in about),
        reasons=dict(Counter(one.reason for one in about if one.kind == "person").most_common()),
        missed=sum(one.kind == "missed_scam" for one in about),
        warned=await db.scalar(warned) or 0,
        chats=await db.scalar(select(func.count()).select_from(chats.subquery())) or 0,
    )


def _site(typed: str) -> str:
    """`bank.com.eg`: the name that somebody can own, without the parts before it."""
    site = typed.strip().lower()
    if not _SITE.fullmatch(site):
        raise Refused(f"Write only the name of the site, such as bank.com.eg, and not: {typed}")
    own = _SUFFIXES.privatesuffix(site)
    if own is None:
        raise Refused(f"Nobody owns {site}: many sites end with it.")
    if own != site:
        raise Refused(f"Write {own}. It includes {site}.")
    return site
