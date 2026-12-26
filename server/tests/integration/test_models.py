"""What the database refuses by itself, also when the code above it has a mistake."""

import asyncio
import uuid
from datetime import UTC, datetime, timedelta

import pytest
from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.db.session import make_engine, make_sessions
from sqlalchemy import func, select
from sqlalchemy.exc import DBAPIError, IntegrityError

NOW = datetime(2026, 12, 25, 9, 41, tzinfo=UTC)
A, B = uuid.UUID(int=1), uuid.UUID(int=2)
CHAT = uuid.UUID(int=10)


def save(url: str, *steps: list) -> str | None:
    """Saves each list of rows in a transaction of its own. Gives back the rule that refused the last one."""

    async def run() -> str | None:
        engine = make_engine(Settings(database_url=url))
        try:
            for number, rows in enumerate(steps):
                try:
                    async with make_sessions(engine).begin() as session:
                        for row in rows:
                            session.add(row)
                            await session.flush()
                except IntegrityError as error:
                    assert number == len(steps) - 1, error
                    return error.orig.__cause__.constraint_name
            return None
        finally:
            await engine.dispose()

    return asyncio.run(run())


def account(number: uuid.UUID, email: str | None = None) -> m.AccountRow:
    return m.AccountRow(account_id=number, email=email or f"{number.int}@mail.example")


def people() -> list:
    return [account(A), account(B), m.Conversation(conversation_id=CHAT, account_a_id=A, account_b_id=B)]


def event(seq: int, **values) -> m.Event:
    values = {"channel": "chat", "sender_account_id": A, "conversation_id": CHAT, "occurred_at": NOW} | values
    return m.Event(seq=seq, **values)


def device(number: int, **values) -> m.Device:
    values = {"account_id": A, "platform": "android", "app_version": "1.0.0"} | values
    return m.Device(device_id=uuid.UUID(int=number), **values)


def test_an_email_belongs_to_one_account(database):
    assert save(database, [account(A, "nour@mail.example")], [account(B, "nour@mail.example")]) == "uq_accounts_email"


def test_an_email_is_saved_in_small_letters(database):
    assert save(database, [account(A, "Nour@mail.example")]) == "ck_accounts_email_small"


def test_an_account_has_one_active_phone(database):
    assert save(database, [account(A), device(1, active=False), device(2)], [device(3)]) == "uq_devices_one_active"


def test_two_accounts_can_use_one_phone(database):
    assert save(database, [account(A), account(B), device(1), device(1, account_id=B)]) is None


def test_two_people_have_one_chat(database):
    again = m.Conversation(account_a_id=A, account_b_id=B)
    assert save(database, people(), [again]) == "uq_conversations_account_a_id_account_b_id"


def test_a_chat_the_other_way_round_is_refused(database):
    turned = m.Conversation(account_a_id=B, account_b_id=A)
    assert save(database, [account(A), account(B)], [turned]) == "ck_conversations_in_order"


def test_a_number_in_a_chat_is_used_once(database):
    assert save(database, people(), [event(1)], [event(1)]) == "uq_events_conversation_id_seq"


def test_a_message_that_comes_twice_is_one(database):
    client = uuid.uuid4()
    first, again = event(1, client_id=client), event(2, client_id=client)
    assert save(database, people(), [first], [again]) == "uq_events_client_id"


def test_the_parts_of_a_note_and_the_events_of_the_server_do_not_clash(database):
    client = uuid.uuid4()
    parts = [event(seq, client_id=client, part=seq, channel="voice_note") for seq in (1, 2)]
    own = [event(seq, channel="call_segment") for seq in (3, 4)]
    assert save(database, people(), [*parts, *own]) is None


def test_a_call_that_ended_says_why(database):
    values = {"conversation_id": CHAT, "caller_id": A, "callee_id": B}
    ringing = m.Call(client_id=uuid.uuid4(), state="ringing", **values)
    ended = m.Call(client_id=uuid.uuid4(), state="ended", **values)
    assert save(database, people(), [ringing], [ended]) == "ck_calls_end_has_reason"


def test_an_unknown_word_is_refused(database):
    assert save(database, people(), [event(1, channel="sms")]) == "ck_events_channel_known"


def test_an_account_does_not_disappear_with_its_chats(database):
    async def delete() -> None:
        engine = make_engine(Settings(database_url=database))
        try:
            async with make_sessions(engine).begin() as session:
                await session.delete(await session.get(m.AccountRow, A))
        finally:
            await engine.dispose()

    assert save(database, people()) is None
    with pytest.raises(IntegrityError):
        asyncio.run(delete())


def test_the_queue_keeps_the_order(database):
    async def order() -> list[uuid.UUID]:
        engine = make_engine(Settings(database_url=database))
        try:
            async with make_sessions(engine)() as session:
                found = await session.scalars(select(m.QueueItem.item_id).order_by(m.QueueItem.position))
                return list(found)
        finally:
            await engine.dispose()

    items = [
        m.QueueItem(
            item_id=uuid.uuid4(),
            recipient_account_id=A,
            kind="contact.gone",
            payload=b"x",
            key_id="1",
            expires_at=NOW + timedelta(days=30),
        )
        for _ in range(20)
    ]
    assert save(database, people(), items) is None
    assert asyncio.run(order()) == [item.item_id for item in items]


def test_an_error_hides_the_values_of_the_query(database):
    """PostgreSQL itself can still repeat a value, so the logs leave out the text of every error (task 4.1)."""

    async def wrong() -> None:
        engine = make_engine(Settings(database_url=database))
        try:
            async with engine.connect() as connection:
                await connection.execute(select(func.to_date("nour@mail.example", "YYYY")))
        finally:
            await engine.dispose()

    with pytest.raises(DBAPIError) as error:
        asyncio.run(wrong())
    assert "[SQL parameters hidden due to hide_parameters=True]" in str(error.value)
