from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession, async_sessionmaker, create_async_engine

from edrak_server.config import Settings


def make_engine(settings: Settings) -> AsyncEngine:
    # `hide_parameters`: the text of an error must not hold the values of the query.
    return create_async_engine(settings.database_url, hide_parameters=True, pool_pre_ping=True)


def make_sessions(engine: AsyncEngine) -> async_sessionmaker[AsyncSession]:
    return async_sessionmaker(engine, expire_on_commit=False)
