"""Wakes a phone that is not connected (rule R5). A push holds one fixed line and ids: no name and no text.

It is sent when a message did not reach the phone. A phone that is connected gets the message itself. When it does not
say that it saved it, the connection is probably dead, as after the phone lost its network, and the push follows a
little later. Pushes wait in memory only: after a restart of the server the phones connect again by themselves.

A warning has a line of its own. It stays until the person looks: a next message must not take its place.
"""

import asyncio
import logging
import time
import uuid
from collections.abc import Callable, Coroutine
from dataclasses import dataclass, field
from typing import Any, Literal, Protocol
from weakref import WeakValueDictionary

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
# So long a phone rings (rule R2).
RING_S = 45


@dataclass(frozen=True)
class Push:
    line: Literal["New message", "Check this chat before you reply", "Missed call", "EDRAK call"]
    kind: Literal["message", "warning", "missed_call", "call"]
    conversation_id: uuid.UUID
    # Only for a call that rings. The token can read this call and decline it, nothing else.
    call_id: uuid.UUID | None = None
    ring_token: str | None = field(default=None, repr=False)

    def ids(self) -> dict[str, str]:
        ids = {"type": self.kind, "conversation_id": str(self.conversation_id)}
        if self.call_id is None or self.ring_token is None:
            return ids
        return ids | {"call_id": str(self.call_id), "ring_token": self.ring_token}

    def place(self) -> str:
        """One line on the screen for the messages of a chat, and one for its calls: a missed call never takes the place
        of a warning."""
        return f"call-{self.conversation_id}" if self.kind == "missed_call" else str(self.conversation_id)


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
        # The chats with a warning that this person has not seen.
        self._warned: set[tuple[uuid.UUID, uuid.UUID]] = set()
        # One after the other for each person, so that "New message" never comes after the warning about it.
        self._turns: WeakValueDictionary[uuid.UUID, asyncio.Lock] = WeakValueDictionary()
        self._running: set[asyncio.Task[None]] = set()

    def message_for(self, account_id: uuid.UUID, conversation_id: uuid.UUID, event_id: uuid.UUID) -> None:
        """Nobody waits for it: the message is stored already."""
        self._start(account_id, conversation_id, event_id, "message")

    def warning_for(self, account_id: uuid.UUID, conversation_id: uuid.UUID, event_id: uuid.UUID) -> None:
        """A decision about this event has a sound."""
        self._start(account_id, conversation_id, event_id, "decision")

    def missed_call(self, account_id: uuid.UUID, conversation_id: uuid.UUID, item_id: uuid.UUID) -> None:
        self._start(account_id, conversation_id, item_id, "call")

    def ring(self, account_id: uuid.UUID, push: Push, rings: Callable[[], bool]) -> None:
        """Lets a phone ring, also one that is connected: nobody knows whether that connection still lives, and it
        knows a call that it rings for already. [rings]: whether it is still worth it."""
        self._run(self._ring(account_id, push, rings))

    def _start(self, account_id: uuid.UUID, conversation_id: uuid.UUID, event_id: uuid.UUID, kind: str) -> None:
        self._run(self._push(account_id, conversation_id, event_id, kind))

    def _run(self, work: Coroutine[Any, Any, None]) -> None:
        if not self.senders:
            work.close()
            return
        task = asyncio.create_task(work)
        self._running.add(task)
        task.add_done_callback(self._running.discard)

    async def _ring(self, account_id: uuid.UUID, push: Push, rings: Callable[[], bool]) -> None:
        try:
            await self._send(account_id, push, rings)
        except Exception as error:
            log("push_failed", level=logging.ERROR, error=error, account_id=account_id)

    def is_back(self, account_id: uuid.UUID) -> None:
        """The person looked at the app. The next message makes a sound again."""
        self._last = {key: at for key, at in self._last.items() if key[0] != account_id}
        self._warned = {key for key in self._warned if key[0] != account_id}

    async def close(self) -> None:
        for task in self._running:
            task.cancel()
        for sender in self.senders.values():
            await sender.close()

    async def _push(self, account_id: uuid.UUID, conversation_id: uuid.UUID, event_id: uuid.UUID, kind: str) -> None:
        key = (account_id, conversation_id)
        try:
            if self._live.is_here(account_id):
                await asyncio.sleep(self._after_s)
            async with self._turns.setdefault(account_id, asyncio.Lock()):
                # Also when it was blocked or fetched in the meantime.
                if not await self._waits(account_id, event_id, kind):
                    return
                if kind == "call":
                    await self._send(account_id, Push("Missed call", "missed_call", conversation_id))
                    return
                quiet = self._is_quiet(key)
                if kind == "decision":
                    self._warned.add(key)
                elif quiet:
                    return
                if key in self._warned:
                    await self._send(account_id, Push("Check this chat before you reply", "warning", conversation_id))
                else:
                    await self._send(account_id, Push("New message", "message", conversation_id))
        except Exception as error:
            log("push_failed", level=logging.ERROR, error=error, account_id=account_id)

    async def _waits(self, account_id: uuid.UUID, event_id: uuid.UUID, kind: str) -> bool:
        item = m.QueueItem
        waiting = exists().where(
            # A call has no event of its own. Its item says it all.
            (item.item_id if kind == "call" else item.event_id) == event_id,
            item.recipient_account_id == account_id,
            # A decision about it that still waits is no new message.
            item.kind == kind,
            item.delivered_at.is_(None),
        )
        async with self._sessions() as db:
            return bool(await db.scalar(select(waiting)))

    def _is_quiet(self, key: tuple[uuid.UUID, uuid.UUID]) -> bool:
        now = self._clock()
        self._last = {key: at for key, at in self._last.items() if now - at < _QUIET_S}
        if key in self._last:
            return True
        self._last[key] = now
        return False

    async def _send(self, account_id: uuid.UUID, push: Push, wanted: Callable[[], bool] = lambda: True) -> None:
        async with self._sessions() as db:
            phone = (
                await db.execute(
                    select(m.Device.platform, m.Device.push_token, m.Device.voip_token)
                    .join(m.AccountRow, m.AccountRow.account_id == m.Device.account_id)
                    .where(
                        m.Device.account_id == account_id,
                        m.Device.active,
                        m.AccountRow.status == "active",
                    )
                )
            ).one_or_none()
        sender = self.senders.get(phone.platform) if phone else None
        if phone is None or sender is None:
            return
        # An iPhone has a second address, only for calls.
        column = m.Device.voip_token if push.kind == "call" and phone.platform == "ios" else m.Device.push_token
        address = getattr(phone, column.key)
        if address is None:
            return
        for wait in (*_AGAIN_AFTER_S, None):
            if not wanted():
                return
            try:
                await sender.send(address, push)
                return
            except AddressGone:
                async with self._sessions.begin() as db:
                    await db.execute(update(m.Device).where(column == address).values({column: None}))
                return
            except Busy:
                if wait is None:
                    raise
                await asyncio.sleep(wait)
