from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession, async_sessionmaker, create_async_engine

from edrak_server.config import Settings

# PostgreSQL allows 100, and there is one server.
_CONNECTIONS = 15


def make_engine(settings: Settings) -> AsyncEngine:
    # `hide_parameters`: the text of an error must not hold the values of the query.
    # All of them stay open. Otherwise five stay, and with many phones the others are opened and closed all the time.
    # That costs time, and now and then such a new one is cut and a phone with it (task 10.5).
    return create_async_engine(
        settings.database_url, hide_parameters=True, pool_pre_ping=True, pool_size=_CONNECTIONS, max_overflow=0
    )


def make_sessions(engine: AsyncEngine) -> async_sessionmaker[AsyncSession]:
    return async_sessionmaker(engine, expire_on_commit=False)
