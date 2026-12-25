from fastapi import APIRouter

from edrak_server.api.parts import Tools

router = APIRouter()

# The oldest app that still fits this server, and the version of the live connection (Appendix C).
MIN_APP_VERSION = "0.1.0"
PROTOCOL = 1


@router.get("/config")
async def config(tools: Tools) -> dict:
    """Without a sign-in."""
    return {"min_app_version": MIN_APP_VERSION, "protocol": PROTOCOL, "parts": tools.parts()}
