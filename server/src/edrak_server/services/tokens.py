"""Tokens (rule R1).

The access token lives 15 minutes. The refresh token lives 30 days and is used once: each use gives a new one. Somebody
who copied it cannot stay unseen, because then two phones use the same one, and the later one comes with an old token.
That signs the account out.

An answer can get lost on the way, and then the phone comes again with the old token. For 60 seconds it gets the same
answer again. The new token is calculated from the old one with the server's key, so it does not have to be saved.
"""

import base64
import secrets
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta

import jwt
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.errors import ApiError
from edrak_server.services import crypto

ACCESS_TIME = timedelta(minutes=15)
REFRESH_TIME = timedelta(days=30)
# A call rings for 45 seconds. After that the phone still asks how it ended.
RING_TIME = timedelta(minutes=2)
LOST_ANSWER_TIME = timedelta(seconds=60)
_METHOD = "HS256"


@dataclass(frozen=True)
class Who:
    account_id: uuid.UUID
    device_id: uuid.UUID
    session_id: uuid.UUID


def signed_out(why: str) -> ApiError:
    """`why` is one of `SIGNED_OUT`. The phone shows the page that belongs to it."""
    return ApiError(401, why)


async def open_session(
    db: AsyncSession, settings: Settings, account_id: uuid.UUID, device_id: uuid.UUID, now: datetime
) -> tuple[str, str]:
    """Gives the access and the refresh token of a new session."""
    secret = secrets.token_urlsafe(32)
    session = m.Session(
        session_id=uuid.uuid4(),
        account_id=account_id,
        device_id=device_id,
        refresh_hash=_hash(settings, secret),
        refreshed_at=now,
        expires_at=now + REFRESH_TIME,
    )
    db.add(session)
    await db.flush()
    return _access(settings, session, now), f"{session.session_id}.{secret}"


async def sign_out_everywhere(db: AsyncSession, account_id: uuid.UUID, why: str, now: datetime) -> None:
    """Every phone of the account. They get no more pushes."""
    await db.execute(
        update(m.Session)
        .where(m.Session.account_id == account_id, m.Session.revoked_at.is_(None))
        .values(revoked_at=now, revoked_why=why)
    )
    await db.execute(
        update(m.Device).where(m.Device.account_id == account_id).values(active=False, push_token=None, voip_token=None)
    )


