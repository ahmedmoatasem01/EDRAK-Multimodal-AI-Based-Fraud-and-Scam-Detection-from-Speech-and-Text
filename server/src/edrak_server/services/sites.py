"""What others know about the site of a link: how old it is, and whether it is on Google's list of bad sites.

The link itself is never opened, and it never leaves the server (SEC-07). A registry of site names (RDAP) gets the name
of the site, such as "shop.example". Google gets the first 4 bytes of hashes and answers with every hash that begins
like this; the comparison is made here. Both come after the first decision, so nobody waits for them.
"""

import asyncio
import base64
import hashlib
import logging
import re
from collections.abc import Awaitable, Callable, Hashable, Sequence
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from typing import Any
from urllib.parse import quote, unquote

import httpx

from edrak_server.engine.links import Link, path_of
from edrak_server.logging import log

_REGISTRIES = "https://data.iana.org/rdap/dns.json"
_BAD_SITES = "https://safebrowsing.googleapis.com/v5/hashes:search"
_START = 4  # bytes of a hash, as Google asks for
_TIMEOUT_S = 5
_AT_ONCE = 8
_MOST_BYTES = 1_000_000
_MOST_KEPT = 10_000
_KEEP = timedelta(days=1)
# After a failure it asks again for the next message with this site, but not at once.
_KEEP_FAILED = timedelta(minutes=10)
# Google marks tests, and parts of a page that are only bad inside another page.
_NOT_MEANT = {"CANARY", "FRAME_ONLY"}
_BAD = {"MALWARE", "SOCIAL_ENGINEERING", "UNWANTED_SOFTWARE", "POTENTIALLY_HARMFUL_APPLICATION"}
_NAME = re.compile(r"(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]")

Facts = dict[str, Any]


@dataclass(frozen=True)
class Question:
    """What is asked about one link. The address itself is not in it."""

    site: str
    # Empty when the address is not known any more, after a restart.
    hashes: tuple[bytes, ...] = field(default=(), repr=False)

    @classmethod
    def about(cls, link: Link) -> "Question":
        return cls(link.site, hashes_of(link))


class _Failed(Exception):
    """No answer that can be used."""


class _Kept:
    """Answers of the last time, each until its end. The oldest one goes when there are too many."""

    def __init__(self) -> None:
        self._all: dict[Hashable, tuple[datetime, Any]] = {}

    def get(self, key: Hashable, now: datetime) -> tuple[Any] | None:
        found = self._all.get(key)
        return (found[1],) if found and found[0] > now else None

    def put(self, key: Hashable, value: Any, until: datetime) -> None:
        self._all.pop(key, None)
        self._all[key] = until, value
        if len(self._all) > _MOST_KEPT:
            del self._all[next(iter(self._all))]


