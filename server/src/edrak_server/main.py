import asyncio
import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI

from edrak_server.api import auth, calls, config, health, listener, live, me, notes, people
from edrak_server.api.parts import Services
from edrak_server.config import Settings, load_settings
from edrak_server.errors import add_errors
from edrak_server.guard import Guard
from edrak_server.logging import log, set_up_logs

_CLEAN_EVERY_S = 60 * 60


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or load_settings()
    in_dev = settings.environment == "dev"
    services = Services(settings)

    @asynccontextmanager
    async def life(_: FastAPI) -> AsyncIterator[None]:
        jobs = [asyncio.create_task(_clean(services)), asyncio.create_task(services.calls.run())]
        if services.worker is not None:
            services.worker.start()
        yield
        for job in jobs:
            job.cancel()
        if services.worker is not None:
            await services.worker.close()
        await services.sites.close()
        await services.pushes.close()
        await services.rooms.aclose()
        await services.engine.dispose()

    app = FastAPI(title="EDRAK server", openapi_url="/openapi.json" if in_dev else None, lifespan=life)
    app.state.services = services
    app.state.slots = services.slots
    for part in (auth, calls, config, health, listener, live, me, notes, people):
        app.include_router(part.router, prefix="/v1")
    add_errors(app)
    app.add_middleware(Guard, settings=settings)
    return app


async def _clean(services: Services) -> None:
    """Takes away what is too old, every hour. The other tables follow with task 8.1."""
    while True:
        await asyncio.sleep(_CLEAN_EVERY_S)
        try:
            log("queue_cleaned", count=await services.queue.forget_old(services.now()))
            log("notes_cleaned", count=await services.notes.clean(services.now()))
        except Exception as error:
            # The database is away. In an hour it is tried again.
            log("cleaning_failed", level=logging.ERROR, error=error)


def __getattr__(name: str) -> FastAPI:
    """`uvicorn edrak_server.main:app` asks for `app`. A test that only imports this file starts nothing."""
    if name != "app":
        raise AttributeError(name)
    set_up_logs()
    return create_app()
