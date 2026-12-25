"""What the requests share: the services, and the shapes of Appendix C."""

import re
import uuid
from collections.abc import Callable
from datetime import UTC, datetime
from typing import Annotated, Literal

from fastapi import Depends, Request
from pydantic import AfterValidator, BaseModel, StringConstraints
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession, async_sessionmaker

from edrak_server.config import Settings
from edrak_server.db.session import make_engine, make_sessions
from edrak_server.errors import ApiError
from edrak_server.guard import RateLimit
from edrak_server.services.accounts import Accounts
from edrak_server.services.email import Mailer
from edrak_server.services.google import Google
from edrak_server.services.tokens import Tokens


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
        # A whole room can join at once behind one address, and then slowly.
        self.sign_in_limit = RateLimit(settings.sign_ins_per_minute, settings.sign_ins_at_once)


def _services(request: Request) -> Services:
    return request.app.state.services


Tools = Annotated[Services, Depends(_services)]


def sign_in_limit(request: Request, tools: Tools) -> None:
    wait = tools.sign_in_limit.wait_for(request.client.host if request.client else "")
    if wait:
        raise ApiError(429, "slow_down", retry_after_s=wait)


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
Code = Annotated[str, StringConstraints(pattern=r"^[0-9]{6}$")]
Token = Annotated[str, StringConstraints(min_length=1, max_length=4096)]


class DeviceIn(BaseModel):
    device_id: uuid.UUID
    platform: Literal["android", "ios"]
    app_version: Annotated[str, StringConstraints(pattern=r"^[0-9A-Za-z.+-]{1,40}$")]
