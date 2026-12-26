"""The sound of voice notes, while it waits for the phone of the other person. Each one is a file, always encrypted.

It is deleted when that phone says that it saved the sound and the engine is finished with it, whichever comes last.
The row goes first and the file after it. A file without a row, for example after a crash, is taken away by [clean].
"""

import asyncio
import logging
import os
import time
import uuid
from collections.abc import Iterable
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

from cryptography.exceptions import InvalidTag
from sqlalchemy import delete, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.logging import log
from edrak_server.services.crypto import KEY_ID_LENGTH
from edrak_server.services.keys import QueueKeys

# A file is written before its row. So a young file without a row is no mistake.
_YOUNG_S = 60 * 60


@dataclass(frozen=True)
class NewNote:
    """A sound that is stored already, and not yet sent."""

    note_id: uuid.UUID
    file_ref: str
    duration_s: float
    sha256: bytes


class Notes:
    def __init__(self, sessions: async_sessionmaker[AsyncSession], settings: Settings, keys: QueueKeys) -> None:
        self._sessions, self._keys = sessions, keys
        self._folder = Path(settings.note_dir)

    async def store(self, sound: bytes, duration_s: float, sha256: bytes) -> NewNote:
        note_id = uuid.uuid4()
        file_ref = uuid.uuid4().hex
        key_id, closed = self._keys.close(sound, _place(note_id))
        # The file begins with the id of its key.
        await asyncio.to_thread(self._write, file_ref, key_id.encode() + closed)
        return NewNote(note_id, file_ref, duration_s, sha256)

    def _write(self, file_ref: str, closed: bytes) -> None:
        self._folder.mkdir(parents=True, exist_ok=True)
        with (self._folder / file_ref).open("xb") as file:
            file.write(closed)
            file.flush()
            # The phone hears "accepted" after this, and then it may forget the note.
            os.fsync(file.fileno())

    async def sound(self, me: uuid.UUID, note_id: uuid.UUID, now: datetime) -> bytes | None:
        """Only for the person who gets it. None when it is not there, or not for [me]."""
        async with self._sessions() as db:
            file_ref = await db.scalar(
                _for(me, select(m.VoiceNote.file_ref)).where(
                    m.VoiceNote.note_id == note_id, m.VoiceNote.expires_at > now
                )
            )
        return None if file_ref is None else await self._open(note_id, file_ref)

    async def for_the_engine(self, event_id: uuid.UUID) -> bytes | None:
        """The sound of this event, in memory only. None when it is not there any more."""
        async with self._sessions() as db:
            row = await db.scalar(select(m.VoiceNote).where(m.VoiceNote.event_id == event_id))
        return None if row is None else await self._open(row.note_id, row.file_ref)

    async def _open(self, note_id: uuid.UUID, file_ref: str) -> bytes | None:
        try:
            closed = await asyncio.to_thread((self._folder / file_ref).read_bytes)
            key_id, closed = closed[:KEY_ID_LENGTH].decode("ascii", "replace"), closed[KEY_ID_LENGTH:]
            return self._keys.open(key_id, closed, _place(note_id))
        except (FileNotFoundError, InvalidTag) as error:
            log("note_unreadable", level=logging.ERROR, error=error, note_id=note_id)
            return None

    async def received(self, me: uuid.UUID, note_id: uuid.UUID, now: datetime) -> None:
        """The phone saved it. A second time, and for a note of somebody else, nothing happens."""
        async with self._sessions.begin() as db:
            found = (
                await db.execute(
                    _for(me, select(m.VoiceNote.event_id, m.VoiceNote.file_ref))
                    .where(m.VoiceNote.note_id == note_id)
                    .with_for_update(of=m.VoiceNote)
                )
            ).one_or_none()
            if found is None:
                return
            # Asked after the lock, so that an engine that finishes at this moment is seen here or sees this.
            finished = await db.scalar(select(m.Event.analysed_at).where(m.Event.event_id == found.event_id))
            if finished is None:
                mine = m.VoiceNote.note_id == note_id
                await db.execute(update(m.VoiceNote).where(mine).values(received_at=now))
                return
            await db.execute(delete(m.VoiceNote).where(m.VoiceNote.note_id == note_id))
        await self.remove([found.file_ref])

    async def analysed(self, db: AsyncSession, event_id: uuid.UUID) -> list[str]:
        """Belongs behind [Queue.analysed], in the same transaction. After it, its answer goes to [remove]."""
        mine = m.VoiceNote.event_id == event_id
        await db.execute(select(m.VoiceNote.note_id).where(mine).with_for_update())
        gone = delete(m.VoiceNote).where(mine, m.VoiceNote.received_at.is_not(None))
        return list(await db.scalars(gone.returning(m.VoiceNote.file_ref)))

    async def remove(self, files: Iterable[str]) -> None:
        for one in files:
            await asyncio.to_thread((self._folder / one).unlink, missing_ok=True)

    async def clean(self, now: datetime) -> int:
        """What nobody fetched in time, and files that belong to nothing. Gives back how many files."""
        async with self._sessions.begin() as db:
            await db.execute(delete(m.VoiceNote).where(m.VoiceNote.expires_at <= now))
        old = await asyncio.to_thread(self._old)
        async with self._sessions() as db:
            needed = set(await db.scalars(select(m.VoiceNote.file_ref)))
        lost = old - needed
        await self.remove(lost)
        return len(lost)

    def _old(self) -> set[str]:
        if not self._folder.is_dir():
            return set()
        before = time.time() - _YOUNG_S
        return {one.name for one in self._folder.iterdir() if one.is_file() and one.stat().st_mtime < before}


def _for(me: uuid.UUID, notes):
    """Notes that somebody else sent in a chat of [me]."""
    return (
        notes.join(m.Event, m.Event.event_id == m.VoiceNote.event_id)
        .join(m.Conversation, m.Conversation.conversation_id == m.Event.conversation_id)
        .where(
            m.Event.sender_account_id != me,
            or_(m.Conversation.account_a_id == me, m.Conversation.account_b_id == me),
        )
    )


def _place(note_id: uuid.UUID) -> bytes:
    """A file that is put in the place of another one does not open."""
    return b"note" + note_id.bytes
