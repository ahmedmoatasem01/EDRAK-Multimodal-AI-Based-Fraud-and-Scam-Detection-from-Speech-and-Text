from edrak_ai.registry import Slots
from fastapi import FastAPI

from edrak_server.api import health


def create_app() -> FastAPI:
    app = FastAPI(title="EDRAK server")
    app.state.slots = Slots()
    app.include_router(health.router, prefix="/v1")
    return app


app = create_app()
