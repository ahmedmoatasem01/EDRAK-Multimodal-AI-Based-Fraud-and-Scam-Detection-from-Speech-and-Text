"""Task 8.2: deleting an account (rule R9)."""

import hashlib
import uuid
from pathlib import Path

import pytest
from call_world import World
from chat_world import chat_of, decision, everything, says
from edrak_server.db import models as m
from edrak_server.services.deletion import account_hash
from sqlalchemy import func, select, text, update

SCAM = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"


def run(server) -> None:
    """The hourly job."""
    server.client.portal.call(server.tools.deletion.run, server.time)


def delete(server, me: dict) -> None:
    assert server.ask(me, "DELETE", "/v1/me").json() == {"status": "deleting"}


def ids(server, column, *where) -> set[str]:
    async def read(db) -> set[str]:
        return {str(one) for one in await db.scalars(select(column).where(*where))}

    return server.db(read)


def counts(server) -> dict[str, int]:
    async def read(db) -> dict[str, int]:
        return {
            one.name: await db.scalar(select(func.count()).select_from(one)) for one in m.Base.metadata.sorted_tables
        }

    return server.db(read)


def send_note(server, me: dict, chat: str) -> None:
    sound = b"\0\0\0\x18ftypM4A " + bytes(2000)
    fields = {
        "client_id": str(uuid.uuid4()),
        "conversation_id": chat,
        "duration_s": "9.5",
        "sha256": hashlib.sha256(sound).hexdigest(),
    }
    answer = server.client.post(
        "/v1/notes",
        data=fields,
        files={"audio": ("note.m4a", sound, "audio/mp4")},
        headers={"Authorization": f"Bearer {me['access']}"},
    )
    assert answer.status_code == 200, answer.text


def files(server) -> list[Path]:
    folder = Path(server.tools.settings.note_dir)
    return sorted(folder.iterdir()) if folder.exists() else []


def scam(server, me: dict, other: dict, chat: str) -> dict:
    with server.live(me) as his, server.live(other) as hers:
        sent = says(his, chat, SCAM)
        got = decision(hers, sent["event_id"])
        decision(his, sent["event_id"])
        his.ping(), hers.ping()
        hers.send(
            {
                "type": "feedback",
                "client_id": str(uuid.uuid4()),
                "card_id": got["card_id"],
                "revision": got["revision"],
                "slot_id": None,
                "kind": "dismiss",
                "at": server.time.timestamp(),
            }
        )
        assert hers.answer()["type"] == "feedback.saved"
    return got


def about(server, me: dict, other: dict, chat: str, event_id: str) -> None:
    """What the app cannot send yet: a report and a test payment."""
    rows = [
        m.AccountReport(
            client_id=uuid.uuid4(),
            reporter_id=uuid.UUID(me["account_id"]),
            reported_id=uuid.UUID(other["account_id"]),
            conversation_id=uuid.UUID(chat),
            event_id=uuid.UUID(event_id),
            kind="person",
            reason="scam",
        ),
        m.SandboxAction(
            account_id=uuid.UUID(me["account_id"]),
            client_id=uuid.uuid4(),
            conversation_id=uuid.UUID(chat),
            kind="test_code",
        ),
    ]

    async def save(db) -> None:
        db.add_all(rows)

    server.db(save)


