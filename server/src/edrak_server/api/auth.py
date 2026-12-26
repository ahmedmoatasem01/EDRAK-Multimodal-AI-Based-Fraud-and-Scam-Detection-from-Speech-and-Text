from dataclasses import asdict
from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Depends
from pydantic import BaseModel, StringConstraints

from edrak_server.api.parts import Code, DeviceIn, Email, Token, Tools, plain_email, sign_in_limit
from edrak_server.errors import ApiError
from edrak_server.services.accounts import Phone, SignedIn

router = APIRouter(prefix="/auth", dependencies=[Depends(sign_in_limit)])


Invite = Annotated[str, StringConstraints(max_length=64)]


class Start(BaseModel):
    email: Email


class Verify(BaseModel):
    email: Email
    code: Code
    invite: Invite | None = None
    device: DeviceIn


class FromGoogle(BaseModel):
    id_token: Token
    invite: Invite | None = None
    device: DeviceIn


class Refresh(BaseModel):
    refresh: Token


@router.post("/email/start", status_code=204)
async def start(body: Start, tools: Tools, later: BackgroundTasks) -> None:
    """The same answer in the same time, whether the address has an account or not. The email goes out afterwards."""
    code = await tools.accounts.new_code(body.email, tools.now())
    later.add_task(tools.mailer.send_code, body.email, code)


@router.post("/email/verify")
async def verify(body: Verify, tools: Tools) -> dict:
    phone = Phone(**body.device.model_dump())
    return await _signed_in(tools, await tools.accounts.verify(body.email, body.code, body.invite, phone, tools.now()))


@router.post("/google")
async def google(body: FromGoogle, tools: Tools) -> dict:
    person = await tools.google.check(body.id_token, tools.now())
    try:
        email = plain_email(person.email)
    except ValueError as error:
        raise ApiError(403, "google_wrong") from error
    phone = Phone(**body.device.model_dump())
    given = await tools.accounts.from_google(email, person.subject, body.invite, phone, tools.now())
    return await _signed_in(tools, given)


async def _signed_in(tools: Tools, given: SignedIn) -> dict:
    # The phone before this one hears it at once.
    await tools.live.check(given.account_id)
    return asdict(given)


@router.post("/refresh")
async def refresh(body: Refresh, tools: Tools) -> dict:
    access, secret = await tools.tokens.renew(body.refresh, tools.now())
    return {"access": access, "refresh": secret}


@router.post("/logout", status_code=204)
async def logout(body: Refresh, tools: Tools) -> None:
    await tools.tokens.close(body.refresh, tools.now())
