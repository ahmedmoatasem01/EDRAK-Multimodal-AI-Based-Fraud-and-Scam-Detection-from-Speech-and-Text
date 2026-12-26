"""Looks for private values where none may stand (SEC-01, task 8.6). docs/RUNBOOK.md says when.

    python -m edrak_server.scan database           every text of every table
    python -m edrak_server.scan text < FILE        a log, or a backup that was opened
    python -m edrak_server.scan files FOLDER ...   every file below it

It says what kind of value stands where, never the value. It ends with 1 when it found something. It does not use the
rules of the masking: a mistake there must not hide itself here.

`--known FILE` looks for the values in that file instead, one a line, in every shape that they could have. That is for
tests, which know what they sent.
"""

import argparse
import asyncio
import base64
import json
import re
import sys
from collections import Counter
from collections.abc import AsyncIterator, Callable, Iterator
from pathlib import Path
from urllib.parse import quote

from sqlalchemy import text as sql
from sqlalchemy.ext.asyncio import AsyncConnection

from edrak_server.config import load_settings
from edrak_server.db.session import make_engine

# The only places where a person's own data stands on purpose (plan, section 7). A new column is looked at by itself.
OWN_PLACES = {
    ("accounts", "email"),
    ("accounts", "display_name"),
    ("accounts", "google_sub"),
    ("contacts", "saved_name"),
    ("devices", "push_token"),
    ("devices", "voip_token"),
    ("email_codes", "email"),
}

# What looks like a number and is none: ids, hashes, releases.
_IDS = re.compile(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}|\br-[0-9a-f]{10}\b|(?:\\x)?\b[0-9a-f]{24,}\b", re.I)
_LONG_NUMBER = re.compile(r"(?<![\d.])\d(?:[ -]?\d){12,18}(?!\d)")
_IBAN = re.compile(r"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]){11,30}\b")
_PHONE = re.compile(r"(?<![\d.])(?:(?:\+|00)20[ -]?1|01)[0125](?:[ -]?\d){8}(?!\d)")
# In something encrypted, chance alone makes an email address every 12 MB, but hardly ever among so many readable signs.
# What was never encrypted is longer: a whole message in JSON.
_READABLE = re.compile(r"[^\x00-\x08\x0e-\x1f\x7f-\x9f\ufffd]{16,}")
_EMAIL = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)*\.[a-z]{2,}", re.I)
_SECRET = re.compile(
    r"\b(?:code|otp|pin|passcode|password|cvv|كود|الكود|رمز|الرمز)[\s:=]{1,3}(?:(?:is|هو)[\s:=]{1,3})?\d{3,8}\b", re.I
)


