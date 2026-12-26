"""The test payment and the test code of the pilot (screen 2.21)."""

import uuid
from typing import Literal

from fastapi import APIRouter
from pydantic import BaseModel

from edrak_server.api.parts import Member, Tools
from edrak_server.errors import ApiError

router = APIRouter()


class _Action(BaseModel, extra="forbid"):
    """Without what was typed. A phone that sends it is refused."""

    client_id: uuid.UUID
    conversation_id: uuid.UUID
    kind: Literal["test_payment", "test_code"]


@router.post("/sandbox/actions", status_code=204)
async def action(body: _Action, me: Member, tools: Tools) -> None:
    if wait := tools.report_limit.wait_for(str(me.account_id)):
        raise ApiError(429, "too_many_tries", retry_after_s=wait)
    await tools.sandbox.save(me.account_id, body.client_id, body.conversation_id, body.kind, tools.now())
