"""Calls (rule R2)."""

import uuid

from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.errors import ApiError
from edrak_server.services.livekit import Rooms

# Both have accepted the notice.
_OPEN_DOOR = ("connecting", "connected")


class Calls:
    def __init__(self, sessions: async_sessionmaker[AsyncSession], rooms: Rooms) -> None:
        self._sessions = sessions
        self._rooms = rooms

    async def token(self, me: uuid.UUID, call_id: uuid.UUID) -> str:
        """The way into the room, only for the two people of this call, and only while it runs."""
        async with self._sessions() as db:
            call = await _mine(db, me, call_id)
            if call.state not in _OPEN_DOOR:
                raise ApiError(409, "not_now")
            return self._rooms.phone_token(call_id, me)


async def _mine(db: AsyncSession, me: uuid.UUID, call_id: uuid.UUID) -> m.Call:
    """Somebody else's call is the same as no call."""
    call = await db.scalar(
        select(m.Call).where(m.Call.call_id == call_id, or_(m.Call.caller_id == me, m.Call.callee_id == me))
    )
    if call is None:
        raise ApiError(404, "not_found")
    return call
