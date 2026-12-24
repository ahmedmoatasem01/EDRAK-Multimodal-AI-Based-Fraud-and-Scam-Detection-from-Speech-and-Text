"""The test database answers. Without EDRAK_TEST_DATABASE_URL it is skipped on a laptop, but never in CI."""

import asyncio
import os

import pytest
from sqlalchemy import text
from sqlalchemy.ext.asyncio import create_async_engine

URL = os.environ.get("EDRAK_TEST_DATABASE_URL")


@pytest.mark.skipif(not URL and not os.environ.get("CI"), reason="EDRAK_TEST_DATABASE_URL is not set")
def test_postgresql_18_answers():
    assert URL, "CI must set EDRAK_TEST_DATABASE_URL"

    async def version() -> int:
        engine = create_async_engine(URL)
        try:
            async with engine.connect() as connection:
                return int((await connection.execute(text("SHOW server_version_num"))).scalar_one())
        finally:
            await engine.dispose()

    assert asyncio.run(version()) // 10000 == 18
