"""The settings, read once from the environment. Secrets live only in .env and in the settings of the server machine."""

import os
from collections.abc import Mapping
from dataclasses import dataclass, field, fields
from typing import Literal, get_args

Environment = Literal["dev", "pilot"]


class SettingsError(Exception):
    """Names the setting that is wrong, never its value."""


@dataclass(frozen=True)
class Settings:
    """Every setting `name` is read from the variable `EDRAK_NAME`."""

    environment: Environment = "dev"

    # The largest request. A message has 4,000 characters at most, a voice note 5 minutes.
    max_body_bytes: int = 64 * 1024
    max_note_bytes: int = 6 * 1024 * 1024
    body_timeout_s: int = 60

    # The simple limit for one address. A whole room of testers can share one, so it is only against floods; the limits
    # for sign-in and for the search by email are their own (tasks 4.3 and 4.7).
    requests_per_minute: int = 600
    requests_at_once: int = 100

    # A setting that holds a secret gets `repr=False`, so that no log and no error can show it.
    database_url: str = field(default="postgresql+asyncpg://edrak:edrak_dev@127.0.0.1:5433/edrak", repr=False)


def load_settings(environ: Mapping[str, str] | None = None) -> Settings:
    environ = os.environ if environ is None else environ
    values: dict[str, object] = {}
    for one in fields(Settings):
        name = f"EDRAK_{one.name.upper()}"
        text = environ.get(name, "").strip()
        if not text:
            continue
        if one.type is int:
            if not text.isascii() or not text.isdigit() or int(text) < 1:
                raise SettingsError(f"{name} must be a whole number above 0")
            values[one.name] = int(text)
        elif one.type is Environment and text not in get_args(Environment):
            raise SettingsError(f"{name} must be one of: {', '.join(get_args(Environment))}")
        else:
            values[one.name] = text
    settings = Settings(**values)
    if settings.environment != "dev":
        missing = [f"EDRAK_{one.name.upper()}" for one in fields(Settings) if not one.repr and one.name not in values]
        if missing:
            raise SettingsError(f"Outside development these must be set: {', '.join(missing)}")
    return settings
