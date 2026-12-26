"""The keys that close what waits for a phone (task 8.7).

They lie in a folder of their own that only the server's own user can read: not in the database, not in a backup, not in
the settings. After 30 days there is a new one. After 60 days a key is destroyed. Nothing waits longer than 30 days, so
no phone misses it, and an old copy of the database can then be opened by nobody.
"""

import logging
import os
import re
import secrets
from contextlib import suppress
from datetime import UTC, datetime, timedelta
from pathlib import Path

from cryptography.exceptions import InvalidTag

from edrak_server.config import SettingsError
from edrak_server.logging import log
from edrak_server.services.crypto import Box

NEW_AFTER = timedelta(days=30)
GONE_AFTER = timedelta(days=60)
_NAME = "%Y%m%dT%H%M%SZ"
_KEY = re.compile(r"[0-9a-f]{64}")


class KeysError(SettingsError):
    """The server must not start like this. The text is for the team."""


class QueueKeys:
    def __init__(self, folder: Path, now: datetime) -> None:
        self._folder = folder
        self._boxes: dict[str, Box] = {}
        self._newest = ""
        folder.mkdir(mode=0o700, parents=True, exist_ok=True)
        self.turn(now)

    @property
    def known(self) -> list[str]:
        """The ids of the keys that are still there."""
        return list(self._boxes)

    def close(self, content: bytes, bound: bytes) -> tuple[str, bytes]:
        """With the newest key. Gives back its id too."""
        return self._newest, self._boxes[self._newest].close(content, bound)

    def open(self, key_id: str, closed: bytes, bound: bytes) -> bytes:
        """Raises [InvalidTag] also when that key is gone."""
        box = self._boxes.get(key_id)
        if box is None:
            raise InvalidTag
        return box.open(closed, bound)

    def turn(self, now: datetime) -> None:
        """Every hour. It reads the folder again, because a command of the team can have made a key too."""
        keys = self._read()
        if not keys or now - max(keys) >= NEW_AFTER:
            made = self._make(now)
            keys = self._read()
            if made:
                log("queue_key_made")
        newest = max(keys)
        for made_at, path in list(keys.items()):
            if made_at != newest and now - made_at >= GONE_AFTER:
                # Another program can be faster.
                with suppress(FileNotFoundError):
                    _destroy(path)
                del keys[made_at]
                log("queue_key_destroyed")
        boxes = {made_at: Box(_key_in(path)) for made_at, path in sorted(keys.items())}
        self._boxes = {box.key_id: box for box in boxes.values()}
        self._newest = boxes[newest].key_id

    def _read(self) -> dict[datetime, Path]:
        found = {}
        for path in self._folder.iterdir():
            try:
                rights = self._folder.stat().st_mode | path.stat().st_mode
            except FileNotFoundError:
                # Another program just finished making it, or destroyed it.
                continue
            # Windows has other rights. There it is only the laptop of a developer.
            if os.name == "posix" and rights & 0o077:
                raise KeysError(
                    "Others can read the keys of the queue. Only the user of the server may: chmod 700, 400."
                )
            try:
                found[datetime.strptime(path.name, _NAME).replace(tzinfo=UTC)] = path
            except ValueError:
                if path.suffix != ".new":
                    log("queue_key_unknown", level=logging.WARNING)
        return found

    def _make(self, now: datetime) -> bool:
        """Under another name first: nobody ever reads half a key, and of two programs at once only one makes it."""
        new = self._folder / f"{secrets.token_hex(8)}.new"
        with os.fdopen(os.open(new, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o400), "w") as file:
            file.write(secrets.token_hex(32))
            file.flush()
            os.fsync(file.fileno())
        try:
            os.link(new, self._folder / now.astimezone(UTC).strftime(_NAME))
        except FileExistsError:
            return False
        finally:
            _remove(new)
        return True


def _key_in(path: Path) -> str:
    key = path.read_text("ascii").strip()
    if not _KEY.fullmatch(key):
        raise KeysError(f"The key of the queue {path.name} is damaged. docs/RUNBOOK.md, Keys.")
    return key


def _destroy(path: Path) -> None:
    """Written over first. A modern disk may still keep the old place for a while, and nobody can change that."""
    path.chmod(0o600)
    with path.open("r+b") as file:
        file.write(b"0" * 64)
        file.flush()
        os.fsync(file.fileno())
    path.unlink()


def _remove(path: Path) -> None:
    # Windows does not delete what may only be read.
    if os.name == "nt":
        path.chmod(0o600)
    path.unlink()
