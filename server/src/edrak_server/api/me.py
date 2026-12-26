from typing import Annotated, Literal

from fastapi import APIRouter
from pydantic import BaseModel, StringConstraints

from edrak_server.api.parts import Me, Name, Tools

router = APIRouter(prefix="/me")

# It becomes a part of an address at Apple, so nothing in it may lead somewhere else there.
PushAddress = Annotated[str, StringConstraints(pattern=r"^[A-Za-z0-9:_-]{1,4096}$")]


class NewName(BaseModel):
    display_name: Name


class Consent(BaseModel):
    """Saying no sends nothing, so there is only a yes."""

    version: Annotated[str, StringConstraints(pattern=r"^[0-9A-Za-z.-]{1,40}$")]
    age_ok: Literal[True]
    accepted: Literal[True]


class PhoneAddresses(BaseModel):
    push_token: PushAddress | None
    voip_token: PushAddress | None
    full_screen_ok: bool


@router.get("")
async def profile(me: Me, tools: Tools) -> dict:
    return await tools.profiles.of(me)


@router.patch("")
async def change_name(body: NewName, me: Me, tools: Tools) -> dict:
    return await tools.profiles.change_name(me, body.display_name)


@router.post("/consent")
async def consent(body: Consent, me: Me, tools: Tools) -> dict:
    return await tools.profiles.agree(me, body.version, tools.now())


@router.put("/device", status_code=204)
async def device(body: PhoneAddresses, me: Me, tools: Tools) -> None:
    await tools.profiles.save_addresses(me, body.push_token, body.voip_token, full_screen_ok=body.full_screen_ok)


@router.delete("")
async def delete(me: Me, tools: Tools) -> dict:
    await tools.profiles.delete(me, tools.now())
    await tools.calls.end_all(me.account_id)
    await tools.live.check(me.account_id)
    return {"status": "deleting"}
