"""Task 5.6: voice notes."""

import asyncio
import hashlib
import os
import secrets
import tempfile
import threading
import time
import uuid
from pathlib import Path
from types import SimpleNamespace

import pytest
from edrak_server.db import models as m
from edrak_server.guard import RateLimit
from edrak_server.services.keys import QueueKeys
from sqlalchemy import select, update


@pytest.fixture
def two(server) -> SimpleNamespace:
    nour, mona = server.person("Nour"), server.person("Mona")
    chat = server.ask(nour, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()
    return SimpleNamespace(nour=nour, mona=mona, chat=chat["conversation_id"])


def sound(size: int = 2000) -> bytes:
    """It begins as an .m4a file does."""
    return b"\0\0\0\x18ftypM4A " + secrets.token_bytes(size)


def send(server, me: dict, chat: str, audio: bytes, client_id: str | None = None, **other):
    fields = {
        "client_id": client_id or str(uuid.uuid4()),
        "conversation_id": chat,
        "duration_s": "9.5",
        "sha256": hashlib.sha256(audio).hexdigest(),
    } | other
    return server.client.post(
        "/v1/notes",
        data={name: value for name, value in fields.items() if value is not None},
        files={"audio": ("note.m4a", audio, "audio/mp4")},
        headers={"Authorization": f"Bearer {me['access']}"},
    )


def fetch(server, me: dict, note_id: str):
    return server.ask(me, "GET", f"/v1/notes/{note_id}/audio")


def received(server, me: dict, note_id: str) -> None:
    assert server.ask(me, "POST", f"/v1/notes/{note_id}/received").status_code == 204


def files(server) -> list[Path]:
    folder = Path(server.tools.settings.note_dir)
    return sorted(folder.iterdir()) if folder.exists() else []


def rows(server) -> list[m.VoiceNote]:
    async def read(db):
        return list(await db.scalars(select(m.VoiceNote)))

    return server.db(read)


def with_an_engine(server) -> None:
    server.tools.messages._checked = True


def analysed(server, event_id: str) -> None:
    async def both(db) -> list[str]:
        await server.tools.queue.analysed(db, uuid.UUID(event_id), server.time)
        return await server.tools.notes.analysed(db, uuid.UUID(event_id))

    server.client.portal.call(server.tools.notes.remove, server.db(both))


def test_a_note_goes_to_the_other_phone(server, two):
    audio = sound()
    with server.live(two.mona) as phone:
        answer = send(server, two.nour, two.chat, audio)
        assert answer.status_code == 200, answer.text
        sent = answer.json()
        got = phone.next()
        assert (got["event_id"], got["seq"]) == (sent["event_id"], 1)
        assert got["note"] == {"note_id": sent["note_id"], "duration_s": 9.5}
        assert "text" not in got
        phone.send({"type": "ack", "item_ids": [got["item_id"]]})
        assert phone.ping() == {"type": "pong"}
    fetched = fetch(server, two.mona, sent["note_id"])
    assert (fetched.status_code, fetched.content) == (200, audio)
    assert fetched.headers["cache-control"] == "no-store"
    # The phone was closed before it saved the sound, and asks again.
    assert fetch(server, two.mona, sent["note_id"]).content == audio
    received(server, two.mona, sent["note_id"])
    assert (files(server), rows(server)) == ([], [])
    assert fetch(server, two.mona, sent["note_id"]).status_code == 404
    received(server, two.mona, sent["note_id"])


def test_five_minutes_are_never_written_as_they_are(server, two, monkeypatch):
    def never(*_, **__):
        raise AssertionError("a temporary file")

    monkeypatch.setattr(tempfile, "TemporaryFile", never)
    # As large as the guard lets it through.
    audio = sound(5_900_000)
    sent = send(server, two.nour, two.chat, audio, duration_s="300").json()
    [file] = files(server)
    closed = file.read_bytes()
    assert audio[1000:1040] not in closed and b"ftyp" not in closed[:100]
    assert file.name not in (sent["note_id"], sent["event_id"])
    assert fetch(server, two.mona, sent["note_id"]).content == audio
    assert send(server, two.nour, two.chat, sound(6 * 1024 * 1024)).status_code == 413


def test_it_is_deleted_after_the_phone_and_the_engine(server, two):
    with_an_engine(server)
    one, other = (send(server, two.nour, two.chat, sound()).json() for _ in range(2))
    received(server, two.mona, one["note_id"])
    analysed(server, other["event_id"])
    assert len(files(server)) == 2
    analysed(server, one["event_id"])
    assert len(files(server)) == 1
    received(server, two.mona, other["note_id"])
    assert (files(server), rows(server)) == ([], [])


def test_the_phone_and_the_engine_at_the_same_moment(server, two):
    with_an_engine(server)
    for _ in range(10):
        sent = send(server, two.nour, two.chat, sound(50)).json()
        both = [
            threading.Thread(target=received, args=(server, two.mona, sent["note_id"])),
            threading.Thread(target=analysed, args=(server, sent["event_id"])),
        ]
        for one in both:
            one.start()
        for one in both:
            one.join()
        assert (files(server), rows(server)) == ([], [])


def test_the_phone_while_the_engine_is_not_finished_yet(server, two):
    with_an_engine(server)
    sent = send(server, two.nour, two.chat, sound(50)).json()
    event_id, note_id = uuid.UUID(sent["event_id"]), uuid.UUID(sent["note_id"])
    waiting = []

    async def engine(db) -> None:
        await server.tools.queue.analysed(db, event_id, server.time)
        assert await server.tools.notes.analysed(db, event_id) == []
        # The phone comes before this is stored.
        mona = uuid.UUID(two.mona["account_id"])
        waiting.append(asyncio.create_task(server.tools.notes.received(mona, note_id, server.time)))
        await asyncio.sleep(0.3)
        assert not waiting[0].done()

    async def phone() -> None:
        await waiting[0]

    server.db(engine)
    server.client.portal.call(phone)
    assert (files(server), rows(server)) == ([], [])


def test_a_note_sent_again_is_one_note(server, two):
    audio, client_id = sound(), str(uuid.uuid4())
    answers = [send(server, two.nour, two.chat, audio, client_id).json() for _ in range(3)]
    assert answers[0] == answers[1] == answers[2]
    assert len(files(server)) == 1
    # Also after it was fetched and deleted.
    received(server, two.mona, answers[0]["note_id"])
    assert send(server, two.nour, two.chat, audio, client_id).json() == answers[0]
    assert files(server) == []
    with server.live(two.nour) as phone:
        message = {"client_id": client_id, "conversation_id": two.chat, "text": "the same id"}
        phone.send({"type": "message.send"} | message)
        assert phone.answer()["code"] == "bad_request"


def test_only_the_other_person_gets_the_sound(server, two):
    omar = server.person("Omar")
    sent = send(server, two.nour, two.chat, sound()).json()
    for one in (two.nour, omar):
        assert fetch(server, one, sent["note_id"]).status_code == 404
        received(server, one, sent["note_id"])
    assert fetch(server, two.mona, sent["note_id"]).status_code == 200
    assert send(server, omar, two.chat, sound()).status_code == 404
    assert send(server, {"access": "x"}, two.chat, sound()).status_code == 401
    assert len(files(server)) == 1


@pytest.mark.parametrize(
    "wrong",
    [
        {"client_id": "x"},
        {"conversation_id": None},
        {"duration_s": "0"},
        {"duration_s": "300.1"},
        {"duration_s": "nan"},
        {"sha256": "0" * 64},
        {"sha256": "x"},
        {"text": "something"},
    ],
)
def test_a_wrong_field_stores_nothing(server, two, wrong):
    answer = send(server, two.nour, two.chat, sound(), **wrong)
    assert (answer.status_code, answer.json()["error"]["code"]) == (400, "bad_request")
    assert files(server) == []


def test_what_is_no_sound(server, two):
    for audio in (b"", b"<html>" + bytes(100), sound()[8:]):
        assert send(server, two.nour, two.chat, audio).status_code == 400
    token = {"Authorization": f"Bearer {two.nour['access']}"}
    for kind, body in (("text/plain", b"x"), ("multipart/form-data", b"x"), ("multipart/form-data; boundary=a", b"x")):
        answer = server.client.post("/v1/notes", content=body, headers=token | {"Content-Type": kind})
        assert answer.status_code == 400
    assert files(server) == []


def test_a_blocked_person_sees_no_difference(server, two):
    waiting = send(server, two.nour, two.chat, sound()).json()
    # A note in another chat of the same person stays.
    omar = server.person("Omar")
    chat = server.ask(two.nour, "POST", "/v1/conversations", {"account_id": omar["account_id"]}).json()
    other = send(server, two.nour, chat["conversation_id"], sound()).json()
    server.ask(two.mona, "PUT", f"/v1/blocks/{two.nour['account_id']}", {})
    assert fetch(server, two.mona, waiting["note_id"]).status_code == 404
    assert len(files(server)) == 1
    assert fetch(server, omar, other["note_id"]).status_code == 200
    blocked = send(server, two.nour, two.chat, sound())
    assert (blocked.status_code, blocked.json()["seq"]) == (200, 2)
    assert len(files(server)) == 1
    assert fetch(server, two.mona, blocked.json()["note_id"]).status_code == 404


def test_the_state_of_the_two_accounts(server, two):
    async def becomes(db, who: dict, status: str) -> None:
        mine = m.AccountRow.account_id == uuid.UUID(who["account_id"])
        await db.execute(update(m.AccountRow).where(mine).values(status=status))

    server.db(lambda db: becomes(db, two.mona, "deleting"))
    answer = send(server, two.nour, two.chat, sound())
    assert (answer.status_code, answer.json()["error"]["code"]) == (410, "account_gone")
    assert files(server) == []


def test_what_nobody_fetched_is_forgotten(server, two):
    sent = send(server, two.nour, two.chat, sound()).json()

    def clean() -> int:
        return server.client.portal.call(server.tools.notes.clean, server.time)

    # A file of which nobody knows. It is only taken away when it is not from just now.
    lost = files(server)[0].with_name("lost")
    lost.write_bytes(b"x")
    assert clean() == 0
    hours_ago = time.time() - 7200
    for one in files(server):
        os.utime(one, (hours_ago, hours_ago))
    assert clean() == 1
    assert fetch(server, two.mona, sent["note_id"]).status_code == 200
    server.later(days=31)
    server.tools.now = lambda: server.time
    assert clean() == 1
    assert (files(server), rows(server)) == ([], [])


def test_a_file_that_does_not_open(server, two, logs, tmp_path):
    one, other = (send(server, two.nour, two.chat, sound()).json() for _ in range(2))
    # Exchanged, changed, gone.
    first, second = files(server)
    before = first.read_bytes()
    first.write_bytes(second.read_bytes())
    second.write_bytes(before)
    assert fetch(server, two.mona, one["note_id"]).status_code == 404
    first.unlink()
    second.unlink()
    assert fetch(server, two.mona, other["note_id"]).status_code == 404
    assert logs.getvalue().count("note_unreadable") == 2
    third = send(server, two.nour, two.chat, sound()).json()
    server.tools.notes._keys = QueueKeys(tmp_path / "other", server.time)
    assert fetch(server, two.mona, third["note_id"]).status_code == 404


def test_a_database_that_goes_away_in_the_middle(server, two, monkeypatch):
    async def breaks(*_):
        raise ConnectionError

    with monkeypatch.context() as patch:
        patch.setattr(server.tools.messages, "send_note", breaks)
        with pytest.raises(ConnectionError):
            asyncio.run(breaks())
        assert send(server, two.nour, two.chat, sound()).status_code == 500
    # Perhaps it was saved. The file is taken away later when it was not.
    assert len(files(server)) == 1


def test_there_is_a_limit(server, two):
    server.tools.note_limit = RateLimit(1, 2)
    codes = [send(server, two.nour, two.chat, sound(50)).status_code for _ in range(3)]
    assert codes == [200, 200, 429]
    assert send(server, two.mona, two.chat, sound(50)).status_code == 200
