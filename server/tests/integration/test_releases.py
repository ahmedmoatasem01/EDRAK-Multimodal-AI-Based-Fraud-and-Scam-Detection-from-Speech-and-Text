"""Task 6.4: the first release row."""

import asyncio
from datetime import UTC, datetime

import golden_set as golden
from edrak_ai.registry import Slots
from edrak_server.db import models as m
from edrak_server.engine.releases import as_contract, put_into_use
from sqlalchemy import select
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

NOW = datetime(2026, 12, 25, tzinfo=UTC)


class OtherModel:
    name, version, kind = "other", "2", "real"

    def read(self, card, previous, open_requests):
        raise NotImplementedError


def test_one_release_is_in_use(database):
    async def run() -> None:
        engine = create_async_engine(database)
        sessions = async_sessionmaker(engine)
        try:
            # Two at the same moment, as when an old server still stops.
            first, again = await asyncio.gather(*(put_into_use(sessions, Slots(), NOW) for _ in range(2)))
            assert first == again
            second = await put_into_use(sessions, Slots(text=OtherModel()), NOW)
            assert second != first
            async with sessions() as db:
                rows = {row.release_id: row for row in await db.scalars(select(m.Release))}
            assert set(rows) == {first, second}
            assert (rows[first].active, rows[second].active) == (False, True)
            assert (rows[first].parent_release_id, rows[second].parent_release_id) == (None, first)
            for row in rows.values():
                assert not golden.problems("release", as_contract(row))
                assert row.guardian_result["verdict"] == "pending"
            # Back to the first one.
            assert await put_into_use(sessions, Slots(), NOW) == first
            async with sessions() as db:
                assert list(await db.scalars(select(m.Release.release_id).where(m.Release.active))) == [first]
        finally:
            await engine.dispose()

    asyncio.run(run())
