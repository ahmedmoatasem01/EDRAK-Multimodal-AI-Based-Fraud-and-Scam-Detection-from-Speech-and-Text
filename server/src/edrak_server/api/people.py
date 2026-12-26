import uuid
from typing import Annotated

from fastapi import APIRouter
from pydantic import BaseModel, Field, StringConstraints, model_validator

from edrak_server.api.parts import Email, Member, Name, Tools
from edrak_server.errors import ApiError

router = APIRouter()


class Search(BaseModel):
    email: Email


class NewContact(BaseModel):
    account_id: uuid.UUID
    saved_name: Name


class Rename(BaseModel):
    saved_name: Name


class Block(BaseModel):
    """Both or none: the warning that the block came from."""

    card_id: Annotated[str, StringConstraints(min_length=1, max_length=100)] | None = None
    revision: Annotated[int, Field(ge=0, lt=2**31)] | None = None

    @model_validator(mode="after")
    def both_or_none(self) -> "Block":
        if (self.card_id is None) != (self.revision is None):
            raise ValueError
        return self


class OtherPerson(BaseModel):
    account_id: uuid.UUID


@router.post("/contacts/find")
async def find(body: Search, me: Member, tools: Tools) -> dict:
    wait = tools.search_limit.wait_for(str(me.account_id))
    if wait:
        raise ApiError(429, "too_many_tries", retry_after_s=wait)
    return await tools.people.find(me, body.email)


@router.get("/contacts")
async def contacts(me: Member, tools: Tools) -> list[dict]:
    return await tools.people.contacts(me)


@router.post("/contacts")
async def save(body: NewContact, me: Member, tools: Tools) -> dict:
    return await tools.people.save(me, body.account_id, body.saved_name)


@router.patch("/contacts/{account_id}")
async def rename(account_id: uuid.UUID, body: Rename, me: Member, tools: Tools) -> dict:
    return await tools.people.rename(me, account_id, body.saved_name)


@router.delete("/contacts/{account_id}")
async def remove(account_id: uuid.UUID, me: Member, tools: Tools) -> dict:
    return await tools.people.remove(me, account_id)


@router.put("/blocks/{account_id}", status_code=204)
async def block(account_id: uuid.UUID, body: Block, me: Member, tools: Tools) -> None:
    card = None if body.card_id is None or body.revision is None else (body.card_id, body.revision)
    await tools.notes.remove(await tools.people.block(me, account_id, card, tools.now()))


@router.delete("/blocks/{account_id}", status_code=204)
async def unblock(account_id: uuid.UUID, me: Member, tools: Tools) -> None:
    await tools.people.unblock(me, account_id)


@router.get("/conversations")
async def conversations(me: Member, tools: Tools) -> list[dict]:
    return await tools.people.conversations(me)


@router.get("/conversations/{conversation_id}/protection")
async def protection(conversation_id: uuid.UUID, me: Member, tools: Tools) -> dict | None:
    """The newest decision. What is over by now ends first (rule L5)."""
    await tools.people.is_in(me, conversation_id)
    return None if tools.worker is None else await tools.worker.newest(me.account_id, conversation_id)


@router.post("/conversations")
async def open_conversation(body: OtherPerson, me: Member, tools: Tools) -> dict:
    return await tools.people.open_conversation(me, body.account_id, tools.now())
