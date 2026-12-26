"""Task 8.1: how long every table is kept, with a moved clock."""

import uuid
from datetime import timedelta

import pytest
from chat_world import chat_of, decision, says
from edrak_server.db import models as m
from edrak_server.services.retention import STEPS
from sqlalchemy import func, select, text, update

SCAM = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"


def clean(server) -> None:
    server.client.portal.call(server.tools.retention.clean, server.time)


def count(server, *tables) -> list[int]:
    async def read(db) -> list[int]:
        return [await db.scalar(select(func.count()).select_from(one)) for one in tables]

    return server.db(read)


def put(server, *rows) -> None:
    async def save(db) -> None:
        for one in rows:
            db.add(one)
            await db.flush()

    server.db(save)


@pytest.fixture
def two(checking_server):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    server.sam, server.mona, server.chat = sam, mona, chat_of(server, sam, mona)
    return server


def scam(server, words: str = SCAM) -> dict:
    with server.live(server.sam) as his, server.live(server.mona) as hers:
        sent = says(his, server.chat, words)
        got = decision(hers, sent["event_id"])
        decision(his, sent["event_id"])
        his.ping(), hers.ping()
    return got


def back(server) -> None:
    """After a long time both phones have to sign in again."""
    server.sam, server.mona = server.sign_in("sam@mail.example"), server.sign_in("mona@mail.example")


def feedback(server, me: dict, about: dict, kind: str, at: float) -> dict:
    with server.live(me) as phone:
        phone.send(
            {
                "type": "feedback",
                "client_id": str(uuid.uuid4()),
                "card_id": about["card_id"],
                "revision": about["revision"],
                "slot_id": None,
                "kind": kind,
                "at": at,
            }
        )
        return phone.answer()


FOUND = (m.Card, m.S1Output, m.Slot, m.DecisionRow, m.EngineState, m.Feedback, m.Event)


def test_what_the_engine_found_goes_after_90_days(two):
    got = scam(two)
    # The clock of this phone is wrong by years.
    assert feedback(two, two.mona, got, "dismiss", two.time.timestamp() + 1e8)["type"] == "feedback.saved"
    two.later(days=14, minutes=1)
    two.client.portal.call(two.tools.worker.look_at_the_time)
    two.client.portal.call(two.tools.worker.idle)
    two.later(days=75, minutes=-2)
    clean(two)
    before = count(two, *FOUND)
    assert all(before), before
    two.later(days=1, minutes=2)
    clean(two)
    # The request ended by itself 14 days after the message. That decision goes 14 days later.
    assert count(two, *FOUND) == [0, 0, 0, 1, 0, 0, 0]
    two.later(days=15)
    clean(two)
    assert count(two, *FOUND) == [0] * len(FOUND)
    assert count(two, m.Conversation, m.ConversationMember, m.AccountRow, m.Contact)[:3] == [1, 2, 2]


def test_an_open_chat_keeps_its_state(two):
    scam(two)
    for _ in range(4):
        two.later(days=30)
        back(two)
        scam(two, "See you tomorrow.")
        clean(two)
    assert count(two, m.EngineState) == [2]

    async def oldest(db):
        return await db.scalar(select(func.min(m.Card.created_at)))

    assert two.time - two.db(oldest) < timedelta(days=90)


def test_after_a_long_silence_the_phone_still_takes_the_new_warning(two):
    """The phone keeps the decision with the highest number. If they began again at 1, it would ignore the next ones."""
    for _ in range(3):
        last = scam(two)
    two.later(days=200)
    clean(two)
    assert count(two, m.DecisionRow, m.EngineState) == [0, 0]
    back(two)
    new = scam(two)
    assert new["decision_seq"] > last["decision_seq"]
    assert (new["level"], new["ui"]["sound"]) == ("WARN", True)
    two.later(days=200)
    clean(two)
    back(two)
    assert scam(two)["decision_seq"] > new["decision_seq"]


def test_the_numbers_go_on_also_when_the_engine_fails(two, monkeypatch):
    last = scam(two)
    two.later(days=200)
    clean(two)
    back(two)

    def fails(*_, **__):
        raise ValueError

    monkeypatch.setattr(two.tools.worker._engine, "analyse", fails)
    new = scam(two)
    assert new["checked"] is False
    assert new["decision_seq"] == last["decision_seq"] + 1


def test_only_old_rows_go(two):
    """The same chat, an old message and a new one."""
    scam(two)
    two.later(days=80)
    back(two)
    new = scam(two, "See you tomorrow.")
    two.later(days=20)
    clean(two)

    async def read(db):
        return set(await db.scalars(select(m.Card.event_id))), set(await db.scalars(select(m.Event.event_id)))

    cards, events = two.db(read)
    assert cards == events == {uuid.UUID(new["event_id"])}
    assert count(two, m.EngineState) == [2]


