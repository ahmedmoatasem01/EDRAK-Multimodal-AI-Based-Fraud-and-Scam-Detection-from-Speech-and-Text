"""Task 10.1: the team hears when something does not work."""

import asyncio
import logging
import os
import smtplib
from collections import namedtuple
from datetime import UTC, datetime, timedelta

import pytest
from edrak_server.config import Settings
from edrak_server.services import alarms
from edrak_server.services.alarms import WORDS, Alarms, CountsErrors, backup_is_old, disk_is_full
from edrak_server.services.email import Mailer

START = datetime(2026, 12, 26, 12, tzinfo=UTC)
MINUTE = timedelta(minutes=1)


class World:
    def __init__(self) -> None:
        self.now, self.wrong, self.told = START, set(), []
        self.alarms = Alarms({name: self._look(name) for name in ("calls", "disk")}, self._tell, lambda: self.now)

    def _look(self, name: str):
        async def look() -> bool:
            if "broken" in self.wrong:
                raise RuntimeError
            return name in self.wrong

        return look

    async def _tell(self, wrong: list[str], over: list[str]) -> None:
        self.told.append((wrong, over))

    def look(self, *wrong: str, times: int = 1) -> list:
        """What the team heard in these minutes."""
        self.wrong, self.told = set(wrong), []
        for _ in range(times):
            self.now += MINUTE
            asyncio.run(self.alarms.look())
        return self.told


@pytest.fixture
def world() -> World:
    return World()


def test_one_bad_moment_is_no_alarm(world):
    assert world.look("calls") == []
    assert world.look() == []
    assert world.look("calls") == []
    assert world.alarms.quiet


def test_an_alarm_comes_once_a_day_and_says_when_it_is_over(world):
    assert world.look("calls", times=2) == [(["calls"], [])]
    assert not world.alarms.quiet
    assert world.look("calls", times=60) == []
    world.now += timedelta(days=1)
    assert world.look("calls") == [(["calls"], [])]
    # Another trouble comes with what still lasts.
    assert world.look("calls", "disk", times=2) == [(["calls", "disk"], [])]
    assert world.look("disk", times=4) == []
    assert world.look("disk") == [(["disk"], ["calls"])]
    assert world.look(times=5) == [([], ["disk"])]
    assert world.alarms.quiet


def test_something_that_comes_and_goes_does_not_fill_the_mailbox(world):
    assert world.look("calls", times=2) == [(["calls"], [])]
    for _ in range(20):
        assert world.look(times=3) == []
        assert world.look("calls", times=3) == []
    assert not world.alarms.quiet


def test_a_look_that_fails_or_takes_too_long_is_a_trouble(world, monkeypatch):
    assert world.look("broken", times=2) == [(["calls", "disk"], [])]
    monkeypatch.setattr(alarms, "_ANSWER_S", 0.01)

    async def never() -> bool:
        await asyncio.sleep(60)
        return False

    slow = Alarms({"calls": never}, world._tell, lambda: world.now)
    world.told = []
    asyncio.run(slow.look())
    asyncio.run(slow.look())
    assert world.told == [(["calls"], [])]


def test_the_backup(tmp_path):
    mark = tmp_path / "backup"
    # A new machine gets a moment for its first one.
    assert not backup_is_old(mark, START, START + 20 * MINUTE)
    assert backup_is_old(mark, START, START + 40 * MINUTE)
    mark.touch()
    os.utime(mark, (START.timestamp(), START.timestamp()))
    assert not backup_is_old(mark, START, START + timedelta(hours=25))
    assert backup_is_old(mark, START, START + timedelta(hours=27))


@pytest.mark.parametrize(
    ("total", "free", "full"), [(40, 10, False), (40, 1.5, True), (500, 3, False), (10, 1.5, False), (10, 0.9, True)]
)
def test_the_disk(monkeypatch, tmp_path, total, free, full):
    disk = namedtuple("Disk", "total free")(total * 1024**3, free * 1024**3)
    monkeypatch.setattr(alarms.shutil, "disk_usage", lambda folder: disk)
    assert disk_is_full(tmp_path) is full


def test_many_errors():
    now = START
    counts = CountsErrors(lambda: now)
    logger = logging.getLogger("alarms-test")
    logger.addHandler(counts)
    for _ in range(20):
        logger.error("one")
        logger.warning("no error")
    assert not asyncio.run(counts.too_many())
    logger.error("one more")
    assert asyncio.run(counts.too_many())
    now += timedelta(hours=2)
    assert not asyncio.run(counts.too_many())


class Post:
    def __init__(self) -> None:
        self.sent, self.away, self.no_such_address = [], False, False

    def __call__(self, *_, **__) -> "Post":
        if self.away:
            raise ConnectionRefusedError
        return self

    def __enter__(self) -> "Post":
        return self

    def __exit__(self, *_) -> None: ...

    def noop(self) -> None: ...

    def send_message(self, message) -> None:
        if self.no_such_address:
            raise smtplib.SMTPRecipientsRefused({})
        self.sent.append((message["To"], message["Subject"], message.get_content()))


def test_the_email(monkeypatch):
    post = Post()
    monkeypatch.setattr(smtplib, "SMTP", post)
    mailer = Mailer(Settings(team_email="team@mail.example"))
    asyncio.run(mailer.alarm([WORDS["calls"]], []))
    asyncio.run(mailer.alarm([], [WORDS["calls"]]))
    (to, subject, text), (_, over, last) = post.sent
    assert (to, subject) == ("team@mail.example", "EDRAK: something does not work")
    assert "- LiveKit does not answer" in text and "RUNBOOK.md" in text
    assert over == "EDRAK: it works again"
    assert "Nothing is wrong now." in last and "LiveKit" in last


def test_a_wrong_address_is_no_trouble_and_a_dead_mailbox_is(monkeypatch):
    post = Post()
    monkeypatch.setattr(smtplib, "SMTP", post)
    mailer = Mailer(Settings())
    post.no_such_address = True
    asyncio.run(mailer.send_code("nobody@mail.example", "123456"))
    assert mailer.fails
    assert asyncio.run(mailer.answers()) and not mailer.fails
    post.away = True
    asyncio.run(mailer.send_code("nobody@mail.example", "123456"))
    assert not asyncio.run(mailer.answers()) and mailer.fails
