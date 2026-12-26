import asyncio
import logging
import sys
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from edrak_ai.releases import BadRelease
from fastapi import FastAPI

from edrak_server.api import auth, calls, config, health, listener, live, me, notes, people, reports, sandbox
from edrak_server.api.parts import Services
from edrak_server.config import Settings, load_settings, needs_a_real_model
from edrak_server.errors import add_errors
from edrak_server.guard import Guard
from edrak_server.logging import log, set_up_logs
from edrak_server.services.keys import KeysError

_CLEAN_EVERY_S = 60 * 60


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or load_settings()
    in_dev = settings.environment == "dev"
    services = Services(settings)

    @asynccontextmanager
    async def life(_: FastAPI) -> AsyncIterator[None]:
        if services.worker is not None and needs_a_real_model(settings):
            # Before anybody can connect.
            try:
                await services.worker.take_the_active_release()
            except BadRelease as error:
                print(f"The server does not start. {error}", file=sys.stderr, flush=True)
                await services.close()
                raise
        jobs = [asyncio.create_task(one) for one in (_clean(services), services.calls.run(), services.alarms.run())]
        logging.getLogger("edrak").addHandler(services.errors)
        if services.worker is not None:
            services.worker.start()
        yield
        for job in jobs:
            job.cancel()
        logging.getLogger("edrak").removeHandler(services.errors)
        await services.close()

    app = FastAPI(title="EDRAK server", openapi_url="/openapi.json" if in_dev else None, lifespan=life)
    app.state.services = services
    for part in (auth, calls, config, health, listener, live, me, notes, people, reports, sandbox):
        app.include_router(part.router, prefix="/v1")
    add_errors(app)
    app.add_middleware(
        Guard, settings=settings, session_of=lambda token: services.tokens.session_in(token, services.now())
    )
    return app


async def _clean(services: Services) -> None:
    """Takes away what is too old, every hour."""
    while True:
        await asyncio.sleep(_CLEAN_EVERY_S)
        await services.deletion.run(services.now())
        await services.retention.clean(services.now())
        try:
            # After the cleaning: what an old key closed is gone before the key.
            await asyncio.to_thread(services.keys.turn, services.now())
        except (KeysError, OSError) as error:
            log("queue_keys_not_turned", level=logging.ERROR, error=error)


def __getattr__(name: str) -> FastAPI:
    """`uvicorn edrak_server.main:app` asks for `app`. A test that only imports this file starts nothing."""
    if name != "app":
        raise AttributeError(name)
    set_up_logs()
    return create_app()
