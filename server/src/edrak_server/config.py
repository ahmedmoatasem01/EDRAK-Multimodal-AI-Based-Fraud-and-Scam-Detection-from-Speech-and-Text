"""The settings, read once from the environment. Secrets live only in .env and in the settings of the server machine."""

import os
from collections.abc import Mapping
from dataclasses import dataclass, field, fields
from pathlib import Path
from typing import Literal, get_args
from urllib.parse import urlsplit

Environment = Literal["dev", "pilot"]
StandInText = Literal["refuse", "allow"]
OnOff = Literal["on", "off"]
MailSecurity = Literal["none", "starttls", "tls"]

# The shortest key that the pilot takes. `openssl rand -hex 32` makes one.
_KEY_LENGTH = 32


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
    note_timeout_s: int = 180

    # The simple limit for one address. A whole room of testers can share one, so it is only against floods; the limits
    # for sign-in and for the search by email are their own (tasks 4.3 and 4.7). Measured with tools/load_test.py:
    # opening the app takes 7 requests, and an iPhone that rings asks every 2 seconds. So 40 phones can do both.
    requests_per_minute: int = 1200
    requests_at_once: int = 400
    sign_ins_per_minute: int = 20
    sign_ins_at_once: int = 60
    # Searches for a person by email. More would let somebody go through a list of addresses.
    searches_per_hour: int = 30
    reports_per_hour: int = 20

    # For one account.
    calls_per_hour: int = 60
    calls_at_once: int = 10

    # The live connection. The phone says hello at once and sends a ping every 25 seconds. The number of messages is
    # high, because a phone that was offline sends everything it kept.
    hello_timeout_s: int = 5
    silence_timeout_s: int = 60
    live_messages_per_minute: int = 600
    live_messages_at_once: int = 200

    # A setting that holds a secret gets `repr=False`, so that no log and no error can show it.
    database_url: str = field(default="postgresql+asyncpg://edrak:edrak_dev@127.0.0.1:5433/edrak", repr=False)

    # For the keyed hashes of codes, invites, refresh tokens and deleted accounts. A new key signs everybody out.
    hash_key: str = field(default="only-for-a-laptop-hash-key-000000", repr=False)
    # Signs the access tokens.
    token_key: str = field(default="only-for-a-laptop-token-key-00000", repr=False)

    # The folder of the keys that encrypt what waits for a phone. The server makes them itself (services/keys.py). When
    # one is lost, what it closed is lost too. Git ignores this folder.
    queue_key_dir: str = "data/keys"
    # After this an item is given up.
    queue_days: int = 30
    # Where the sound of voice notes waits, encrypted with the same keys. Git ignores this folder.
    note_dir: str = "data/notes"
    # For one account. Five minutes are more than a megabyte, and a full disk would stop everybody.
    notes_per_hour: int = 120

    # Whether the server checks messages at all. Off is for tests of the rest: the phones then say so (rule R10).
    checking: OnOff = "on"
    # The folder with the releases of the AI team (docs/AI_PLUGIN_GUIDE.md). Empty: only the stand-ins of this program.
    # The listener has a setting with the same name.
    releases_dir: str = ""
    # "allow": a pilot server may check with the stand-in text model. It knows a few words only, and the phones show
    # "Basic checks only". Without this it does not start. On a laptop it always may.
    stand_in_text: StandInText = "refuse"
    # What the listener shows when it connects. It is another program, maybe on another machine.
    listener_key: str = field(default="only-for-a-laptop-listener-key-0", repr=False)
    # So long the server waits for the words of a voice note. After 30 seconds the phone shows "Not checked".
    note_wait_s: int = 25
    # Asks the registries of site names how old a site is. They get the name of the site and nothing else.
    site_age: OnOff = "on"
    # A file with the key of Google Safe Browsing. Without it that list is not asked. It is free only without a profit.
    safe_browsing_file: str = ""
    # The companies whose names scammers use. Empty: server/data/protected_brands.json of this repository.
    brands_file: str = ""

    # LiveKit, which carries the sound of calls. Where the phones find it; empty: on the machine of the server.
    livekit_url: str = ""
    # Where the server finds it.
    livekit_api_url: str = "http://127.0.0.1:7880"
    # The name of the key, and the key itself. LiveKit has the same ones.
    livekit_key_id: str = "devkey"
    livekit_key: str = field(default="edrak-development-only-not-a-secret", repr=False)

    # The id of the web client in the team's Google project. Without it nobody can sign in with Google.
    google_client_id: str = ""

    # Pushes. Each part is off without its key file. The files are secrets and never lie in the repository.
    # The service account of the team's Firebase project, for Android.
    firebase_file: str = ""
    # The push key of the team's Apple account, for the iPhone, with its id and the id of the team.
    apns_key_file: str = ""
    apns_key_id: str = ""
    apns_team_id: str = ""
    # An app that Xcode puts on a phone needs https://api.sandbox.push.apple.com
    apns_url: str = "https://api.push.apple.com"
    app_id: str = "com.edrakteam.edrak"
    # A connected phone gets this much time to say that it saved a message.
    push_after_s: int = 10

    # The emails with the sign-in code. On a laptop Mailpit catches them: http://localhost:8025
    mail_host: str = "127.0.0.1"
    mail_port: int = 1025
    mail_security: MailSecurity = "none"
    mail_user: str = ""
    mail_password: str = field(default="", repr=False)
    mail_from: str = "EDRAK <codes@edrak.example>"
    # A mailbox of the team. It hears that a report is waiting, once an hour at most, and not about whom. And it hears
    # when something of the server does not work. Empty: none.
    team_email: str = ""
    # The container of the backups touches this file after each backup. Empty: nobody looks whether there are backups.
    backup_mark: str = ""


