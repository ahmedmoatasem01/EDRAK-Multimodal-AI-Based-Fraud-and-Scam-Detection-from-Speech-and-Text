"""A fresh database for each test that asks for one. It is made next to the one of EDRAK_TEST_DATABASE_URL and removed
afterwards, so the data of a laptop stays as it is. Without that variable these tests are skipped, but never in CI."""

import asyncio
import os
import uuid
from collections.abc import Callable, Iterator
from pathlib import Path

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import make_url, text
from sqlalchemy.ext.asyncio import create_async_engine

SERVER = Path(__file__).resolve().parent.parent
URL = os.environ.get("EDRAK_TEST_DATABASE_URL")


def _migrate(url: str, direction: str, revision: str) -> None:
    config = Config(toml_file=SERVER / "pyproject.toml")

    async def run() -> None:
        engine = create_async_engine(url)
        async with engine.begin() as connection:

            def go(plain) -> None:
                config.attributes["connection"] = plain
                getattr(command, direction)(config, revision)

            await connection.run_sync(go)
        await engine.dispose()

    asyncio.run(run())


def _admin(*statements: str) -> None:
    async def run() -> None:
        engine = create_async_engine(URL, isolation_level="AUTOCOMMIT")
        async with engine.connect() as connection:
            for statement in statements:
                await connection.execute(text(statement))
        await engine.dispose()

    asyncio.run(run())


def _address(name: str) -> str:
    return make_url(URL).set(database=name).render_as_string(hide_password=False)


def _need_database() -> None:
    if not URL:
        assert not os.environ.get("CI"), "CI must set EDRAK_TEST_DATABASE_URL"
        pytest.skip("EDRAK_TEST_DATABASE_URL is not set")


@pytest.fixture
def migrate() -> Callable[[str, str, str], None]:
    return _migrate


@pytest.fixture
def empty_database() -> Iterator[str]:
    _need_database()
    name = f"edrak_test_{uuid.uuid4().hex}"
    _admin(f"CREATE DATABASE {name}")
    yield _address(name)
    _admin(f"DROP DATABASE {name} WITH (FORCE)")


@pytest.fixture(scope="session")
def _pattern() -> Iterator[str]:
    """Migrated once. A copy of it takes a moment, the migrations take longer."""
    _need_database()
    name = f"edrak_test_{uuid.uuid4().hex}"
    _admin(f"CREATE DATABASE {name}")
    _migrate(_address(name), "upgrade", "head")
    yield name
    _admin(f"DROP DATABASE {name} WITH (FORCE)")


@pytest.fixture
def database(_pattern: str) -> Iterator[str]:
    """The address of a database with all tables and no rows."""
    name = f"edrak_test_{uuid.uuid4().hex}"
    _admin(f"CREATE DATABASE {name} TEMPLATE {_pattern}")
    yield _address(name)
    _admin(f"DROP DATABASE {name} WITH (FORCE)")
