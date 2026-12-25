"""Calls: the requests of the phones, and the messages of LiveKit."""

import uuid

from fastapi import APIRouter, Request

from edrak_server.api.parts import Member, Tools
from edrak_server.errors import ApiError
from edrak_server.services.livekit import NotFromLiveKit

router = APIRouter()


@router.post("/calls/{call_id}/join")
async def join(request: Request, call_id: uuid.UUID, me: Member, tools: Tools) -> dict:
    token = await tools.calls.token(me.account_id, call_id)
    return {"livekit_url": tools.rooms.url(request.url.hostname or ""), "livekit_token": token}


@router.post("/livekit", status_code=204, include_in_schema=False)
async def from_livekit(request: Request, tools: Tools) -> None:
    """LiveKit tells who came and who left. It signs each message with the key that only it and the server have."""
    try:
        body = (await request.body()).decode()
        tools.rooms.read(body, request.headers.get("authorization", ""))
    except (UnicodeDecodeError, NotFromLiveKit) as error:
        raise ApiError(401, "signed_out") from error
