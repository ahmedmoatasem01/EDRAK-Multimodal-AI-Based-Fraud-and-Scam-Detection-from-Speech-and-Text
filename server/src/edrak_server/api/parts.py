"""What the requests share: the services, and the shapes of Appendix C."""

import re
import uuid
from collections.abc import Callable
from datetime import UTC, datetime
from pathlib import Path
from typing import Annotated, Literal

from fastapi import Depends, Request
from pydantic import AfterValidator, BaseModel, StringConstraints
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession, async_sessionmaker

from edrak_server.config import Settings, needs_a_real_model
from edrak_server.db.session import make_engine, make_sessions
from edrak_server.engine.links import BRANDS_FILE, load_brands
from edrak_server.engine.releases import InUse, Releases
from edrak_server.engine.session import Engine
from edrak_server.errors import ApiError
from edrak_server.guard import RateLimit, one_place
from edrak_server.services.accounts import Accounts
from edrak_server.services.alarms import (
    WORDS,
    Alarms,
    CountsErrors,
    Look,
    backup_is_old,
    database_is_away,
    disk_is_full,
    messages_wait,
)
from edrak_server.services.calls import Calls
from edrak_server.services.deletion import Deletion
from edrak_server.services.email import Mailer
from edrak_server.services.feedback import Feedbacks
from edrak_server.services.google import Google
from edrak_server.services.keys import QueueKeys
from edrak_server.services.listeners import Listeners
from edrak_server.services.live import Live
from edrak_server.services.livekit import Rooms
from edrak_server.services.messages import Accepted, Messages
from edrak_server.services.names import plain_name
from edrak_server.services.notes import Notes
from edrak_server.services.people import People
from edrak_server.services.pilot import Sandbox
from edrak_server.services.profiles import Profiles
from edrak_server.services.push import Pushes, Sender
from edrak_server.services.push_apns import Apple
from edrak_server.services.push_fcm import Firebase
from edrak_server.services.queue import Queue
from edrak_server.services.reports import Reports
from edrak_server.services.retention import Retention
from edrak_server.services.sites import Question, Sites
from edrak_server.services.ticks import Ticks
from edrak_server.services.tokens import Tokens, Who
from edrak_server.worker import News, Worker


