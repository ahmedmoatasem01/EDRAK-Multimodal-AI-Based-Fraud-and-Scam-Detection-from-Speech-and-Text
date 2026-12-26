"""The release (contract `release`, I9): the names of all parts that make a decision. Every decision names its release.

A program always has one release of its own, with a stand-in in every slot. The others are folders
(`edrak_ai.releases`). One is active: the database says which.
"""

from dataclasses import asdict, dataclass, field
from datetime import datetime
from functools import cached_property
from pathlib import Path
from types import ModuleType

from edrak_ai import releases as folders
from edrak_ai.interfaces import Json
from edrak_ai.models.text_onnx import KEEP_FROM
from edrak_ai.registry import Slots
from edrak_ai.releases import BadRelease
from sqlalchemy import func, select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.logging import log

from . import masking, rules

_ONE_AT_A_TIME = 0x4544524B  # any fixed number, for the lock


@dataclass(frozen=True)
class Cutoffs:
    """From which probability on something counts (rule L3)."""

    name: str = "floor-p1-p24@1.2"
    asks: float = 0.5
    mentions: float = 0.5
    updates: float = 0.5
    tactics: float = 0.5
    marketing: float = 0.5


CUTOFFS = Cutoffs()


@dataclass(frozen=True)
class InUse:
    """A release that is loaded."""

    release_id: str
    components: Json
    slots: Slots
    cutoffs: Cutoffs = CUTOFFS
    rules: ModuleType = field(default_factory=lambda: rules.pack(rules.DEFAULT))
    # Of a folder. The listener finds its speech model in the folder with the same name.
    folder: str | None = None
    speech: Json | None = None


def built_in(slots: Slots | None = None) -> InUse:
    """The release of this program itself."""
    slots = slots or Slots()
    components = folders.components_of(slots, asdict(CUTOFFS), rules.DEFAULT, masking.VERSION)
    return InUse(folders.release_id_of(components, asdict(CUTOFFS), {}), components, slots)


def cutoffs_of(given: Json) -> Cutoffs:
    """Raises [BadRelease]."""
    try:
        cutoffs = Cutoffs(**given)
        numbers = [value for name, value in asdict(cutoffs).items() if name != "name"]
        if given.keys() != asdict(cutoffs).keys() or not all(KEEP_FROM <= one < 1 for one in numbers):
            raise ValueError
    except (TypeError, ValueError) as error:
        raise BadRelease(f"The cut-offs need a name and five numbers from {KEEP_FROM} to below 1.") from error
    return cutoffs


class Releases:
    """All that this server can use."""

    def __init__(self, folder: str, *, only_real_text: bool = False) -> None:
        self._folder = Path(folder) if folder else None
        self.only_real_text = only_real_text

    @cached_property
    def own(self) -> InUse:
        return built_in()

    def folders(self) -> list[str]:
        there = sorted(self._folder.glob("r-*")) if self._folder else []
        return [one.name for one in there if one.is_dir()]

    def find(self, release_id: str) -> InUse:
        """Compares its files, and loads it. This takes a while. Raises [BadRelease]."""
        if release_id == self.own.release_id:
            return self.allowed(self.own)
        if release_id not in self.folders():
            raise BadRelease(f"There is no release {release_id}.")
        release = folders.read(self._folder / release_id)
        named = release.components
        if named["masking_rules"] != masking.VERSION:
            raise BadRelease(
                f"It needs the masking rules {named['masking_rules']}. This program has {masking.VERSION}."
            )
        cutoffs, pack = cutoffs_of(release.about["cutoffs"]), rules.pack(named["rule_pack"])
        try:
            slots = release.slots()
        except BadRelease:
            raise
        except Exception as error:
            raise BadRelease(f"{release_id} cannot be loaded: {type(error).__name__}: {error}") from error
        return self.allowed(InUse(release_id, named, slots, cutoffs, pack, release_id, release.speech))

    def allowed(self, one: InUse) -> InUse:
        """A pilot does not check with a stand-in by accident."""
        if self.only_real_text and one.slots.text.kind != "real":
            raise BadRelease(
                f"The text model of {one.release_id} is a stand-in. Choose a release with a real one, or set "
                "EDRAK_STAND_IN_TEXT=allow."
            )
        return one


async def active_id(sessions: async_sessionmaker[AsyncSession]) -> str | None:
    async with sessions() as db:
        return await db.scalar(select(m.Release.release_id).where(m.Release.active))


_ANY = "any"


async def put_into_use(
    sessions: async_sessionmaker[AsyncSession], one: InUse, now: datetime, *, instead_of: str | None = _ANY
) -> str | None:
    """Makes it the active one. Gives back the id of the one before. Raises [BadRelease].
    [instead_of]: only while this one is active. Another one is a newer choice of the team, and stays."""
    async with sessions.begin() as db:
        await db.execute(select(func.pg_advisory_xact_lock(_ONE_AT_A_TIME)))
        before = await db.scalar(select(m.Release.release_id).where(m.Release.active))
        if before == one.release_id or instead_of not in (_ANY, before):
            return before
        checked = one.slots.learning.check_release({"release_id": one.release_id, "components": one.components})
        if checked.verdict == "fail":
            raise BadRelease(f"The Guardian does not let {one.release_id} pass.")
        await db.execute(update(m.Release).where(m.Release.active).values(active=False))
        new = insert(m.Release).values(
            release_id=one.release_id,
            parent_release_id=before,
            components=one.components,
            guardian_result={"verdict": checked.verdict, "checks": list(checked.checks)},
            active=True,
            created_at=now,
        )
        # One that was in use before comes back: its row is there already.
        await db.execute(new.on_conflict_do_update(index_elements=["release_id"], set_={"active": True}))
    log("release_in_use", release_id=one.release_id)
    return before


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