class Sites:
    def __init__(
        self,
        *,
        now: Callable[[], datetime],
        ages: bool,
        key: str = "",
        transport: httpx.AsyncBaseTransport | None = None,
    ) -> None:
        """[ages]: ask the registries. [key] of Google; without it that list is not asked."""
        self._now, self._ages, self._key = now, ages, key
        # It follows nothing: another address could be anywhere.
        self._http = httpx.AsyncClient(timeout=_TIMEOUT_S, transport=transport, follow_redirects=False)
        self._few = asyncio.Semaphore(_AT_ONCE)
        self._registries: _Kept = _Kept()
        self._born: _Kept = _Kept()
        self._listed: _Kept = _Kept()
        self._running: dict[Hashable, asyncio.Task[None]] = {}

    @property
    def has_list(self) -> bool:
        """It knows a list of dangerous links."""
        return bool(self._key)

    @property
    def asks(self) -> bool:
        return self._ages or bool(self._key)

    async def close(self) -> None:
        for one in list(self._running.values()):
            one.cancel()
        await self._http.aclose()

    # --- What is known now. Nothing is asked here ---
    def known(self, question: Question) -> Facts:
        """The fields of a link that belong to it. "pending": nobody asked yet. "failed": asked, or switched off."""
        now = self._now()
        facts: Facts = {
            "age_days": None,
            "age_lookup": "failed",
            "reputation": "unknown",
            "reputation_lookup": "failed",
        }
        if self._ages and (found := self._born.get(question.site, now)) is None:
            facts["age_lookup"] = "pending"
        elif self._ages and not isinstance(found[0], _Failed):
            born = found[0]
            facts |= {"age_lookup": "done", "age_days": None if born is None else max((now - born).days, 0)}
        if self._key and question.hashes:
            starts = [self._listed.get(one, now) for one in _starts(question.hashes)]
            if any(one is None for one in starts):
                facts["reputation_lookup"] = "pending"
            elif not any(isinstance(one[0], _Failed) for one in starts):
                bad = {full for one in starts for full in one[0]}
                listed = not bad.isdisjoint(question.hashes)
                facts |= {"reputation_lookup": "done", "reputation": "listed" if listed else "not_listed"}
        return facts

    def open(self, question: Question) -> bool:
        """Whether asking would tell something new."""
        facts = self.known(question)
        return "pending" in (facts["age_lookup"], facts["reputation_lookup"])

    # --- Asking ---
    async def ask(self, questions: Sequence[Question]) -> None:
        """Never raises. What did not work is known as "failed" afterwards."""
        work: dict[Hashable, Callable[[], Awaitable[None]]] = {}
        for one in questions:
            facts = self.known(one)
            if facts["age_lookup"] == "pending":
                work[one.site] = lambda site=one.site: self._ask_age(site)
            if facts["reputation_lookup"] == "pending":
                starts = tuple(_starts(one.hashes))
                work[starts] = lambda starts=starts: self._ask_list(starts)
        await asyncio.gather(*(asyncio.shield(self._once(key, one)) for key, one in work.items()))

    def _once(self, key: Hashable, work: Callable[[], Awaitable[None]]) -> asyncio.Task[None]:
        """Two messages with the same link at the same time ask once."""
        if key not in self._running:
            task = self._running[key] = asyncio.create_task(work())
            task.add_done_callback(lambda _: self._running.pop(key, None))
        return self._running[key]

    async def _ask_age(self, site: str) -> None:
        now = self._now()
        try:
            born = await self._first_day(site)
        except _Failed as error:
            log("site_age_failed", level=logging.WARNING)
            self._born.put(site, error, now + _KEEP_FAILED)
        else:
            self._born.put(site, born, now + _KEEP)

    async def _first_day(self, site: str) -> datetime | None:
        """None: nobody publishes it."""
        if not _NAME.fullmatch(site):
            # An address in numbers, for example.
            return None
        registry = await self._registry(site)
        if registry is None:
            return None
        answer = await self._get(f"{registry.rstrip('/')}/domain/{site}", accept="application/rdap+json")
        if answer is None:
            return None
        try:
            days = [_time(e["eventDate"]) for e in answer.get("events", ()) if e["eventAction"] == "registration"]
        except (AttributeError, KeyError, TypeError, ValueError):
            raise _Failed from None
        return min(days, default=None)

    async def _registry(self, site: str) -> str | None:
        """The address of the registry that keeps this ending."""
        now = self._now()
        kept = self._registries.get("all", now)
        if kept is None:
            answer = await self._get(_REGISTRIES)
            try:
                every = {
                    ending.lower(): next(u for u in urls if u.startswith("https://"))
                    for endings, urls in answer["services"]
                    if any(u.startswith("https://") for u in urls)
                    for ending in endings
                }
            except (AttributeError, TypeError, ValueError, KeyError):
                raise _Failed from None
            self._registries.put("all", every, now + _KEEP)
            kept = (every,)
        parts = site.split(".")
        endings = (".".join(parts[n:]) for n in range(1, len(parts)))
        return next((kept[0][one] for one in endings if one in kept[0]), None)

    async def _ask_list(self, starts: tuple[bytes, ...]) -> None:
        now = self._now()
        until = now + _KEEP_FAILED
        found: dict[bytes, Any]
        try:
            params = [("hashPrefixes", base64.b64encode(one).decode()) for one in starts] + [("alt", "json")]
            answer = await self._get(_BAD_SITES, params=params, headers={"X-Goog-Api-Key": self._key})
            if not isinstance(answer, dict):
                raise _Failed
            found = {one: set() for one in starts}
            for one in answer.get("fullHashes", ()):
                full = base64.b64decode(one["fullHash"])
                if full[:_START] in found and any(_is_bad(detail) for detail in one.get("fullHashDetails", ())):
                    found[full[:_START]].add(full)
            seconds = float(str(answer.get("cacheDuration", "300s")).removesuffix("s"))
            until = now + min(max(timedelta(seconds=seconds), timedelta(seconds=30)), _KEEP)
        except (_Failed, AttributeError, KeyError, TypeError, ValueError, OverflowError):
            log("site_list_failed", level=logging.WARNING)
            found = {one: _Failed() for one in starts}
        for one, full_hashes in found.items():
            self._listed.put(one, full_hashes, until)

    async def _get(self, url: str, *, accept: str = "application/json", **more: Any) -> Any:
        """The JSON behind it. None: it does not exist there."""
        headers = {"Accept": accept} | more.pop("headers", {})
        try:
            async with self._few, asyncio.timeout(_TIMEOUT_S * 2):
                async with self._http.stream("GET", url, headers=headers, **more) as answer:
                    if answer.status_code == 404:
                        return None
                    if answer.status_code != 200:
                        raise _Failed
                    body = bytearray()
                    async for piece in answer.aiter_bytes():
                        body += piece
                        if len(body) > _MOST_BYTES:
                            raise _Failed
            return httpx.Response(200, content=bytes(body)).json()
        except (httpx.HTTPError, httpx.InvalidURL, TimeoutError, ValueError):
            # Without the text of the error: the address with the name of the site is in it.
            raise _Failed from None


