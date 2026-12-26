"""The live connections: who is there now, and what still has to go out to them.

They are in memory only. After a restart of the server every phone connects again by itself.
"""

import asyncio
import json
import uuid
from collections import deque
from collections.abc import Awaitable, Callable

from edrak_server.errors import ApiError
from edrak_server.services.tokens import Who

# Why the server closed a connection. The phone connects again after each of them, except after `signed_out`.
WRONG = 1008
TOO_LARGE = 1009
REPLACED = 4000
SIGNED_OUT = 4001
SILENT = 4002
TOO_SLOW = 4003

# These end a sign-in. The code `signed_out` only means that the access token is too old: the phone gets a new one.
_ENDS = {"other_phone", "suspended", "deleted", "expired"}

# A phone that takes nothing any more must not fill the memory. What matters waits in the database.
_MOST_WAITING = 1000


class Connection:
    def __init__(self, who: Who) -> None:
        self.who = who
        self.code: int | None = None
        self._waiting: deque[str] = deque()
        self._changed = asyncio.Event()
        # Something may wait in the queue. At the start always: nobody knows.
        self.news = asyncio.Event()
        self.news.set()
        # Items that are on their way, until the phone says that it saved them.
        self.on_the_way: set[uuid.UUID] = set()

    def send(self, message: dict) -> None:
        if self.code is not None:
            return
        if len(self._waiting) >= _MOST_WAITING:
            self._waiting.clear()
            self.end(TOO_SLOW)
            return
        self._waiting.append(json.dumps(message, ensure_ascii=False, separators=(",", ":")))
        self._changed.set()

    def end(self, code: int, last: dict | None = None) -> None:
        """Closes it after everything that waits, and [last], went out. The first reason counts."""
        if self.code is not None:
            return
        if last is not None:
            self.send(last)
        self.code = code
        self._changed.set()

    async def write(self, send: Callable[[str], Awaitable[None]]) -> int:
        """Sends what comes until the end. Gives back the reason."""
        while True:
            while self._waiting:
                await send(self._waiting.popleft())
            if self.code is not None:
                return self.code
            self._changed.clear()
            await self._changed.wait()


class Live:
    """One connection for each account, because one phone is active for each account."""

    def __init__(self, still_in: Callable[[Who], Awaitable[None]]) -> None:
        """[still_in] raises an [ApiError] when the sign-in of a phone has ended."""
        self._still_in = still_in
        self._here: dict[uuid.UUID, Connection] = {}

    async def enter(self, connection: Connection) -> None:
        """From now on it gets what is sent to its account. The one before it is closed."""
        account_id = connection.who.account_id
        before = self._here.get(account_id)
        self._here[account_id] = connection
        if before is not None:
            await self._look(before)
            before.end(REPLACED)
        # The sign-in may have ended between the check of the token and the line above.
        await self._look(connection)

    def leave(self, connection: Connection) -> None:
        if self._here.get(connection.who.account_id) is connection:
            del self._here[connection.who.account_id]

    def is_here(self, account_id: uuid.UUID) -> bool:
        return account_id in self._here

    def send(self, account_id: uuid.UUID, message: dict) -> bool:
        """False when the phone is not connected."""
        connection = self._here.get(account_id)
        if connection is None or connection.code is not None:
            return False
        connection.send(message)
        return connection.code is None

    def send_to_all(self, message: dict) -> None:
        for account_id in list(self._here):
            self.send(account_id, message)

    def news_for(self, account_id: uuid.UUID) -> None:
        """Something new waits in the queue. A phone that is not connected gets it later."""
        connection = self._here.get(account_id)
        if connection is not None:
            connection.news.set()

    async def check(self, account_id: uuid.UUID) -> None:
        """After something that can end a sign-in: the phone hears it at once."""
        connection = self._here.get(account_id)
        if connection is not None:
            await self._look(connection)

    async def _look(self, connection: Connection) -> None:
        try:
            await self._still_in(connection.who)
        except ApiError as error:
            connection.end(*refusal(error))


def refusal(error: ApiError) -> tuple[int, dict]:
    """This phone may not go on. How the connection is closed, and the last message, which says why."""
    if error.code in _ENDS:
        return SIGNED_OUT, {"type": "signed_out", "why": error.code}
    return WRONG, error_message(error.code, error.retry_after_s)


def error_message(code: str, retry_after_s: int = 0) -> dict:
    return {"type": "error", "error": {"code": code, "retry_after_s": retry_after_s}}