class Tokens:
    def __init__(self, sessions: async_sessionmaker[AsyncSession], settings: Settings) -> None:
        self._sessions = sessions
        self._settings = settings

    async def renew(self, refresh: str, now: datetime) -> tuple[str, str]:
        async with self._sessions() as db:
            session, secret = await self._find(db, refresh)
            if session is None:
                raise signed_out("expired")
            _check(session, await db.get(m.AccountRow, session.account_id))
            if session.expires_at <= now:
                raise signed_out("expired")
            given = _hash(self._settings, secret)
            following = _following(self._settings, session.session_id, secret)
            if crypto.same(given, session.refresh_hash):
                session.previous_hash = given
                session.refresh_hash = _hash(self._settings, following)
                session.refreshed_at = now
                session.expires_at = now + REFRESH_TIME
            elif not self._answer_was_lost(session, given, now):
                session.revoked_at, session.revoked_why = now, "expired"
                await db.commit()
                raise signed_out("expired")
            access = _access(self._settings, session, now)
            await db.commit()
            return access, f"{session.session_id}.{following}"

    async def close(self, refresh: str, now: datetime) -> None:
        """Signing out. A token that is unknown or too old changes nothing, and the phone is not told."""
        async with self._sessions.begin() as db:
            session, secret = await self._find(db, refresh)
            if session is None or session.revoked_at is not None:
                return
            given = _hash(self._settings, secret)
            if not crypto.same(given, session.refresh_hash) and not self._answer_was_lost(session, given, now):
                return
            session.revoked_at, session.revoked_why = now, "expired"
            # A phone that is signed out gets no more pushes.
            await db.execute(
                update(m.Device)
                .where(m.Device.account_id == session.account_id, m.Device.device_id == session.device_id)
                .values(active=False, push_token=None, voip_token=None)
            )

    async def who(self, access: str, now: datetime) -> Who:
        """Asks the database each time, so a phone that was signed out is out at once and not after 15 minutes."""
        return await self._open_session(self.session_in(access, now))

    def session_in(self, access: str, now: datetime) -> uuid.UUID:
        """Only whether the server made this token and whether it is still good. Without the database."""
        try:
            claims = jwt.decode(
                access,
                self._settings.token_key,
                algorithms=[_METHOD],
                options={"require": ["sid", "use", "exp"], "verify_exp": False},
            )
            session_id, ends, use = uuid.UUID(claims["sid"]), int(claims["exp"]), claims["use"]
        except (jwt.PyJWTError, ValueError, TypeError, AttributeError) as error:
            raise ApiError(401, "signed_out") from error
        if use != "access" or ends <= now.timestamp():
            raise ApiError(401, "signed_out")
        return session_id

    def ring_token(self, account_id: uuid.UUID, call_id: uuid.UUID, now: datetime) -> str:
        """For a call push: a closed phone may have no access token ready. It can only read this call and decline it."""
        claims = {"use": "ring", "sub": str(account_id), "call": str(call_id), "exp": now + RING_TIME}
        return jwt.encode(claims, self._settings.token_key, algorithm=_METHOD)

    def rings_for(self, token: str, call_id: uuid.UUID, now: datetime) -> uuid.UUID | None:
        """Whose phone rings with this token. None when it is no such token, too old, or for another call."""
        try:
            claims = jwt.decode(
                token,
                self._settings.token_key,
                algorithms=[_METHOD],
                options={"require": ["sub", "call", "use", "exp"], "verify_exp": False},
            )
            fits = claims["use"] == "ring" and claims["call"] == str(call_id) and int(claims["exp"]) > now.timestamp()
            return uuid.UUID(claims["sub"]) if fits else None
        except (jwt.PyJWTError, ValueError, TypeError, AttributeError):
            return None

    async def still_in(self, who: Who) -> None:
        """For a live connection, which outlives its access token. Raises the reason when the sign-in has ended."""
        await self._open_session(who.session_id)

    async def _open_session(self, session_id: uuid.UUID) -> Who:
        async with self._sessions() as db:
            found = (
                await db.execute(
                    select(m.Session, m.AccountRow)
                    .join(m.AccountRow, m.AccountRow.account_id == m.Session.account_id)
                    .where(m.Session.session_id == session_id)
                )
            ).one_or_none()
        if found is None:
            raise signed_out("expired")
        session, account = found
        _check(session, account)
        return Who(session.account_id, session.device_id, session.session_id)

    async def _find(self, db: AsyncSession, refresh: str) -> tuple[m.Session | None, str]:
        """Two requests with one token wait for each other."""
        start, _, secret = refresh.partition(".")
        try:
            session_id = uuid.UUID(start)
        except ValueError:
            return None, ""
        return await db.get(m.Session, session_id, with_for_update=True), secret

    def _answer_was_lost(self, session: m.Session, given: bytes, now: datetime) -> bool:
        previous = session.previous_hash
        return previous is not None and crypto.same(given, previous) and now - session.refreshed_at <= LOST_ANSWER_TIME


def _check(session: m.Session, account: m.AccountRow) -> None:
    if account.status != "active":
        raise signed_out("suspended" if account.status == "suspended" else "deleted")
    if session.revoked_at is not None:
        raise signed_out(session.revoked_why)


def _access(settings: Settings, session: m.Session, now: datetime) -> str:
    # `use` keeps it apart from the other tokens of the server.
    claims = {"sid": str(session.session_id), "use": "access", "exp": now + ACCESS_TIME}
    return jwt.encode(claims, settings.token_key, _METHOD)


def _hash(settings: Settings, secret: str) -> bytes:
    return crypto.keyed_hash(settings.hash_key, "refresh", secret)


def _following(settings: Settings, session_id: uuid.UUID, secret: str) -> str:
    made = crypto.keyed_hash(settings.hash_key, "next_refresh", str(session_id), secret)
    return base64.urlsafe_b64encode(made).rstrip(b"=").decode()
