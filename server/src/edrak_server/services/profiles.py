"""What a person decides about their own account."""

import uuid
from datetime import datetime

from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.errors import ApiError
from edrak_server.services.tokens import Who, sign_out_everywhere


class Profiles:
    def __init__(self, sessions: async_sessionmaker[AsyncSession]) -> None:
        self._sessions = sessions

    async def of(self, me: Who) -> dict:
        async with self._sessions() as db:
            return _shown(await db.get_one(m.AccountRow, me.account_id))

    async def change_name(self, me: Who, name: str) -> dict:
        async with self._sessions.begin() as db:
            account = await db.get_one(m.AccountRow, me.account_id)
            account.display_name = name
            return _shown(account)

    async def agree(self, me: Who, version: str, now: datetime) -> dict:
        """Only for people of 18 or older, and the phone says so in the same request."""
        async with self._sessions.begin() as db:
            account = await db.get_one(m.AccountRow, me.account_id)
            account.age_confirmed_at = account.age_confirmed_at or now
            # The first yes to a text counts. Sending it again does not make it younger.
            if account.consent_version != version:
                account.consent_version, account.consent_at = version, now
            return _shown(account)

    async def save_addresses(self, me: Who, push: str | None, voip: str | None, *, full_screen_ok: bool) -> None:
        async with self._sessions.begin() as db:
            # The phone may have belonged to somebody else before, and that person's pushes must not come here.
            for column, value in ((m.Device.push_token, push), (m.Device.voip_token, voip)):
                if value is not None:
                    await db.execute(update(m.Device).where(column == value).values({column: None}))
            # Only while this phone is the active one: a late request must not bring the pushes back to an old phone.
            await db.execute(
                update(m.Device)
                .where(m.Device.account_id == me.account_id, m.Device.device_id == me.device_id, m.Device.active)
                .values(push_token=push, voip_token=voip, full_screen_ok=full_screen_ok)
            )

    async def need_member(self, account_id: uuid.UUID) -> None:
        """Nobody reaches other people before the consent, the age and the name are there."""
        async with self._sessions() as db:
            account = await db.get_one(m.AccountRow, account_id)
        if not joined(account):
            raise ApiError(403, "join_first")

    async def delete(self, me: Who, now: datetime) -> None:
        """Step 1 of rule R9: at once. The rows follow with the job of phase 8."""
        async with self._sessions.begin() as db:
            account = await db.get_one(m.AccountRow, me.account_id, with_for_update=True)
            account.status = "deleting"
            await sign_out_everywhere(db, me.account_id, "deleted", now)


def joined(account: m.AccountRow) -> bool:
    return account.consent_at is not None and account.age_confirmed_at is not None and account.display_name != ""


def _shown(account: m.AccountRow) -> dict:
    return {
        "account_id": account.account_id,
        "display_name": account.display_name,
        "verified_business": account.verified_business,
        "status": account.status,
        "consent_version": account.consent_version,
    }
