"""Alembic starts here. The address of the database comes from the settings of the server, never from a file in git."""

import asyncio

from alembic import context
from edrak_server.config import load_settings
from edrak_server.db.models import Base
from edrak_server.db.session import make_engine
from sqlalchemy import Connection


def migrate(connection: Connection) -> None:
    context.configure(connection=connection, target_metadata=Base.metadata, compare_server_default=True)
    with context.begin_transaction():
        context.run_migrations()


async def connect() -> None:
    engine = make_engine(load_settings())
    async with engine.connect() as connection:
        await connection.run_sync(migrate)
        await connection.commit()
    await engine.dispose()


if context.is_offline_mode():
    raise SystemExit("The migrations need a database.")
given = context.config.attributes.get("connection")
if given is None:
    asyncio.run(connect())
else:
    migrate(given)
