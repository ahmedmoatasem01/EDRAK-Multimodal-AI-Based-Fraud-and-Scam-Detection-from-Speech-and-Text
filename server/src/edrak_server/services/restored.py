"""After a backup was put back (task 8.3), before the server starts again. `infra/backup/restore.sh` calls it.

- Accounts that were deleted after the backup are deleted again (rule R9).
- What was open in that night is over: a call, and a message whose content is in no backup.
- The phones have seen higher numbers than this database knows. They keep the decision with the highest number, and put
  the messages in the order of theirs. So the next numbers start far above both.
"""

import re
import uuid
from collections.abc import Iterable
from datetime import UTC, datetime

from sqlalchemy import func, select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.services.deletion import Deletion, account_hash
from edrak_server.services.tokens import sign_out_everywhere

# More than anybody writes in the 30 days that a backup lives.
FAR = 1_000_000
_LINE = re.compile(r"([0-9a-f]{64}) ([0-9]{1,12})")


def read_list(lines: Iterable[str]) -> dict[bytes, datetime]:
    """The hashes of deleted accounts, one in each line with the time. Raises [ValueError] for anything else, because a
    list that is broken must not look like a short one."""
    found = {}
    for line in lines:
        if not line.strip():
            continue
        fits = _LINE.fullmatch(line.strip())
        if fits is None:
            raise ValueError
        found[bytes.fromhex(fits[1])] = datetime.fromtimestamp(int(fits[2]), UTC)
    return found


async def after_restore(
    sessions: async_sessionmaker[AsyncSession],
    settings: Settings,
    deletion: Deletion,
    deleted: dict[bytes, datetime],
    now: datetime,
) -> int:
    """Gives back how many accounts were deleted again."""
    async with sessions.begin() as db:
        for hashed, done_at in deleted.items():
            await db.execute(
                insert(m.DeletedAccount).values(account_hash=hashed, done_at=done_at).on_conflict_do_nothing()
            )
        known = set(await db.scalars(select(m.DeletedAccount.account_hash)))
        gone = [
            one for one in await db.scalars(select(m.AccountRow.account_id)) if account_hash(settings, one) in known
        ]
        await _close(db, gone, now)
        await _end_what_was_open(db, now)
        await _numbers(db)
    await deletion.run(now)
    async with sessions() as db:
        left = await db.scalar(select(func.count()).select_from(m.AccountRow).where(m.AccountRow.account_id.in_(gone)))
    if left:
        raise RuntimeError("an account that was deleted before is still there")
    return len(gone)


async def _close(db: AsyncSession, accounts: list[uuid.UUID], now: datetime) -> None:
    for one in accounts:
        await db.execute(update(m.AccountRow).where(m.AccountRow.account_id == one).values(status="deleting"))
        await sign_out_everywhere(db, one, "deleted", now)


async def _end_what_was_open(db: AsyncSession, now: datetime) -> None:
    await db.execute(
        update(m.Call).where(m.Call.state != "ended").values(state="ended", end_reason="failed", ended_at=now)
    )
    await db.execute(update(m.Event).where(m.Event.analysed_at.is_(None)).values(analysed_at=now))


async def _numbers(db: AsyncSession) -> None:
    await db.execute(update(m.Conversation).values(last_seq=m.Conversation.last_seq + FAR))
    last = (
        select(func.max(m.DecisionRow.decision_seq))
        .where(
            m.DecisionRow.conversation_id == m.ConversationMember.conversation_id,
            m.DecisionRow.viewer_account_id == m.ConversationMember.account_id,
        )
        .scalar_subquery()
    )
    number = func.greatest(m.ConversationMember.decision_seq, func.coalesce(last, 0)) + FAR
    await db.execute(update(m.ConversationMember).values(decision_seq=number))