@pytest.fixture
def world(checking_server):
    """Sara, Omar and Mona all know each other, and each of the three chats holds something of everything."""
    server = checking_server
    world = World(server)
    for me, other in ((world.sara, world.omar), (world.omar, world.mona), (world.mona, world.sara)):
        chat = world.chat(me, other)
        got = scam(server, me, other, chat)
        about(server, me, other, chat, got["event_id"])
        about(server, other, me, chat, got["event_id"])
        assert server.ask(me, "PATCH", f"/v1/contacts/{other['account_id']}", {"saved_name": "Friend"}).is_success
    call_id = world.talking()
    world.ask(world.omar, call_id, "end")
    missed = world.call(world.mona, world.omar)["call_id"]
    world.ask(world.mona, missed, "cancel")
    server.client.portal.call(server.tools.worker.idle)
    for me, other in ((world.sara, world.omar), (world.omar, world.sara), (world.omar, world.mona)):
        send_note(server, me, world.chat(me, other))
    server.client.portal.call(server.tools.worker.idle)
    for me, other in ((world.omar, world.mona), (world.mona, world.sara)):
        assert server.ask(me, "PUT", f"/v1/blocks/{other['account_id']}", {}).is_success
    server.code("omar@mail.example")

    async def google(db) -> None:
        mine = m.AccountRow.email == "omar@mail.example"
        await db.execute(update(m.AccountRow).where(mine).values(google_sub="omar-at-google"))

    server.db(google)
    return world


def test_every_table_holds_something(world):
    """Otherwise the next test proves nothing for that table."""
    empty = {name for name, count in counts(world.server).items() if count == 0}
    assert empty == {"deleted_accounts", "admin_actions"}


def test_nothing_of_the_account_is_left(world, logs):
    server, omar = world.server, world.omar
    chats = [world.chat(omar, other) for other in (world.sara, world.mona)]
    mine = {omar["account_id"], *chats}
    in_chats = [uuid.UUID(one) for one in chats]
    for column, where in (
        (m.Event.event_id, m.Event.conversation_id),
        (m.Card.card_id, m.Card.conversation_id),
        (m.Call.call_id, m.Call.conversation_id),
    ):
        found = ids(server, column, where.in_(in_chats))
        assert found
        mine |= found
    words = {"omar@mail.example", "omar-at-google", "phone-of-omar", "Omar"} | mine
    before = everything(server)
    assert all(one in before for one in words)
    others = ids(server, m.Event.event_id, m.Event.conversation_id == uuid.UUID(world.chat(world.mona, world.sara)))

    delete(server, omar)
    run(server)

    left = everything(server)
    assert {one for one in words if one in left} == set()
    # Also not in what waits for the others: only that he is gone.
    waiting = [
        server.tools.queue.read(one)
        for one in server.db(lambda db: _all(db, m.QueueItem))
        if any(word in str(server.tools.queue.read(one)) for word in words)
    ]
    assert {one["kind"] for one in waiting} == {"contact.gone"}
    assert len(waiting) == 2
    assert files(server) == []
    # The chat of the other two is as before.
    assert ids(server, m.Event.event_id) == others
    assert all(counts(server)[one] for one in ("cards", "decisions", "slots", "account_reports", "sandbox_actions"))
    # The hash that repeats the deletion after a backup.
    [row] = server.db(lambda db: _all(db, m.DeletedAccount))
    assert row.account_hash == account_hash(server.tools.settings, uuid.UUID(omar["account_id"]))
    written = logs.getvalue()
    assert '"accounts_deleted", "count": 1' in written
    assert omar["account_id"] not in written


async def _all(db, table) -> list:
    return list(await db.scalars(select(table)))


def test_the_others_hear_of_it_once(world):
    server = world.server
    delete(server, world.omar)
    with server.live(world.sara) as hers:
        while (item := hers.next())["type"] == "item" and item["kind"] != "decision":
            pass
        server.client.portal.call(server.tools.deletion.run, server.time)
        while item.get("kind") != "contact.gone":
            item = hers.next()
        assert item["account_id"] == world.omar["account_id"]
        hers.send({"type": "ack", "item_ids": [item["item_id"]]})
        hers.ping()
    run(server)
    people = server.ask(world.sara, "GET", "/v1/contacts").json()
    assert world.omar["account_id"] not in str(people)
    assert world.mona["account_id"] in str(people)
    with server.live(world.sara) as hers:
        hers.send(
            {
                "type": "message.send",
                "client_id": str(uuid.uuid4()),
                "conversation_id": world.chat(world.sara, world.omar),
                "text": "Are you there?",
            }
        )
        assert hers.answer()["code"] == "not_your_chat"


