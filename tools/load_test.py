"""How much a room full of phones asks of the server, all behind one address (task 8.4). From the main folder:
  uv run --no-sync python tools/load_test.py [PHONES] [SECONDS BETWEEN TWO MESSAGES]

It makes a database of its own, starts a server with it, and takes both away again. The phones do what the app does:
they all open it at the same moment, write to each other, and call each other. It fails when a phone was refused.
Needs the services of docker-compose.dev.yml and a free port 8001.
"""

import asyncio
import json
import os
import random
import subprocess
import sys
import tempfile
import time
import uuid
from collections import Counter
from datetime import UTC, datetime
from pathlib import Path

import httpx
from alembic import command
from alembic.config import Config
from edrak_server.api.parts import Services
from edrak_server.config import Settings
from edrak_server.services.accounts import Phone
from edrak_server.services.crypto import invite_hash, new_invite
from sqlalchemy import make_url, text
from sqlalchemy.ext.asyncio import create_async_engine
from websockets.asyncio.client import connect
from websockets.exceptions import InvalidStatus

ROOT = Path(__file__).resolve().parent.parent
PORT = 8001
WRITES_S = 20
RINGS_S = 12
SCAM = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"


async def admin(url: str, statement: str) -> None:
    engine = create_async_engine(url, isolation_level="AUTOCOMMIT")
    async with engine.connect() as db:
        await db.execute(text(statement))
    await engine.dispose()


def migrate(url: str) -> None:
    config = Config(toml_file=ROOT / "server/pyproject.toml")

    async def run() -> None:
        engine = create_async_engine(url)
        async with engine.begin() as db:

            def go(plain) -> None:
                config.attributes["connection"] = plain
                command.upgrade(config, "head")

            await db.run_sync(go)
        await engine.dispose()

    asyncio.run(run())


