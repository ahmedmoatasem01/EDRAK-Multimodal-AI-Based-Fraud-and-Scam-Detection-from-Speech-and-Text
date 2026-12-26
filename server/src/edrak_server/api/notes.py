"""Voice notes: `POST /notes`, the sound for the other person, and "I have it"."""

import hashlib
import uuid
from typing import Annotated

from fastapi import APIRouter, Request, Response
from pydantic import BaseModel, Field, StringConstraints, ValidationError
from starlette.datastructures import UploadFile
from starlette.formparsers import MultiPartException, MultiPartParser

from edrak_server.api.parts import Member, Tools
from edrak_server.errors import ApiError
from edrak_server.services.messages import Refused

router = APIRouter()

_STATUS = {"not_your_chat": 404, "account_gone": 410, "suspended": 403}


class _InMemory(MultiPartParser):
    """Without a limit from which on the sound would be written to a file as it is. The guard limits the size."""

    spool_max_size = 0


class _Note(BaseModel, extra="forbid"):
    client_id: uuid.UUID
    conversation_id: uuid.UUID
    duration_s: Annotated[float, Field(gt=0, le=300)]
    sha256: Annotated[str, StringConstraints(pattern=r"^[0-9a-f]{64}$")]


@router.post("/notes")
async def send(request: Request, me: Member, tools: Tools) -> dict:
    wait = tools.note_limit.wait_for(str(me.account_id))
    if wait:
        raise ApiError(429, "slow_down", retry_after_s=wait)
    note, sound = await _read(request)
    stored = await tools.notes.store(sound, note.duration_s, bytes.fromhex(note.sha256))
    # When the database goes away in the middle, nobody knows whether the note was saved. Then the file stays, and
    # [Notes.clean] looks after it.
    try:
        answer = await tools.messages.send_note(me, note.client_id, note.conversation_id, stored, tools.now())
    except Refused as refused:
        await tools.notes.remove([stored.file_ref])
        raise ApiError(_STATUS.get(refused.code, 400), refused.code) from refused
    if answer.to is None:
        # It was sent before, or nobody gets it.
        await tools.notes.remove([stored.file_ref])
    else:
        tools.live.news_for(answer.to)
    return {"event_id": answer.event_id, "seq": answer.seq, "note_id": answer.note_id}


@router.get("/notes/{note_id}/audio")
async def audio(note_id: uuid.UUID, me: Member, tools: Tools) -> Response:
    sound = await tools.notes.sound(me.account_id, note_id, tools.now())
    if sound is None:
        raise ApiError(404, "not_found")
    return Response(sound, media_type="audio/mp4", headers={"Cache-Control": "no-store"})


@router.post("/notes/{note_id}/received", status_code=204)
async def received(note_id: uuid.UUID, me: Member, tools: Tools) -> None:
    await tools.notes.received(me.account_id, note_id, tools.now())


async def _read(request: Request) -> tuple[_Note, bytes]:
    bad = ApiError(400, "bad_request")
    if not request.headers.get("content-type", "").lower().startswith("multipart/form-data"):
        raise bad
    try:
        form = await _InMemory(request.headers, request.stream(), max_files=1, max_fields=4).parse()
    except MultiPartException:
        raise bad from None
    try:
        file = form.get("audio")
        if not isinstance(file, UploadFile):
            raise bad
        sound = await file.read()
        fields = [(name, value) for name, value in form.multi_items() if name != "audio"]
        if len(dict(fields)) != len(fields):
            raise bad
        note = _Note.model_validate(dict(fields))
    except ValidationError:
        raise bad from None
    finally:
        await form.close()
    # An .m4a file says so at its start. And what arrived must be what was sent.
    if sound[4:8] != b"ftyp" or hashlib.sha256(sound).hexdigest() != note.sha256:
        raise bad
    return note, sound