def test_the_email_is_free_again(server):
    first = server.person("Omar")
    delete(server, first)
    answer = server.verify("omar@mail.example", server.code("omar@mail.example"))
    assert answer.json()["error"]["code"] == "deleted"
    run(server)
    answer = server.verify("omar@mail.example", server.code("omar@mail.example"))
    assert answer.json()["error"]["code"] == "invite_needed"
    assert server.person("Omar")["account_id"] != first["account_id"]


def test_the_phone_hears_it_at_once(server):
    omar = server.person("Omar")
    with server.live(omar) as phone:
        delete(server, omar)
        assert phone.next() == {"type": "signed_out", "why": "deleted"}


@pytest.mark.parametrize("who", ["sara", "omar"])
def test_a_call_ends_with_the_account(checking_server, who):
    world = World(checking_server)
    call_id = world.talking()
    delete(world.server, getattr(world, who))
    other = world.omar if who == "sara" else world.sara
    assert world.state(call_id, other) == ("ended", "hung_up")
    assert world.rooms.people == {}
    run(world.server)
    world.later(60)
    assert world.rows() == []


@pytest.mark.parametrize("status", ["suspended", "deleting"])
def test_a_call_ends_when_the_team_closes_an_account(server, status):
    """Its commands are another program. The server sees it when it looks at the call the next time."""
    world = World(server)
    call_id = world.talking()

    async def close(db) -> None:
        mine = m.AccountRow.account_id == uuid.UUID(world.omar["account_id"])
        await db.execute(update(m.AccountRow).where(mine).values(status=status))

    server.db(close)
    world.later(6)
    assert world.state(call_id) == ("ended", "hung_up")


def test_words_that_come_too_late_bring_nothing_back(checking_server):
    """The engine still has work of a chat that is gone."""
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = uuid.UUID(chat_of(server, sam, mona))
    got = scam(server, sam, mona, str(chat))
    delete(server, sam)
    run(server)
    server.client.portal.call(server.tools.worker.wake, chat)
    server.client.portal.call(server.tools.worker.idle)
    told = server.client.portal.call(server.tools.worker._add_facts, uuid.UUID(got["event_id"]), chat, [])
    assert told == []
    left = counts(server)
    assert (left["events"], left["cards"], left["conversations"], left["engine_states"]) == (0, 0, 0, 0)


def test_only_closed_accounts_go(world):
    before = counts(world.server)
    run(world.server)
    assert counts(world.server) == before


def test_one_that_fails_does_not_stop_the_others(server, logs):
    first, second = server.person("Omar"), server.person("Mona")
    server.db(lambda db: db.execute(text("CREATE TABLE extra (whose uuid REFERENCES accounts (account_id))")))
    whose = {"whose": first["account_id"]}
    server.db(lambda db: db.execute(text("INSERT INTO extra VALUES (:whose)"), whose))
    delete(server, first), delete(server, second)
    run(server)
    # A forgotten table stops the deletion as a whole, and it is seen. Nothing is half deleted.
    assert ids(server, m.AccountRow.account_id) == {first["account_id"]}
    assert ids(server, m.Session.account_id) == {first["account_id"]}
    assert "account_not_deleted" in logs.getvalue()


def test_the_engine_and_the_deletion_do_not_wait_for_each_other(checking_server, logs):
    """The end of the call is new work for the engine in the same chat, at the same moment."""
    world = World(checking_server)
    for one, other in ((world.sara, world.omar), (world.omar, world.mona)):
        call_id = world.call(one, other)["call_id"]
        world.ask(other, call_id, "answer")
        world.ask(other, call_id, "notice", {"accept": True})
        world.rooms.people[uuid.UUID(call_id)] = 2
        world.look(call_id)
        delete(world.server, one)
        run(world.server)
        assert ids(world.server, m.AccountRow.account_id, m.AccountRow.status == "deleting") == set()
    written = logs.getvalue()
    assert "account_not_deleted" not in written
    assert "engine_failed" not in written
