from dataclasses import asdict
from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Depends
from pydantic import BaseModel, StringConstraints

from edrak_server.api.parts import Code, DeviceIn, Email, Tools, sign_in_limit
from edrak_server.services.accounts import Phone

router = APIRouter(prefix="/auth", dependencies=[Depends(sign_in_limit)])


class Start(BaseModel):
    email: Email


class Verify(BaseModel):
    email: Email
    code: Code
    invite: Annotated[str, StringConstraints(max_length=64)] | None = None
    device: DeviceIn


@router.post("/email/start", status_code=204)
async def start(body: Start, tools: Tools, later: BackgroundTasks) -> None:
    """The same answer in the same time, whether the address has an account or not. The email goes out afterwards."""
    code = await tools.accounts.new_code(body.email, tools.now())
    later.add_task(tools.mailer.send_code, body.email, code)


@router.post("/email/verify")
async def verify(body: Verify, tools: Tools) -> dict:
    phone = Phone(**body.device.model_dump())
    return asdict(await tools.accounts.verify(body.email, body.code, body.invite, phone, tools.now()))
