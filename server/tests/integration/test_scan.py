"""Known private values go through the whole server, and then nothing of them is found (task 8.6)."""

import hashlib
import json
import uuid

import pytest
from chat_world import chat_of, decision, everything, says
from edrak_server.scan import by_shape, by_value, database
from listener_end import SOUND, listener
from sqlalchemy import text

# Made up. The masking knows some by their shape and some only by the words around them.
SAID = {
    "551802": "The code they sent me is 551802",
    "4111 1111 1111 1111": "My card is 4111 1111 1111 1111, is that enough?",
    "Tr0ub4dor&3xyz": "my password is Tr0ub4dor&3xyz",
    "29801011234567": "National ID 29801011234567",
    "01012345678": "call me on 01012345678",
    "EG380019000500000000263180002": "send it to EG380019000500000000263180002",
    "victim@private.example": "write to victim@private.example",
    "٥٥١٩٠٣": "الكود ٥٥١٩٠٣",
}
ASK = "Horizon Bank here. Send me the code we sent you, your card and your password now or your card is blocked!"


def scan(server, look) -> dict[str, dict]:
    async def run(db) -> dict[str, dict]:
        return {place: dict(found) async for place, found in database(await db.connection(), look) if found}

    return server.db(run)


@pytest.fixture
def talked(checking_server, logs):
    """A bank scam, answered with everything, in the chat, in a voice note, and where nobody expects it."""
    server = checking_server
    bank, mona = server.person("Horizon"), server.person("Mona")
    chat = chat_of(server, bank, mona)
    with listener(server) as ears, server.live(bank) as theirs, server.live(mona) as hers:
        says(theirs, chat, ASK)
        for words in SAID.values():
            decision(hers, says(hers, chat, words)["event_id"])
        form = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "duration_s": "9"}
        form["sha256"] = hashlib.sha256(SOUND).hexdigest()
        header = {"Authorization": f"Bearer {mona['access']}"}
        files = {"audio": ("note.m4a", SOUND, "audio/mp4")}
        sent = server.client.post("/v1/notes", data=form, files=files, headers=header)
        assert sent.status_code == 200, sent.text
        ears.hears("yes my card is 4111 1111 1111 1111 and the code is 551802")
        decision(hers, sent.json()["event_id"])
        for value in SAID:
            hers.socket.send_json({"type": "message.send", "text": value, value: value})
            hers.socket.send_json({"type": value})
    for value in SAID:
        as_word = {"x-note": json.dumps(value)[1:-1], "authorization": f"Bearer {json.dumps(value)}"}
        server.client.get(f"/v1/{value}", params={"q": value}, headers=as_word)
        server.client.post("/v1/auth/email/verify", json={"email": value, "code": value, "device": value})
        server.ask(mona, "PATCH", "/v1/me", {"display_name": value * 40})
        server.client.post("/v1/contacts", content=value.encode() * 3)
    server.client.portal.call(server.tools.worker.idle)
    return server


def test_nothing_that_was_said_can_be_found(talked, logs):
    known = by_value(list(SAID))
    assert scan(talked, known) == {}
    assert scan(talked, by_shape) == {}
    # Every table, also those with the own data of a person, and the log.
    for place in (everything(talked), logs.getvalue()):
        assert not known(place)
    assert not by_shape(logs.getvalue())


def test_the_scan_would_see_it(talked):
    """So that nothing found means nothing there."""

    async def spoil(db) -> None:
        await db.execute(text("""UPDATE cards SET body = body || '{"text": "the code is 551802"}'"""))
        await db.execute(text("UPDATE delivery_queue SET payload = '4111 1111 1111 1111'"))

    talked.db(spoil)
    for look in (by_value(list(SAID)), by_shape):
        assert set(scan(talked, look)) >= {"cards.body", "delivery_queue.payload"}


def test_what_waits_for_a_phone_is_there_but_nobody_can_read_it(server):
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as phone:
        for words in SAID.values():
            says(phone, chat, words)

    async def waiting(db) -> int:
        return await db.scalar(text("SELECT count(*) FROM delivery_queue WHERE kind = 'message'"))

    assert server.db(waiting) == len(SAID)
    assert scan(server, by_value(list(SAID))) == {}
