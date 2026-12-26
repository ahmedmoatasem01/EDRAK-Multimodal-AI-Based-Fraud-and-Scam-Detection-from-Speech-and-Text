from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from edrak_ai.registry import Slots
from fastapi import FastAPI

from edrak_server.api import auth, config, health, live, me, people
from edrak_server.api.parts import Services
from edrak_server.config import Settings, load_settings
from edrak_server.errors import add_errors
from edrak_server.guard import Guard
from edrak_server.logging import set_up_logs


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or load_settings()
    in_dev = settings.environment == "dev"
    services = Services(settings)

    @asynccontextmanager
    async def life(_: FastAPI) -> AsyncIterator[None]:
        yield
        await services.engine.dispose()

    app = FastAPI(title="EDRAK server", openapi_url="/openapi.json" if in_dev else None, lifespan=life)
    app.state.services = services
    app.state.slots = Slots()
    for part in (auth, config, health, live, me, people):
        app.include_router(part.router, prefix="/v1")
    add_errors(app)
    app.add_middleware(Guard, settings=settings)
    return app


def __getattr__(name: str) -> FastAPI:
    """`uvicorn edrak_server.main:app` asks for `app`. A test that only imports this file starts nothing."""
    if name != "app":
        raise AttributeError(name)
    set_up_logs()
    return create_app()
