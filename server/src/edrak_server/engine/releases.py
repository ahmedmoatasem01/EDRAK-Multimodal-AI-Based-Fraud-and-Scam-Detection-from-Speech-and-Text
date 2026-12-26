"""The release (contract `release`, I9): the names of all parts that make a decision. Every decision names its release.

Until task 9.4 brings releases as folders, the parts are those of this program. A program with other parts makes a new
release when it starts, and the one before it is its parent.
"""

import hashlib
import json
from dataclasses import dataclass
from datetime import datetime

from edrak_ai.registry import Slots
from sqlalchemy import func, select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.logging import log

from . import masking

RULE_PACK = "universal@1.2"  # reference/edrak_floor.py
_ONE_AT_A_TIME = 0x4544524B  # any fixed number, for the lock


@dataclass(frozen=True)
class Cutoffs:
    """From which probability on something counts (rule L3)."""

    asks: float = 0.5
    mentions: float = 0.5
    updates: float = 0.5
    tactics: float = 0.5
    marketing: float = 0.5


CUTOFFS_NAME = "floor-p1-p24@1.2"
CUTOFFS = Cutoffs()


def components(slots: Slots) -> dict[str, str | None]:
    """As the contract has them. Names and versions only."""
    notes, calls = _named(slots.speech_notes), _named(slots.speech_calls)
    return {
        "s1_model": _named(slots.text),
        "tokenizer": getattr(slots.text, "tokenizer", None) or "none",
        "thresholds": CUTOFFS_NAME,
        "rule_pack": RULE_PACK,
        "memory_snapshot": None,
        "recogniser": notes if notes == calls else f"{notes} + {calls}",
        "masking_rules": masking.VERSION,
        "url_model": _named(slots.links),
    }


def _named(slot: object) -> str:
    version = getattr(slot, "version", None)
    name: str = slot.name  # type: ignore[attr-defined]
    return f"{name}@{version}" if version else name


def release_id_of(parts: dict[str, str | None]) -> str:
    """The same parts always give the same id."""
    return "r-" + hashlib.sha256(json.dumps(parts, sort_keys=True).encode()).hexdigest()[:10]


async def put_into_use(sessions: async_sessionmaker[AsyncSession], slots: Slots, now: datetime) -> str:
    """Makes the release of this program the active one, and gives back its id."""
    parts = components(slots)
    release_id = release_id_of(parts)
    async with sessions.begin() as db:
        await db.execute(select(func.pg_advisory_xact_lock(_ONE_AT_A_TIME)))
        before = await db.scalar(select(m.Release.release_id).where(m.Release.active))
        if before == release_id:
            return release_id
        checked = slots.learning.check_release({"release_id": release_id, "components": parts})
        await db.execute(update(m.Release).where(m.Release.active).values(active=False))
        new = insert(m.Release).values(
            release_id=release_id,
            parent_release_id=before,
            components=parts,
            guardian_result={"verdict": checked.verdict, "checks": list(checked.checks)},
            active=True,
            created_at=now,
        )
        # The program before the last one comes back: its row is there already.
        await db.execute(new.on_conflict_do_update(index_elements=["release_id"], set_={"active": True}))
    log("release_in_use", release_id=release_id, parent=before)
    return release_id


def as_contract(row: m.Release) -> dict:
    return {
        "schema": "edrak.release/1",
        "release_id": row.release_id,
        "created_at": row.created_at.isoformat(),
        "parent_release": row.parent_release_id,
        "components": row.components,
        "guardian": row.guardian_result,
        "active": row.active,
    }