def _stays_private(url: str) -> bool:
    """With TLS, or inside this computer."""
    parts = urlsplit(url)
    return parts.scheme == "https" or (parts.scheme == "http" and parts.hostname in ("127.0.0.1", "localhost", "::1"))


def needs_a_real_model(settings: Settings) -> bool:
    return settings.environment != "dev" and settings.stand_in_text == "refuse"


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
        elif get_args(one.type) and text not in get_args(one.type):
            raise SettingsError(f"{name} must be one of: {', '.join(get_args(one.type))}")
        else:
            values[one.name] = text
    settings = Settings(**values)
    for name in ("firebase_file", "apns_key_file", "brands_file", "safe_browsing_file"):
        if (path := getattr(settings, name)) and not Path(path).is_file():
            raise SettingsError(f"EDRAK_{name.upper()} names a file that is not there")
    if settings.releases_dir and not Path(settings.releases_dir).is_dir():
        raise SettingsError("EDRAK_RELEASES_DIR names a folder that is not there")
    if settings.apns_key_file and not (settings.apns_key_id and settings.apns_team_id):
        raise SettingsError("EDRAK_APNS_KEY_FILE needs EDRAK_APNS_KEY_ID and EDRAK_APNS_TEAM_ID")
    if settings.environment != "dev":
        missing = [f"EDRAK_{one.name.upper()}" for one in fields(Settings) if not one.repr and one.name not in values]
        if missing:
            raise SettingsError(f"Outside development these must be set: {', '.join(missing)}")
        for one in fields(Settings):
            if one.name.endswith("_key") and len(str(getattr(settings, one.name))) < _KEY_LENGTH:
                raise SettingsError(f"EDRAK_{one.name.upper()} must have {_KEY_LENGTH} characters or more")
        if not settings.livekit_url.startswith("wss://"):
            raise SettingsError("Outside development EDRAK_LIVEKIT_URL must be set and start with wss://")
        for name in ("livekit_api_url", "apns_url"):
            if not _stays_private(getattr(settings, name)):
                raise SettingsError(f"Outside development EDRAK_{name.upper()} must start with https://")
        if settings.mail_security == "none":
            raise SettingsError("Outside development EDRAK_MAIL_SECURITY must be starttls or tls")
    return settings
