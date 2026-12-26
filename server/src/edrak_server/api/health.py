from fastapi import APIRouter, Request

from edrak_server.api.parts import Services

router = APIRouter()


@router.get("/health")
async def health(request: Request) -> dict:
    """Server state, the release in use, and for each AI slot whether a real model or a stand-in fills it. "trouble": an
    alarm is on, and the log and the mailbox of the team say which one."""
    services: Services = request.app.state.services
    return {
        "status": "ok" if services.alarms.quiet else "trouble",
        "release_id": services.in_use.release_id,
        "slots": services.in_use.slots.kinds(),
    }