def test_calls_go_after_90_days(two):
    sam, mona = (uuid.UUID(one["account_id"]) for one in (two.sam, two.mona))
    call = m.Call(
        call_id=uuid.uuid4(),
        conversation_id=uuid.UUID(two.chat),
        client_id=uuid.uuid4(),
        caller_id=sam,
        callee_id=mona,
        state="ended",
        end_reason="hung_up",
        created_at=two.time,
        ended_at=two.time,
    )
    event = m.Event(
        conversation_id=uuid.UUID(two.chat),
        seq=1,
        channel="call_ended",
        sender_account_id=sam,
        call_id=call.call_id,
        occurred_at=two.time,
        received_at=two.time,
        analysed_at=two.time,
    )
    put(two, call, event)
    two.later(days=89)
    clean(two)
    assert count(two, m.Call, m.Event) == [1, 1]
    two.later(days=1)
    clean(two)
    assert count(two, m.Call, m.Event) == [0, 0]


def test_a_report_stays_90_days_after_it_was_closed(two):
    event_id = uuid.UUID(scam(two)["event_id"])
    sam, mona = (uuid.UUID(one["account_id"]) for one in (two.sam, two.mona))
    report = m.AccountReport(
        client_id=uuid.uuid4(),
        reporter_id=mona,
        reported_id=sam,
        conversation_id=uuid.UUID(two.chat),
        event_id=event_id,
        kind="missed_scam",
        reason="scam",
        at=two.time,
    )
    put(two, report)
    two.later(days=200)
    clean(two)
    [left] = two.db(lambda db: _all(db, m.AccountReport))
    # Open for 200 days: it waits for the team, but the message is gone.
    assert (left.status, left.event_id) == ("open", None)
    two.db(lambda db: db.execute(update(m.AccountReport).values(status="closed", closed_at=two.time)))
    two.later(days=89)
    clean(two)
    assert count(two, m.AccountReport) == [1]
    two.later(days=1)
    clean(two)
    assert count(two, m.AccountReport) == [0]


async def _all(db, table) -> list:
    return list(await db.scalars(select(table)))


def test_codes_invites_sessions_and_phones(server):
    old = server.join("mona@mail.example")
    server.invite(expires_at=server.time + timedelta(days=7))
    server.code("nobody@mail.example")
    server.later(hours=23)
    clean(server)
    assert count(server, m.EmailCode, m.Invite, m.Session, m.Device) == [2, 2, 1, 1]
    # Another phone: the first one is signed out, and is told so when it comes.
    server.later(hours=2)
    clean(server)
    assert count(server, m.EmailCode) == [0]
    server.sign_in("mona@mail.example")
    server.later(days=29)
    clean(server)
    assert count(server, m.Session, m.Device) == [2, 2]
    answer = server.client.post("/v1/auth/refresh", json={"refresh": old["refresh"]})
    assert answer.json()["error"]["code"] == "other_phone"
    server.later(days=1)
    clean(server)
    # The new phone never came again. Its session is over, but it is still the phone of this account.
    assert count(server, m.Session, m.Device) == [0, 1]
    server.later(days=59)
    clean(server)
    assert count(server, m.Invite) == [1]
    server.later(days=8)
    clean(server)
    assert count(server, m.Invite, m.AccountRow) == [0, 1]


def test_the_lists_of_the_team(server):
    put(
        server,
        m.DeletedAccount(account_hash=b"1", done_at=server.time),
        m.AdminAction(member="Test", command="invites", at=server.time),
    )
    server.later(days=29)
    clean(server)
    assert count(server, m.DeletedAccount, m.AdminAction) == [1, 1]
    server.later(days=1)
    clean(server)
    assert count(server, m.DeletedAccount, m.AdminAction) == [0, 1]
    server.later(days=334)
    clean(server)
    assert count(server, m.AdminAction) == [1]
    server.later(days=1)
    clean(server)
    assert count(server, m.AdminAction) == [0]


def test_one_step_that_fails_does_not_stop_the_others(server, logs):
    put(server, m.DeletedAccount(account_hash=b"1", done_at=server.time))
    server.later(days=31)
    server.db(lambda db: db.execute(text("ALTER TABLE cards RENAME TO elsewhere")))
    clean(server)
    assert count(server, m.DeletedAccount) == [0]
    written = logs.getvalue()
    assert "cards_not_cleaned" in written
    assert "deleted_cleaned" in written


def test_every_table_has_an_answer():
    """A new table needs a line in section 7 of the plan, and a step here or a reason."""
    cleaned = (
        {"delivery_queue", "voice_notes", "email_codes", "invites", "sessions", "devices", "decisions"}
        | {"feedback", "cards", "s1_outputs", "engine_states", "slots", "account_reports", "events", "calls"}
        | {"deleted_accounts", "admin_actions"}
    )
    with_the_account = {"accounts", "contacts", "blocks", "conversations", "conversation_members"}
    until_the_pilot_report = {"sandbox_actions", "releases"}
    assert cleaned | with_the_account | until_the_pilot_report == set(m.Base.metadata.tables)
    assert len(STEPS) == 14
