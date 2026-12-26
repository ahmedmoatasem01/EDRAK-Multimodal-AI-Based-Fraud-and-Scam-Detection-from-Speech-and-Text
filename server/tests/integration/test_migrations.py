import asyncio
from pathlib import Path

import pytest
from alembic.autogenerate import compare_metadata
from alembic.migration import MigrationContext
from edrak_server.db.models import Base
from sqlalchemy import inspect, text
from sqlalchemy.ext.asyncio import create_async_engine

PLAN = Path(__file__).resolve().parents[3] / "docs" / "PLAN.md"


def look(url: str, question):
    async def run():
        engine = create_async_engine(url)
        try:
            async with engine.connect() as connection:
                return await connection.run_sync(question)
        finally:
            await engine.dispose()

    return asyncio.run(run())


def tables(url: str) -> set[str]:
    return look(url, lambda connection: set(inspect(connection).get_table_names())) - {"alembic_version"}


def test_the_migrations_run_up_and_down(empty_database, migrate):
    for _ in range(2):
        migrate(empty_database, "upgrade", "head")
        assert tables(empty_database) == set(Base.metadata.tables)
        migrate(empty_database, "downgrade", "base")
        assert tables(empty_database) == set()


def test_the_migrations_make_what_the_models_say(database):
    def differences(connection):
        context = MigrationContext.configure(connection, opts={"compare_server_default": True})
        return compare_metadata(context, Base.metadata)

    assert look(database, differences) == []


def definitions(connection) -> set[tuple]:
    """Every rule and every index, in the words of PostgreSQL. Alembic does not compare the check rules."""
    rules = "SELECT conrelid::regclass::text, conname, pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid <> 0"
    indexes = "SELECT tablename, indexname, indexdef FROM pg_indexes WHERE schemaname = 'public'"
    rows = [tuple(row) for query in (rules, indexes) for row in connection.execute(text(query))]
    return {row for row in rows if row[0] in Base.metadata.tables}


def test_the_rules_are_the_same_too(database, empty_database):
    def from_models(connection) -> set[tuple]:
        Base.metadata.create_all(connection)
        return definitions(connection)

    migrated, wanted = look(database, definitions), look(empty_database, from_models)
    assert len(wanted) > 100
    assert migrated - wanted == set()
    assert wanted - migrated == set()


def test_every_table_of_the_plan_is_there():
    lines = PLAN.read_text(encoding="utf-8").split("## 7. The database")[1].split("## 8.")[0].splitlines()
    rows = [line.split("|")[1] for line in lines if line.startswith("| `")]
    planned = {name for row in rows for name in row.split("`")[1::2]}
    assert len(planned) == 26
    # These two come with the learning loop (TO BE DONE, AI).
    assert set(Base.metadata.tables) == planned - {"patterns", "memory_entries"}


@pytest.mark.parametrize(
    ("words", "places"),
    [
        (("email",), {"accounts.email", "email_codes.email"}),
        (("token",), {"devices.push_token", "devices.voip_token"}),
        # Encrypted.
        (("payload",), {"delivery_queue.payload"}),
        # What people wrote has no other place.
        (("text", "message", "raw", "audio", "words"), {"contacts.first_message_at"}),
    ],
)
def test_private_values_have_no_second_place(words, places):
    columns = [f"{table.name}.{column.name}" for table in Base.metadata.tables.values() for column in table.columns]
    found = {name for name in columns if any(word in name.split(".")[1] for word in words)}
    assert found == places
