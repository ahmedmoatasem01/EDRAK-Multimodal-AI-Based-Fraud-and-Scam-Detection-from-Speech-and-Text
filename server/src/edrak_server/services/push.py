"""Wakes a phone that is not connected (rule R5). A push holds one fixed line and ids: no name and no text.

It is sent when a message did not reach the phone. A phone that is connected gets the message itself. When it does not
say that it saved it, the connection is probably dead, as after the phone lost its network, and the push follows a
little later. Pushes wait in memory only: after a restart of the server the phones connect again by themselves.
"""

import asyncio
import logging
import time
import uuid
from collections.abc import Callable
from dataclasses import dataclass
from typing import Literal, Protocol

from sqlalchemy import exists, select, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.logging import log
from edrak_server.services.live import Live

# Many messages at once are one sound. The line on the screen is the same anyway.
_QUIET_S = 10
# When the service of Google or Apple is busy.
_AGAIN_AFTER_S = (2, 8)


@dataclass(frozen=True)
class Push:
    line: Literal["New message"]
    kind: Literal["message"]
    conversation_id: uuid.UUID

    def ids(self) -> dict[str, str]:
        return {"type": self.kind, "conversation_id": str(self.conversation_id)}


class AddressGone(Exception):
    """The app was taken off the phone, or it has a new address."""


class Busy(Exception):
    """Later it may work."""


class Sender(Protocol):
    async def send(self, address: str, push: Push) -> None:
        """Raises [AddressGone], [Busy], or anything else when it will never work."""

    async def close(self) -> None: ...


class Pushes:
    def __init__(
        self,
        sessions: async_sessionmaker[AsyncSession],
        settings: Settings,
        live: Live,
        senders: dict[str, Sender],
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        """[senders] by platform. Without one, phones of that kind get no push."""
        self._sessions = sessions
        self._after_s = settings.push_after_s
        self._live = live
        self.senders = senders
        self._clock = clock
        self._last: dict[tuple[uuid.UUID, uuid.UUID], float] = {}
        self._running: set[asyncio.Task[None]] = set()

    def message_for(self, account_id: uuid.UUID, conversation_id: uuid.UUID, event_id: uuid.UUID) -> None:
        """Nobody waits for it: the message is stored already."""
        if not self.senders:
            return
        task = asyncio.create_task(self._message(account_id, conversation_id, event_id))
        self._running.add(task)
        task.add_done_callback(self._running.discard)

    def is_back(self, account_id: uuid.UUID) -> None:
        """The person looked at the app. The next message makes a sound again."""
        self._last = {key: at for key, at in self._last.items() if key[0] != account_id}

    async def close(self) -> None:
        for task in self._running:
            task.cancel()
        for sender in self.senders.values():
            await sender.close()

    async def _message(self, account_id: uuid.UUID, conversation_id: uuid.UUID, event_id: uuid.UUID) -> None:
        try:
            if self._live.is_here(account_id):
                await asyncio.sleep(self._after_s)
            # Also when it was blocked or fetched in the meantime.
            if not await self._waits(account_id, event_id) or self._is_quiet(account_id, conversation_id):
                return
            await self._send(account_id, Push("New message", "message", conversation_id))
        except Exception as error:
            log("push_failed", level=logging.ERROR, error=error, account_id=account_id)

    async def _waits(self, account_id: uuid.UUID, event_id: uuid.UUID) -> bool:
        item = m.QueueItem
        waiting = exists().where(
            item.event_id == event_id,
            item.recipient_account_id == account_id,
            # A decision about it that still waits is no new message.
            item.kind == "message",
            item.delivered_at.is_(None),
        )
        async with self._sessions() as db:
            return bool(await db.scalar(select(waiting)))

    def _is_quiet(self, account_id: uuid.UUID, conversation_id: uuid.UUID) -> bool:
        now = self._clock()
        self._last = {key: at for key, at in self._last.items() if now - at < _QUIET_S}
        key = (account_id, conversation_id)
        if key in self._last:
            return True
        self._last[key] = now
        return False

    async def _send(self, account_id: uuid.UUID, push: Push) -> None:
        async with self._sessions() as db:
            phone = (
                await db.execute(
                    select(m.Device.platform, m.Device.push_token)
                    .join(m.AccountRow, m.AccountRow.account_id == m.Device.account_id)
                    .where(
                        m.Device.account_id == account_id,
                        m.Device.active,
                        m.Device.push_token.is_not(None),
                        m.AccountRow.status == "active",
                    )
                )
            ).one_or_none()
        sender = self.senders.get(phone.platform) if phone else None
        if phone is None or sender is None:
            return
        for wait in (*_AGAIN_AFTER_S, None):
            try:
                await sender.send(phone.push_token, push)
                return
            except AddressGone:
                async with self._sessions.begin() as db:
                    old = m.Device.push_token == phone.push_token
                    await db.execute(update(m.Device).where(old).values(push_token=None))
                return
            except Busy:
                if wait is None:
                    raise
                await asyncio.sleep(wait)
