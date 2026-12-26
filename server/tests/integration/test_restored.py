"""Task 8.3: a backup comes back. The scripts around it are tried by infra/check_pilot.sh."""

import asyncio
import io
import uuid
from collections.abc import Callable

import pytest
from call_world import World
from chat_world import decision, everything, says
from edrak_server.cli import main
from edrak_server.db import models as m
from edrak_server.services.restored import FAR, read_list
from sqlalchemy import func, make_url, select, text
from sqlalchemy.ext.asyncio import create_async_engine

SCAM = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"


@pytest.fixture
def copy(database: str, admin: Callable[..., None]):
    """The database of now as a backup keeps it: without what waits for a phone, and without codes."""
    name = f"edrak_test_{uuid.uuid4().hex}"
    address = make_url(database).set(database=name).render_as_string(hide_password=False)

    def make() -> str:
        admin(f"CREATE DATABASE {name} TEMPLATE {make_url(database).database}")

        async def empty() -> None:
            engine = create_async_engine(address)
            async with engine.begin() as db:
                await db.execute(text("TRUNCATE delivery_queue, voice_notes, email_codes"))
            await engine.dispose()

        asyncio.run(empty())
        return address

    yield make
    admin(f"DROP DATABASE IF EXISTS {name} WITH (FORCE)")


def scam(server, me: dict, other: dict, chat: str) -> tuple[dict, dict]:
    with server.live(me) as his, server.live(other) as hers:
        sent = says(his, chat, SCAM)
        got = decision(hers, sent["event_id"])
        decision(his, sent["event_id"])
        his.ping(), hers.ping()
    return sent, got


def the_list(server) -> str:
    """As backup.sh writes it."""

    async def read(db) -> str:
        rows = await db.execute(
            text("SELECT encode(account_hash, 'hex'), extract(epoch FROM done_at)::bigint FROM deleted_accounts")
        )
        return "\n".join(f"{hashed} {at}" for hashed, at in rows)

    return server.db(read)


def test_a_backup_comes_back(start, copy, monkeypatch, capsys):
    with start() as server:
        world = World(server)
        sara, omar, mona = world.sara, world.omar, world.mona
        with_omar, with_mona = world.chat(sara, omar), world.chat(mona, sara)
        scam(server, omar, sara, with_omar)
        scam(server, mona, sara, with_mona)
        # In that night they are talking.
        world.talking()
        now = server.time
    backup = copy()

    with start() as server:
        server.time = now
        server.client.portal.call(server.tools.worker.idle)
        # After the backup: more warnings, and one account is deleted.
        for _ in range(3):
            last_sent, last = scam(server, mona, sara, with_mona)
        assert server.ask(omar, "DELETE", "/v1/me").is_success
        server.client.portal.call(server.tools.deletion.run, server.time)
        assert omar["account_id"] not in everything(server)
        deleted = the_list(server)
        settings = server.tools.settings

    with start(database_url=backup) as server:
        assert omar["account_id"] in everything(server)
        settings = server.tools.settings
        monkeypatch.setattr("sys.stdin", io.StringIO(deleted))
        assert main(["--member", "Ahmed", "after-restore"], settings=settings) == 0
        assert "Deleted again: 1 accounts, of 1 in the list." in capsys.readouterr().out

    with start(database_url=backup) as server:
        server.time = now
        server.client.portal.call(server.tools.worker.idle)
        left = everything(server)
        for one in (omar["account_id"], "omar@mail.example", with_omar):
            assert one not in left

        async def look(db) -> tuple:
            open_calls = select(func.count()).select_from(m.Call).where(m.Call.state != "ended")
            open_events = select(func.count()).select_from(m.Event).where(m.Event.analysed_at.is_(None))
            commands = select(m.AdminAction.command)
            return await db.scalar(open_calls), await db.scalar(open_events), list(await db.scalars(commands))

        assert server.db(look) == (0, 0, ["after-restore"])
        # The phones already have more messages and decisions than this database. The next ones must come after them.
        server.sign_in("sara@mail.example"), server.sign_in("mona@mail.example")
        sara, mona = server.sign_in("sara@mail.example"), server.sign_in("mona@mail.example")
        sent, got = scam(server, mona, sara, with_mona)
        assert sent["seq"] > last_sent["seq"]
        assert got["decision_seq"] > last["decision_seq"] > 1
        assert got["decision_seq"] > FAR
        assert got["level"] == "WARN"


def test_a_broken_list_changes_nothing(server, monkeypatch, capsys):
    server.person("Omar")
    monkeypatch.setattr("sys.stdin", io.StringIO("0123 1700000000\n"))
    assert main(["--member", "Ahmed", "after-restore"], settings=server.tools.settings) == 1
    assert "cannot be read" in capsys.readouterr().err

    async def numbers(db) -> int | None:
        return await db.scalar(select(func.max(m.ConversationMember.decision_seq)))

    assert server.db(numbers) in (None, 0)


def test_an_empty_list_is_fine():
    assert read_list(["", "\n"]) == {}
