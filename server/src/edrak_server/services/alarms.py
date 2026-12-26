"""Tells the team when something of the server does not work (task 10.1).

Every minute it looks. What is wrong twice in a row goes in one email to the mailbox of the team, again once a day while
it lasts, and once more when it was right five times in a row. Until then `/v1/health` says "trouble", for whoever looks
from outside: a machine that is dead, or that cannot send emails, cannot say so itself.

An email names the trouble and nothing else: no account, no address, no text.
"""

import asyncio
import logging
import shutil
from collections import deque
from collections.abc import Awaitable, Callable
from datetime import datetime, timedelta
from pathlib import Path

from sqlalchemy import exists, select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.logging import log

EVERY_S = 60
_WRONG_FOR, _RIGHT_FOR = 2, 5
_AGAIN = timedelta(days=1)
_WAITS_TOO_LONG = timedelta(minutes=10)
# One a day, a bit late now and then.
_BACKUP_OLD = timedelta(hours=26)
_LEAST_DISK, _LEAST_DISK_SHARE = 2 * 1024**3, 0.1
_ERRORS, _ERRORS_IN = 20, timedelta(hours=1)
_ANSWER_S = 20

# What the email says about each one, and what docs/RUNBOOK.md has a line for.
WORDS = {
    "database": "The database does not answer.",
    "checking": "Messages are not checked.",
    "waiting": "Messages wait for the check longer than 10 minutes.",
    "listener": "No listener is there, so calls and voice notes are not checked.",
    "calls": "LiveKit does not answer, so nobody can call.",
    "backup": "There is no backup of the last day.",
    "disk": "The disk is nearly full.",
    "email": "The last email could not be sent. Nobody can sign in without a code.",
    "errors": f"More than {_ERRORS} errors in the log in one hour.",
}

# True: it is wrong.
Look = Callable[[], Awaitable[bool]]


class CountsErrors(logging.Handler):
    """How many errors were written, and when. Nothing about them."""

    def __init__(self, now: Callable[[], datetime]) -> None:
        super().__init__(logging.ERROR)
        self._now = now
        self._at: deque[datetime] = deque(maxlen=_ERRORS + 1)

    def emit(self, record: logging.LogRecord) -> None:
        self._at.append(self._now())

    async def too_many(self) -> bool:
        return len(self._at) > _ERRORS and self._now() - self._at[0] <= _ERRORS_IN


class Alarms:
    def __init__(
        self,
        looks: dict[str, Look],
        tell: Callable[[list[str], list[str]], Awaitable[None]],
        now: Callable[[], datetime],
    ) -> None:
        """[tell] sends the email: what is wrong, and what is right again."""
        self._looks, self._tell, self._now = looks, tell, now
        self._wrong: dict[str, int] = {}
        self._told: dict[str, datetime] = {}
        self._right: dict[str, int] = {}

    @property
    def quiet(self) -> bool:
        return not self._told

    async def run(self) -> None:
        while True:
            await asyncio.sleep(EVERY_S)
            await self.look()

    async def look(self) -> None:
        # At once, so that one that does not answer does not keep the others waiting.
        found = await asyncio.gather(*(self._is_wrong(name, look) for name, look in self._looks.items()))
        wrong = {name for name, bad in zip(self._looks, found, strict=True) if bad}
        self._wrong = {name: self._wrong.get(name, 0) + 1 for name in wrong}
        self._right = {name: self._right.get(name, 0) + 1 for name in self._told.keys() - wrong}
        now, over = self._now(), sorted(name for name, times in self._right.items() if times >= _RIGHT_FOR)
        lasts = sorted(
            {name for name, times in self._wrong.items() if times >= _WRONG_FOR} | (self._told.keys() - set(over))
        )
        news = [name for name in lasts if name not in self._told or now - self._told[name] >= _AGAIN]
        for name in over:
            del self._told[name]
            log(f"alarm_over_{name}")
        if news:
            # All that is wrong goes into this email, so all of it was said now.
            self._told = dict.fromkeys(lasts, now)
            for name in news:
                log(f"alarm_{name}", level=logging.WARNING)
        if news or over:
            await self._tell(lasts, over)

    async def _is_wrong(self, name: str, look: Look) -> bool:
        try:
            async with asyncio.timeout(_ANSWER_S):
                return await look()
        except Exception as error:
            log(f"no_look_at_{name}", level=logging.WARNING, error=error)
            return True


async def database_is_away(sessions: async_sessionmaker[AsyncSession]) -> bool:
    async with sessions() as db:
        await db.execute(select(1))
    return False


async def messages_wait(sessions: async_sessionmaker[AsyncSession], now: datetime) -> bool:
    old = exists().where(m.Event.analysed_at.is_(None), m.Event.received_at <= now - _WAITS_TOO_LONG)
    try:
        async with sessions() as db:
            return bool(await db.scalar(select(old)))
    except Exception:
        # Then the alarm about the database says it.
        return False


def backup_is_old(mark: Path, started: datetime, now: datetime) -> bool:
    """The container of the backups touches [mark] after each one. A new machine gets half an hour for the first."""
    try:
        return now.timestamp() - mark.stat().st_mtime > _BACKUP_OLD.total_seconds()
    except FileNotFoundError:
        return now - started > timedelta(minutes=30)


def disk_is_full(folder: Path) -> bool:
    disk = shutil.disk_usage(folder)
    return disk.free < min(_LEAST_DISK, disk.total * _LEAST_DISK_SHARE)
