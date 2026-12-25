from fastapi import APIRouter

router = APIRouter()

# The oldest app that still fits this server, and the version of the live connection (Appendix C).
MIN_APP_VERSION = "0.1.0"
PROTOCOL = 1


@router.get("/config")
async def config() -> dict:
    """Without a sign-in. A part is `off` until something really checks it (rule R10): chats and links from phase 6 on,
    voice notes and calls from phase 7 on."""
    parts = dict.fromkeys(("chats", "links", "voice_notes", "calls"), "off")
    return {"min_app_version": MIN_APP_VERSION, "protocol": PROTOCOL, "parts": parts}
