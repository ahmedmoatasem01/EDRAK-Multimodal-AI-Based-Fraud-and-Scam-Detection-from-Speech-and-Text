import uuid
from typing import Annotated, Literal

from fastapi import APIRouter, BackgroundTasks
from pydantic import BaseModel, Field

from edrak_server.api.parts import Member, Tools
from edrak_server.errors import ApiError

router = APIRouter()


class _Person(BaseModel, extra="forbid"):
    kind: Literal["person"]
    client_id: uuid.UUID
    account_id: uuid.UUID
    reason: Literal["scam", "fake_identity", "abuse", "other"]


class _MissedScam(BaseModel, extra="forbid"):
    """Only for a message without a decision. With one it is feedback about the decision."""

    kind: Literal["missed_scam"]
    client_id: uuid.UUID
    conversation_id: uuid.UUID
    event_id: uuid.UUID
    reason: Literal["scam"]


@router.post("/reports")
async def report(
    body: Annotated[_Person | _MissedScam, Field(discriminator="kind")],
    me: Member,
    tools: Tools,
    later: BackgroundTasks,
) -> dict:
    if wait := tools.report_limit.wait_for(str(me.account_id)):
        raise ApiError(429, "too_many_tries", retry_after_s=wait)
    if isinstance(body, _Person):
        saved = await tools.reports.person(me.account_id, body.client_id, body.account_id, body.reason, tools.now())
    else:
        saved = await tools.reports.missed_scam(
            me.account_id, body.client_id, body.conversation_id, body.event_id, tools.now()
        )
    # The team looks soon, but its mailbox is not filled by one angry person.
    if tools.settings.team_email and not tools.team_mail_limit.wait_for(""):
        later.add_task(tools.mailer.tell_the_team)
    return {"report_id": saved}
