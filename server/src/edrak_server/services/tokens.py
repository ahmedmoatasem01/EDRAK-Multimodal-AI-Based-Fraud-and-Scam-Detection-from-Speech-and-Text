"""Tokens (rule R1): an access token for 15 minutes and a refresh token for 30 days."""

import secrets
import uuid
from datetime import datetime, timedelta

import jwt
from sqlalchemy.ext.asyncio import AsyncSession

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.services.crypto import keyed_hash

ACCESS_TIME = timedelta(minutes=15)
REFRESH_TIME = timedelta(days=30)
_METHOD = "HS256"


def make_access(settings: Settings, account_id: uuid.UUID, session_id: uuid.UUID, now: datetime) -> str:
    claims = {"sub": str(account_id), "sid": str(session_id), "exp": now + ACCESS_TIME}
    return jwt.encode(claims, settings.token_key, _METHOD)


def hash_refresh(settings: Settings, secret: str) -> bytes:
    return keyed_hash(settings.hash_key, "refresh", secret)


async def open_session(
    db: AsyncSession, settings: Settings, account_id: uuid.UUID, device_id: uuid.UUID, now: datetime
) -> tuple[str, str]:
    """Gives the access and the refresh token of a new session."""
    secret = secrets.token_urlsafe(32)
    session = m.Session(
        session_id=uuid.uuid4(),
        account_id=account_id,
        device_id=device_id,
        refresh_hash=hash_refresh(settings, secret),
        refreshed_at=now,
        expires_at=now + REFRESH_TIME,
    )
    db.add(session)
    await db.flush()
    return make_access(settings, account_id, session.session_id, now), f"{session.session_id}.{secret}"
