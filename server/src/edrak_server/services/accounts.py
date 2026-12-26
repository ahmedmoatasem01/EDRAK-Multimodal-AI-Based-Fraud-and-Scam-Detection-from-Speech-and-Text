"""Joining and signing in (rule R1)."""

import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta

from sqlalchemy import func, select, text, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.errors import ApiError
from edrak_server.services import crypto
from edrak_server.services.tokens import open_session

CODE_TIME = timedelta(minutes=10)
TRIES = 5
# How many codes one address gets. With five tries for each, somebody who does not own the address has 75 guesses a day
# at a million possible codes.
CODES = ((timedelta(hours=1), 5), (timedelta(days=1), 15))


@dataclass(frozen=True)
class Phone:
    device_id: uuid.UUID
    platform: str
    app_version: str


@dataclass(frozen=True)
class SignedIn:
    access: str
    refresh: str
    account_id: uuid.UUID
    is_new: bool


class Accounts:
    def __init__(self, sessions: async_sessionmaker[AsyncSession], settings: Settings) -> None:
        self._sessions = sessions
        self._settings = settings

    async def new_code(self, email: str, now: datetime) -> str:
        """The same for an address with and without an account."""
        async with self._sessions.begin() as db:
            await _one_at_a_time(db, email)
            for time, most in CODES:
                sent = list(
                    await db.scalars(
                        select(m.EmailCode.created_at)
                        .where(m.EmailCode.email == email, m.EmailCode.created_at > now - time)
                        .order_by(m.EmailCode.created_at)
                    )
                )
                if len(sent) >= most:
                    raise _too_many(sent[-most] + time - now)
            code = crypto.new_code()
            db.add(
                m.EmailCode(
                    email=email, code_hash=self._hash_code(email, code), created_at=now, expires_at=now + CODE_TIME
                )
            )
            return code

    async def verify(self, email: str, code: str, invite: str | None, phone: Phone, now: datetime) -> SignedIn:
        async with self._sessions() as db:
            await _one_at_a_time(db, email)
            # Only the newest code counts.
            row = await db.scalar(
                select(m.EmailCode).where(m.EmailCode.email == email).order_by(m.EmailCode.created_at.desc()).limit(1)
            )
            if row is None:
                raise ApiError(400, "code_wrong")
            if row.used_at is not None or row.expires_at <= now:
                raise ApiError(400, "code_expired")
            if row.attempts >= TRIES:
                raise _too_many(row.expires_at - now)
            if not crypto.same(row.code_hash, self._hash_code(email, code)):
                row.attempts += 1
                await db.commit()
                raise ApiError(400, "code_wrong")
            account_id, is_new = await self._account(db, email, invite, now)
            # Only now: with "invite_needed" the phone comes again with the same code.
            row.used_at = now
            signed_in = await self._sign_in(db, account_id, is_new, phone, now)
            await db.commit()
            return signed_in

    async def from_google(self, email: str, subject: str, invite: str | None, phone: Phone, now: datetime) -> SignedIn:
        """The address decides, as with a code: it is how other people find this person. When Google sends a new
        address of somebody we know, `subject` still finds the account, and its address stays."""
        async with self._sessions.begin() as db:
            await _one_at_a_time(db, email)
            await _one_at_a_time(db, subject)
            known = await db.scalar(select(m.AccountRow).where(m.AccountRow.google_sub == subject))
            has_address = await db.scalar(select(m.AccountRow.account_id).where(m.AccountRow.email == email))
            if known is not None and has_address is None:
                email = known.email
            account_id, is_new = await self._account(db, email, invite, now)
            if known is None or known.account_id != account_id:
                if known is not None:
                    known.google_sub = None
                    await db.flush()
                await db.execute(
                    update(m.AccountRow).where(m.AccountRow.account_id == account_id).values(google_sub=subject)
                )
            return await self._sign_in(db, account_id, is_new, phone, now)

    async def _account(self, db: AsyncSession, email: str, invite: str | None, now: datetime) -> tuple[uuid.UUID, bool]:
        account = await db.scalar(select(m.AccountRow).where(m.AccountRow.email == email))
        if account is not None:
            if account.status != "active":
                raise ApiError(403, "deleted" if account.status == "deleting" else "suspended")
            return account.account_id, False
        if invite is None:
            raise ApiError(403, "invite_needed")
        account_id = uuid.uuid4()
        db.add(m.AccountRow(account_id=account_id, email=email, created_at=now))
        await db.flush()
        used = await db.execute(
            update(m.Invite)
            .where(
                m.Invite.code_hash == self.hash_invite(invite), m.Invite.used_at.is_(None), m.Invite.expires_at > now
            )
            .values(used_by=account_id, used_at=now)
        )
        if used.rowcount != 1:
            raise ApiError(403, "invite_wrong")
        return account_id, True

    async def _sign_in(
        self, db: AsyncSession, account_id: uuid.UUID, is_new: bool, phone: Phone, now: datetime
    ) -> SignedIn:
        """One active phone for each account: the others are signed out."""
        await db.execute(update(m.Device).where(m.Device.account_id == account_id).values(active=False))
        await db.execute(
            update(m.Session)
            .where(m.Session.account_id == account_id, m.Session.revoked_at.is_(None))
            .values(revoked_at=now, revoked_why="other_phone")
        )
        known = {"platform": phone.platform, "app_version": phone.app_version, "active": True}
        await db.execute(
            insert(m.Device)
            .values(account_id=account_id, device_id=phone.device_id, created_at=now, **known)
            .on_conflict_do_update(index_elements=["account_id", "device_id"], set_=known)
        )
        access, refresh = await open_session(db, self._settings, account_id, phone.device_id, now)
        return SignedIn(access, refresh, account_id, is_new)

    def _hash_code(self, email: str, code: str) -> bytes:
        return crypto.keyed_hash(self._settings.hash_key, "code", email, code)

    def hash_invite(self, invite: str) -> bytes:
        return crypto.keyed_hash(self._settings.hash_key, "invite", crypto.plain_invite(invite))


async def _one_at_a_time(db: AsyncSession, email: str) -> None:
    """Two requests for one address wait for each other until the end of the transaction. Otherwise many at once could
    get more codes or more tries than there are."""
    await db.execute(select(func.pg_advisory_xact_lock(func.hashtextextended(email, text("0")))))


def _too_many(wait: timedelta) -> ApiError:
    return ApiError(429, "too_many_tries", retry_after_s=max(1, round(wait.total_seconds())))