class One:
    """One phone."""

    def __init__(self, http: httpx.AsyncClient, seen: Counter, pause_s: float) -> None:
        self.http, self.seen, self.pause_s = http, seen, pause_s
        self.device = uuid.uuid4()
        self.took: list[float] = []
        self.refused = 0

    async def sign_up(self, services: Services, number: int) -> None:
        from edrak_server.db import models as m

        now, email, invite = datetime.now(UTC), f"phone{number}@mail.example", new_invite()
        async with services.sessions.begin() as db:
            hashed = invite_hash(services.settings.hash_key, invite)
            db.add(m.Invite(code_hash=hashed, expires_at=datetime(2100, 1, 1, tzinfo=UTC)))
        code = await services.accounts.new_code(email, now)
        phone = Phone(self.device, "android", "0.1.0")
        here = await services.accounts.verify(email, code, invite, phone, now)
        self.access, self.refresh, self.account_id = here.access, here.refresh, str(here.account_id)
        async with services.sessions.begin() as db:
            row = await db.get_one(m.AccountRow, here.account_id)
            row.display_name, row.consent_at, row.age_confirmed_at = f"Phone {number}", now, now

    async def ask(self, method: str, path: str, body: dict | None = None) -> dict:
        began = time.monotonic()
        answer = await self.http.request(method, path, json=body, headers={"Authorization": f"Bearer {self.access}"})
        self.took.append(time.monotonic() - began)
        self.seen[answer.status_code] += 1
        return answer.json() if answer.content and answer.is_success else {}

    async def opens_the_app(self) -> None:
        """What `Store._load` and the push address ask for, after a new access token."""
        got = await self.ask("POST", "/v1/auth/refresh", {"refresh": self.refresh})
        self.access, self.refresh = got.get("access", self.access), got.get("refresh", self.refresh)
        address = {"push_token": f"push-{self.device}", "voip_token": None, "full_screen_ok": True}
        await asyncio.gather(
            *(self.ask("GET", f"/v1/{path}") for path in ("me", "config", "contacts", "conversations")),
            self.ask("PUT", "/v1/me/device", address),
        )

    async def talks(self, chat: str, waits: list[float]) -> None:
        """Writes now and then and says that it saved what comes. Measures from its message to its decision."""
        try:
            await self._talks(chat, waits)
        except InvalidStatus:
            self.refused += 1

    async def _talks(self, chat: str, waits: list[float]) -> None:
        async with connect(f"ws://127.0.0.1:{PORT}/v1/ws") as line:
            hello = {"type": "hello", "token": self.access, "device_id": str(self.device), "app_version": "0.1.0"}
            await line.send(json.dumps(hello | {"protocol": 1}))
            if json.loads(await line.recv())["type"] != "ready":
                raise RuntimeError("the live connection was refused")
            sent: dict[str, float] = {}
            events: dict[str, float] = {}

            async def reads() -> None:
                async for raw in line:
                    message = json.loads(raw)
                    if message["type"] == "accepted":
                        events[message["event_id"]] = sent[message["client_id"]]
                    elif message["type"] == "item":
                        await line.send(json.dumps({"type": "ack", "item_ids": [message["item_id"]]}))
                        if message["kind"] == "decision" and message["event_id"] in events:
                            waits.append(time.monotonic() - events.pop(message["event_id"]))

            reading = asyncio.create_task(reads())
            # People do not all write in the same moment.
            await asyncio.sleep(random.uniform(0, self.pause_s))  # noqa: S311
            for _ in range(round(WRITES_S / self.pause_s)):
                client_id = str(uuid.uuid4())
                sent[client_id] = time.monotonic()
                message = {"type": "message.send", "client_id": client_id, "conversation_id": chat, "text": SCAM}
                await line.send(json.dumps(message))
                await asyncio.sleep(self.pause_s)
            await asyncio.sleep(3)
            reading.cancel()

    async def calls(self, chat: str, other: "One") -> None:
        """An iPhone that rings asks every two seconds whether it still rings."""
        body = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "notice_ok": True}
        call = await self.ask("POST", "/v1/calls", body)
        for _ in range(RINGS_S // 2):
            await asyncio.sleep(2)
            await other.ask("GET", f"/v1/calls/{call.get('call_id', uuid.uuid4())}")
        if "call_id" in call:
            await other.ask("POST", f"/v1/calls/{call['call_id']}/decline")


def middle(times: list[float]) -> str:
    if not times:
        return "nothing measured"
    ordered = sorted(times)
    half, most = (ordered[len(ordered) * part // 100] * 1000 for part in (50, 95))
    return f"middle {half:.0f} ms, 95 of 100 within {most:.0f} ms"


async def run(settings: Settings, count: int, pause_s: float) -> bool:
    services = Services(settings)
    good = True
    async with httpx.AsyncClient(base_url=f"http://127.0.0.1:{PORT}", timeout=30) as http:
        for _ in range(150):
            try:
                await http.get("/v1/health")
                break
            except httpx.TransportError:
                await asyncio.sleep(0.2)
        seen: Counter = Counter()
        phones = [One(http, seen, pause_s) for _ in range(count)]
        for number, one in enumerate(phones):
            await one.sign_up(services, number)
        pairs = list(zip(phones[::2], phones[1::2], strict=True))

        def told(what: str, began: float, times: list[float]) -> None:
            nonlocal good
            refused = {code: n for code, n in seen.items() if code >= 300}
            good = good and not refused
            took = time.monotonic() - began
            print(f"{what}: {sum(seen.values())} requests in {took:.1f} s, refused {refused or 0}; {middle(times)}")
            seen.clear()

        began = time.monotonic()
        await asyncio.gather(*(one.opens_the_app() for one in phones))
        told(f"{count} phones open the app together", began, [t for one in phones for t in one.took])
        chats = [
            (await one.ask("POST", "/v1/conversations", {"account_id": other.account_id})).get("conversation_id", "")
            for one, other in pairs
        ]
        good = good and all(chats)
        seen.clear()

        waits: list[float] = []
        began = time.monotonic()
        people = [(one, chat) for pair, chat in zip(pairs, chats, strict=True) for one in pair]
        await asyncio.gather(*(one.talks(chat, waits) for one, chat in people))
        refused, wanted = sum(one.refused for one in phones), len(people) * round(WRITES_S / pause_s)
        print(
            f"{len(people)} phones write every {pause_s:g} s: {len(waits)} of {wanted} messages checked,"
            f" {refused} phones refused; {middle(waits)}"
        )
        good = good and not refused and len(waits) == wanted

        for one in phones:
            one.took.clear()
        began = time.monotonic()
        await asyncio.gather(*(one.calls(chat, other) for (one, other), chat in zip(pairs, chats, strict=True)))
        told(f"{len(pairs)} calls ring together", began, [t for one in phones for t in one.took])
    await services.close()
    return good


def main() -> int:
    count = int(sys.argv[1]) if len(sys.argv) > 1 else 40
    pause_s = float(sys.argv[2]) if len(sys.argv) > 2 else 10
    server_url = Settings().database_url
    name = f"edrak_load_{uuid.uuid4().hex}"
    url = make_url(server_url).set(database=name).render_as_string(hide_password=False)
    asyncio.run(admin(server_url, f"CREATE DATABASE {name}"))
    try:
        migrate(url)
        with tempfile.TemporaryDirectory() as folder, open(ROOT / "app/build/load_server.txt", "wb") as out:
            given = {"EDRAK_DATABASE_URL": url, "EDRAK_NOTE_DIR": str(Path(folder) / "notes"), "EDRAK_SITE_AGE": "off"}
            given["EDRAK_QUEUE_KEY_DIR"] = str(Path(folder) / "keys")
            line = [sys.executable, "-m", "uvicorn", "edrak_server.main:app", "--port", str(PORT)]
            server = subprocess.Popen(line, stdout=out, stderr=out, env=os.environ | given)
            try:
                good = asyncio.run(
                    run(
                        Settings(database_url=url, checking="off", queue_key_dir=str(Path(folder) / "keys")),
                        count,
                        pause_s,
                    )
                )
            finally:
                server.terminate()
                server.wait()
    finally:
        asyncio.run(admin(server_url, f"DROP DATABASE {name} WITH (FORCE)"))
    print("OK" if good else "FAILED")
    return 0 if good else 1


if __name__ == "__main__":
    raise SystemExit(main())