def _is_bad(detail: dict) -> bool:
    return detail.get("threatType") in _BAD and _NOT_MEANT.isdisjoint(detail.get("attributes", ()))


def _starts(hashes: Sequence[bytes]) -> list[bytes]:
    return list(dict.fromkeys(one[:_START] for one in hashes))


def _time(text: str) -> datetime:
    found = datetime.fromisoformat(text)
    return found.replace(tzinfo=UTC) if found.tzinfo is None else found.astimezone(UTC)


def hashes_of(link: Link) -> tuple[bytes, ...]:
    """Of the site with and without its first names, each with the beginnings of the path. The part behind "?" is
    never used, not even as a hash: private values stand there."""
    names = [link.host]
    if link.host != link.site and link.host.endswith(f".{link.site}"):
        before = link.host.removesuffix(f".{link.site}").split(".")
        names += [".".join([*before[n:], link.site]) for n in range(max(len(before) - 3, 1), len(before))]
        names.append(link.site)
    path = _plain_path(path_of(link.address))
    folders = path.split("/")[1:-1]
    paths = [path, "/", *(f"/{'/'.join(folders[:n])}/" for n in range(1, min(len(folders), 3) + 1))]
    every = dict.fromkeys(name + one for name in names for one in paths)
    return tuple(hashlib.sha256(one.encode()).digest() for one in every)


def _plain_path(path: str) -> str:
    """One way to write a path, as Google's description has it."""
    for _ in range(5):
        if (plain := unquote(path)) == path:
            break
        path = plain
    out: list[str] = []
    parts = re.sub(r"[\t\r\n]", "", path).split("/")
    for part in parts:
        if part == "..":
            out = out[:-1]
        elif part not in ("", "."):
            out.append(part)
    end = "/" if out and parts[-1] in ("", ".", "..") else ""
    return quote("/" + "/".join(out) + end, safe="/!\"$&'()*+,-.:;<=>?@[\\]^_`{|}~")
