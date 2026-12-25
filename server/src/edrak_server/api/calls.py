"""Calls: the requests of the phones, and the messages of LiveKit."""

import uuid
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel

from edrak_server.api.parts import Member, Tools, member
from edrak_server.errors import ApiError
from edrak_server.services.livekit import NotFromLiveKit

router = APIRouter()


class _NewCall(BaseModel, extra="forbid"):
    client_id: uuid.UUID
    conversation_id: uuid.UUID
    # Without a yes to the notice nothing rings (rule R3).
    notice_ok: Literal[True]


class _Notice(BaseModel, extra="forbid"):
    accept: bool


async def _rings_or_member(request: Request, call_id: uuid.UUID, tools: Tools) -> uuid.UUID:
    """Whoever is signed in, or a phone that a call push has woken, for this one call."""
    token = request.headers.get("authorization", "").removeprefix("Bearer ")
    return tools.tokens.rings_for(token, call_id, tools.now()) or (await member(request, tools)).account_id


Caller = Annotated[uuid.UUID, Depends(_rings_or_member)]


@router.post("/calls")
async def start(body: _NewCall, me: Member, tools: Tools) -> dict:
    if wait := tools.call_limit.wait_for(str(me.account_id)):
        raise ApiError(429, "slow_down", retry_after_s=wait)
    call = await tools.calls.start(me.account_id, body.client_id, body.conversation_id)
    return {"call_id": call.call_id, "state": call.state}


@router.get("/calls/{call_id}")
async def read(call_id: uuid.UUID, me: Caller, tools: Tools) -> dict:
    call = await tools.calls.read(me, call_id)
    other = call.callee_id if call.caller_id == me else call.caller_id
    return {"state": call.state, "end_reason": call.end_reason, "other_account_id": other}


@router.post("/calls/{call_id}/answer")
async def answer(call_id: uuid.UUID, me: Member, tools: Tools) -> dict:
    return {"state": await tools.calls.answer(me.account_id, call_id)}


@router.post("/calls/{call_id}/notice")
async def notice(call_id: uuid.UUID, body: _Notice, me: Member, tools: Tools) -> dict:
    return {"state": await tools.calls.notice(me.account_id, call_id, body.accept)}


@router.post("/calls/{call_id}/decline")
async def decline(call_id: uuid.UUID, me: Caller, tools: Tools) -> dict:
    return {"state": await tools.calls.decline(me, call_id)}


@router.post("/calls/{call_id}/cancel")
@router.post("/calls/{call_id}/end")
async def end(call_id: uuid.UUID, me: Member, tools: Tools) -> dict:
    return {"state": await tools.calls.leave(me.account_id, call_id)}


@router.post("/calls/{call_id}/join")
async def join(request: Request, call_id: uuid.UUID, me: Member, tools: Tools) -> dict:
    token = await tools.calls.token(me.account_id, call_id)
    return {"livekit_url": tools.rooms.url(request.url.hostname or ""), "livekit_token": token}


@router.post("/livekit", status_code=204, include_in_schema=False)
async def from_livekit(request: Request, tools: Tools) -> None:
    """LiveKit tells who came and who left. It signs each message with the key that only it and the server have."""
    try:
        body = (await request.body()).decode()
        call_id = tools.rooms.read(body, request.headers.get("authorization", ""))
    except (UnicodeDecodeError, NotFromLiveKit) as error:
        raise ApiError(401, "signed_out") from error
    if call_id is not None:
        await tools.calls.look(call_id)