class Services:
    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self.engine: AsyncEngine = make_engine(settings)
        self.sessions: async_sessionmaker[AsyncSession] = make_sessions(self.engine)
        self.now: Callable[[], datetime] = lambda: datetime.now(UTC)
        self.mailer = Mailer(settings)
        self.accounts = Accounts(self.sessions, settings)
        self.tokens = Tokens(self.sessions, settings)
        self.google = Google(settings)
        self.live = Live(self.tokens.still_in)
        self.profiles = Profiles(self.sessions)
        self.people = People(self.sessions)
        self.reports = Reports(self.sessions)
        self.sandbox = Sandbox(self.sessions)
        self.ticks = Ticks(self.sessions)
        self.keys = QueueKeys(Path(settings.queue_key_dir), datetime.now(UTC))
        self.notes = Notes(self.sessions, settings, self.keys)
        self.queue = Queue(self.sessions, settings, self.keys)
        self.retention = Retention(self.sessions, self.queue, self.notes)
        self.releases = Releases(settings.releases_dir, only_real_text=needs_a_real_model(settings))
        self.rooms = Rooms(settings)
        self.listeners = Listeners(
            settings.note_wait_s,
            self.rooms,
            changed=self.look_at_the_parts,
            came=lambda: self.calls.listener_came(),
            heard=lambda call_id: self.calls.heard(call_id),
        )
        key = Path(settings.safe_browsing_file).read_text("utf-8").strip() if settings.safe_browsing_file else ""
        self.sites = Sites(now=lambda: self.now(), ages=settings.site_age == "on", key=key)
        self.worker: Worker | None = None
        if settings.checking == "on":
            self.worker = self._worker()
        self._parts = self.parts()
        self.messages = Messages(self.sessions, self.queue, checked=self.worker is not None)
        self.feedbacks = Feedbacks(self.sessions, self.worker, self.live.news_for)
        self.note_limit = RateLimit(settings.notes_per_hour / 60, settings.notes_per_hour)
        self.pushes = Pushes(self.sessions, settings, self.live, _senders(settings))
        self.calls = Calls(
            self.sessions,
            self.rooms,
            self.queue,
            self.live,
            self.pushes,
            self.tokens,
            self.listeners,
            self.worker,
            lambda: self.now(),
        )
        self.deletion = Deletion(
            self.sessions, settings, self.queue, self.notes, self.calls.end_all, self.live.news_for
        )
        # Somebody who calls again and again would be a way to wake a person at night.
        self.call_limit = RateLimit(settings.calls_per_hour / 60, settings.calls_at_once)
        self.search_limit = RateLimit(settings.searches_per_hour / 60, settings.searches_per_hour)
        self.report_limit = RateLimit(settings.reports_per_hour / 60, settings.reports_per_hour)
        self.team_mail_limit = RateLimit(1 / 60, 1)
        # A whole room can join at once behind one address, and then slowly.
        self.sign_in_limit = RateLimit(settings.sign_ins_per_minute, settings.sign_ins_at_once)

        self.errors = CountsErrors(self.now)
        self.alarms = Alarms(self._looks(), self._tell_the_team, lambda: self.now())

    def _looks(self) -> dict[str, Look]:
        """What can be wrong with this server."""
        started = self.now()

        async def not_checking() -> bool:
            return self.worker is not None and not self.worker.works

        async def no_listener() -> bool:
            """Only when the release in use can hear."""
            return self.in_use.slots.speech_calls.kind == "real" and not self.listeners.hears_calls

        async def no_calls() -> bool:
            return not await self.rooms.answers()

        async def old_backup() -> bool:
            mark = self.settings.backup_mark
            return bool(mark) and backup_is_old(Path(mark), started, self.now())

        async def full_disk() -> bool:
            return disk_is_full(Path(self.settings.queue_key_dir))

        async def no_email() -> bool:
            return self.mailer.fails and not await self.mailer.answers()

        return {
            "database": lambda: database_is_away(self.sessions),
            "checking": not_checking,
            "waiting": lambda: messages_wait(self.sessions, self.now()),
            "listener": no_listener,
            "calls": no_calls,
            "backup": old_backup,
            "disk": full_disk,
            "email": no_email,
            "errors": self.errors.too_many,
        }

    async def _tell_the_team(self, wrong: list[str], over: list[str]) -> None:
        if self.settings.team_email:
            await self.mailer.alarm([WORDS[one] for one in wrong], [WORDS[one] for one in over])

    async def close(self) -> None:
        if self.worker is not None:
            await self.worker.close()
        await self.sites.close()
        await self.pushes.close()
        await self.rooms.aclose()
        await self.engine.dispose()

    def _worker(self) -> Worker:
        settings = self.settings
        brands = load_brands(Path(settings.brands_file) if settings.brands_file else BRANDS_FILE)
        return Worker(
            self.sessions,
            self.queue,
            self.notes,
            self.releases,
            lambda one: Engine(one, brands, lambda link: self.sites.known(Question.about(link))),
            now=lambda: self.now(),
            hear=self.listeners.hear,
            sites=self.sites,
            tell=self._decided,
            changed=self._release_changed,
            with_rules=settings.environment == "dev",
        )

    def parts(self) -> dict[str, str]:
        """What is checked right now, and by what (rule R10). `basic` is a stand-in or a part of the checks."""
        works = self.worker is not None and self.worker.works
        slots = self.in_use.slots
        real = slots.text.kind == "real"
        chats = "off" if not works else "on" if real else "basic"
        links = "off" if not works else "on" if self.sites.has_list else "basic"
        # Words that a developer types come under another name.
        its_own = real and self.listeners.recogniser == slots.speech_notes.name
        hears = its_own and slots.speech_notes.kind == "real"
        notes = "off" if not works or not self.listeners.hears_notes else "on" if hears else "basic"
        live = its_own and slots.speech_calls.kind == "real"
        calls = "off" if not works or not self.listeners.hears_calls else "on" if live else "basic"
        return {"chats": chats, "links": links, "voice_notes": notes, "calls": calls}

    @property
    def in_use(self) -> InUse:
        return self.worker.in_use if self.worker is not None else self.releases.own

    def _release_changed(self) -> None:
        self.listeners.use(self.in_use.folder, self.in_use.speech)
        self.look_at_the_parts()

    def look_at_the_parts(self) -> None:
        """Something started or stopped. The connected phones hear of a change, the others ask when they come."""
        before, self._parts = self._parts, self.parts()
        if self._parts != before:
            self.live.send_to_all({"type": "parts", "parts": self._parts})

    def _decided(self, news: News) -> None:
        self.live.news_for(news.account_id)
        if news.loud:
            self.pushes.warning_for(news.account_id, news.conversation_id, news.event_id)

    def announce(self, sent: Accepted, conversation_id: uuid.UUID) -> None:
        """A message is stored. Whoever gets it hears of it, one way or the other, and the engine looks at it."""
        if self.worker is not None:
            self.worker.wake(conversation_id)
        if sent.to is not None:
            self.live.news_for(sent.to)
            self.pushes.message_for(sent.to, conversation_id, sent.event_id)


def _senders(settings: Settings) -> dict[str, Sender]:
    senders: dict[str, Sender] = {}
    if settings.firebase_file:
        senders["android"] = Firebase(settings.firebase_file)
    if settings.apns_key_file:
        senders["ios"] = Apple(settings)
    return senders


def _services(request: Request) -> Services:
    return request.app.state.services


Tools = Annotated[Services, Depends(_services)]


def sign_in_limit(request: Request, tools: Tools) -> None:
    wait = tools.sign_in_limit.wait_for(one_place(request.client.host if request.client else ""))
    if wait:
        raise ApiError(429, "slow_down", retry_after_s=wait)


async def _me(request: Request, tools: Tools) -> Who:
    kind, _, token = request.headers.get("authorization", "").partition(" ")
    return await tools.tokens.who(token if kind.lower() == "bearer" else "", tools.now())


# The person of the access token.
Me = Annotated[Who, Depends(_me)]


async def member(request: Request, tools: Tools) -> Who:
    me = await _me(request, tools)
    await tools.profiles.need_member(me.account_id)
    return me


# The same, after joining is finished. Everything that touches other people needs it.
Member = Annotated[Who, Depends(member)]


# Only plain letters: a look-alike letter in an address would be another person.
_EMAIL = re.compile(
    r"[a-z0-9.!#$%&'*+/=?^_`{|}~-]{1,64}@([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]"
)


def plain_email(typed: str) -> str:
    """One way to write an address. Raises [ValueError] when it is none."""
    email = typed.lower()
    if len(email) > 254 or not _EMAIL.fullmatch(email):
        raise ValueError
    return email


Email = Annotated[str, AfterValidator(plain_email)]
Name = Annotated[str, AfterValidator(plain_name)]
Code = Annotated[str, StringConstraints(pattern=r"^[0-9]{6}$")]
Token = Annotated[str, StringConstraints(min_length=1, max_length=4096)]
AppVersion = Annotated[str, StringConstraints(pattern=r"^[0-9A-Za-z.+-]{1,40}$")]


class DeviceIn(BaseModel):
    device_id: uuid.UUID
    platform: Literal["android", "ios"]
    app_version: AppVersion
