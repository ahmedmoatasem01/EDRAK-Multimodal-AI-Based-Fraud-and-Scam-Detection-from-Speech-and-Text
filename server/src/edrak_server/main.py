from edrak_ai.registry import Slots
from fastapi import FastAPI

from edrak_server.api import health
from edrak_server.config import Settings, load_settings
from edrak_server.errors import add_errors
from edrak_server.guard import Guard
from edrak_server.logging import set_up_logs


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or load_settings()
    in_dev = settings.environment == "dev"
    app = FastAPI(title="EDRAK server", openapi_url="/openapi.json" if in_dev else None)
    app.state.settings = settings
    app.state.slots = Slots()
    app.include_router(health.router, prefix="/v1")
    add_errors(app)
    app.add_middleware(Guard, settings=settings)
    return app


def __getattr__(name: str) -> FastAPI:
    """`uvicorn edrak_server.main:app` asks for `app`. A test that only imports this file starts nothing."""
    if name != "app":
        raise AttributeError(name)
    set_up_logs()
    return create_app()
