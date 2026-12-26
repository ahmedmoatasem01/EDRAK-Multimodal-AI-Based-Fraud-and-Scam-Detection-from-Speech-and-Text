"""Task 10.1: what the real server finds wrong with itself."""

from dataclasses import replace
from datetime import UTC, datetime, timedelta
from types import SimpleNamespace

import pytest
from chat_world import chat_of, says
from edrak_server.db import models as m
from edrak_server.services.alarms import WORDS
from sqlalchemy import update


@pytest.fixture
def look(checking_server, monkeypatch):
    """Two minutes pass. Gives back what the team hears."""
    server = checking_server
    heard = []

    async def alarm(wrong: list[str], over: list[str]) -> None:
        heard.append((wrong, over))

    monkeypatch.setattr(server.tools.mailer, "alarm", alarm, raising=False)
    monkeypatch.setattr(server.tools.mailer, "fails", False, raising=False)
    # The disk of this computer is not part of the test.
    empty = SimpleNamespace(total=10**12, free=10**12)
    monkeypatch.setattr("shutil.disk_usage", lambda folder: empty)
    server.tools.settings = replace(server.tools.settings, team_email="team@mail.example")

    async def answers() -> bool:
        return True

    monkeypatch.setattr(server.tools.rooms, "answers", answers)
    server.client.portal.call(server.tools.worker.idle)

    def run(times: int = 2) -> list:
        heard.clear()
        for _ in range(times):
            server.client.portal.call(server.tools.alarms.look)
        return list(heard)

    return run


def health(server) -> str:
    return server.client.get("/v1/health").json()["status"]


def test_nothing_is_wrong(checking_server, look):
    assert look() == []
    assert health(checking_server) == "ok"


def test_the_engine_does_not_check(checking_server, look, monkeypatch):
    server = checking_server
    monkeypatch.setattr(server.tools.worker, "_broken", 3)
    assert look() == [([WORDS["checking"]], [])]
    assert health(server) == "trouble"
    monkeypatch.setattr(server.tools.worker, "_broken", 0)
    assert look(5) == [([], [WORDS["checking"]])]
    assert health(server) == "ok"


def test_a_message_waits_too_long(checking_server, look):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his:
        says(his, chat, "hello")
    server.client.portal.call(server.tools.worker.idle)
    server.db(lambda db: db.execute(update(m.Event).values(analysed_at=None)))
    assert look() == []
    server.time += timedelta(minutes=11)
    assert look() == [([WORDS["waiting"]], [])]


def test_livekit_and_the_listener_are_away(checking_server, look, monkeypatch):
    server = checking_server

    async def answers() -> bool:
        return False

    monkeypatch.setattr(server.tools.rooms, "answers", answers)
    # Only a release that can hear needs a listener.
    monkeypatch.setattr(type(server.tools.in_use.slots.speech_calls), "kind", "real")
    assert look() == [([WORDS["calls"], WORDS["listener"]], [])]


def test_the_database_is_away(checking_server, look, monkeypatch):
    def away():
        raise ConnectionRefusedError

    server = checking_server
    monkeypatch.setattr(server.tools, "sessions", away)
    assert look() == [([WORDS["database"]], [])]
    assert health(server) == "trouble"


def test_the_backup_is_old(checking_server, look, tmp_path):
    server = checking_server
    server.tools.settings = replace(server.tools.settings, backup_mark=str(tmp_path / "backup"))
    server.time = datetime.now(UTC)
    assert look() == []
    server.time += timedelta(hours=1)
    assert look() == [([WORDS["backup"]], [])]