def _luhn(digits: str) -> bool:
    doubled = (int(one) * (1 + place % 2) for place, one in enumerate(reversed(digits)))
    return sum(one // 10 + one % 10 for one in doubled) % 10 == 0


def _is_iban(value: str) -> bool:
    value = value.replace(" ", "")
    return int("".join(str(int(one, 36)) for one in value[4:] + value[:4])) % 97 == 1


def by_shape(text: str) -> Counter[str]:
    """How many of each kind stand in it."""
    text = _IDS.sub(" ", text)
    found: Counter[str] = Counter()
    for one in [one for one in _IBAN.finditer(text) if _is_iban(one[0])]:
        found["iban"] += 1
        text = text.replace(one[0], " ")
    for one in _LONG_NUMBER.finditer(text):
        digits = re.sub(r"\D", "", one[0])
        if len(digits) == 14 and digits[0] in "23" and "01" <= digits[3:5] <= "12" and "01" <= digits[5:7] <= "31":
            found["national id"] += 1
        elif digits[0] in "23456" and len(digits) != 14 and _luhn(digits):
            found["card"] += 1
    found["phone number"] = len(_PHONE.findall(text))
    found["email"] = len(_EMAIL.findall(text))
    found["code or password"] = len(_SECRET.findall(text))
    return +found


def by_value(values: list[str]) -> Callable[[str], Counter[str]]:
    """Looks for these values: as they are, with other gaps, as hex, in Base64, and as they stand in an address."""
    plain, closed, coded = [], [], []
    for number, value in enumerate(values, 1):
        raw = value.encode()
        name = f"value {number}"
        plain += [(name, value.casefold()), (name, json.dumps(value)[1:-1].casefold())]
        if digits := re.sub(r"[\s-]", "", value):
            closed.append((name, digits.casefold()))
        # In Base64 the same letters look different at each of the three places where they can begin.
        cut = [base64.b64encode(b"\0" * n + raw).decode()[-(-n * 8 // 6) :].rstrip("=")[:-1] for n in range(3)]
        coded.append((name, raw.hex()))
        if (written := quote(value, safe="")) != value:
            coded.append((name, written.casefold()))
        coded += [(name, one) for one in cut] + [(name, one.replace("+", "-").replace("/", "_")) for one in cut]

    def look(text: str) -> Counter[str]:
        readable = _IDS.sub(" ", text).casefold()
        without_gaps = re.sub(r"[\s-]", "", readable)
        small = text.casefold()
        found = {name for name, one in plain if one in readable}
        found |= {name for name, one in closed if one in without_gaps}
        found |= {name for name, one in coded if one in text or one in small}
        return Counter(found)

    return look


def in_bytes(raw: bytes, look: Callable[[str], Counter[str]]) -> Counter[str]:
    text = raw.decode("utf-8", "replace")
    return look("\n".join(_READABLE.findall(text)) if look is by_shape else text)


def words_of(value: object) -> str:
    """The texts of a JSON value. A number with a point is a probability or a time."""
    if isinstance(value, dict):
        return "\n".join(f"{name}\n{words_of(one)}" for name, one in value.items())
    if isinstance(value, list):
        return "\n".join(words_of(one) for one in value)
    return "" if value is None or isinstance(value, bool | float) else str(value)


async def database(db: AsyncConnection, look: Callable[[str], Counter[str]]) -> AsyncIterator[tuple[str, Counter[str]]]:
    columns = await db.execute(
        sql(
            "SELECT c.table_name, c.column_name, c.data_type FROM information_schema.columns c"
            " JOIN information_schema.tables t USING (table_schema, table_name)"
            " WHERE table_schema = 'public' AND t.table_type = 'BASE TABLE'"
            " AND c.data_type IN ('text', 'character varying', 'json', 'jsonb', 'ARRAY', 'bytea') ORDER BY 1, 2"
        )
    )
    for table, column, kind in columns.all():
        if (table, column) in OWN_PLACES:
            continue
        found: Counter[str] = Counter()
        rows = await db.stream(sql(f'SELECT "{column}" FROM "{table}" WHERE "{column}" IS NOT NULL'))  # noqa: S608
        async for (value,) in rows:
            if kind == "bytea":
                # What is encrypted looks like nothing. As hex too, for what stands there in the open.
                found += in_bytes(bytes(value), look)
            else:
                found += look(words_of(value))
        yield f"{table}.{column}", found


def files(folders: list[Path], look: Callable[[str], Counter[str]]) -> Iterator[tuple[str, Counter[str]]]:
    for folder in folders:
        if not folder.exists():
            raise SystemExit(f"{folder} is not there")
        for one in [folder] if folder.is_file() else sorted(folder.rglob("*")):
            if one.is_file():
                yield str(one), in_bytes(one.read_bytes(), look)


async def _database(look: Callable[[str], Counter[str]]) -> list[tuple[str, Counter[str]]]:
    engine = make_engine(load_settings())
    try:
        async with engine.connect() as db:
            return [one async for one in database(db, look)]
    finally:
        await engine.dispose()


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="edrak_server.scan", description="Looks for private values.")
    parser.add_argument("--known", type=Path, help="only these values, one a line")
    what = parser.add_subparsers(dest="what", required=True)
    what.add_parser("database")
    what.add_parser("text")
    what.add_parser("files").add_argument("folders", type=Path, nargs="+")
    given = parser.parse_args(arguments)
    look = by_shape
    if given.known:
        look = by_value([one for one in given.known.read_text("utf-8").splitlines() if one])
    if given.what == "database":
        places = asyncio.run(_database(look))
    elif given.what == "files":
        places = list(files(given.folders, look))
    else:
        whole = sys.stdin.buffer.read().decode("utf-8", "replace")
        places = [(f"line {n}", look(line)) for n, line in enumerate(whole.splitlines(), 1)]
        if not any(found for _, found in places):
            # A value can be cut in two by the end of a line.
            places.append(("the whole text", look(whole) if given.known else Counter()))
    count = 0
    for place, found in places:
        for kind, number in found.items():
            print(f"FOUND  {place}: {kind}, {number} times")
            count += number
    print(f"private values: {count} found, {len(places)} places looked at")
    return 1 if count else 0


if __name__ == "__main__":
    sys.exit(main())
