"""How much a room full of phones asks of the server, all behind one address (tasks 8.4 and 10.5). From the main folder:
  uv run --no-sync python tools/load_test.py [PHONES] [SECONDS BETWEEN TWO MESSAGES] [CALLS]

It makes a database of its own, starts a server and a listener with it, and takes all of it away again. The phones do
what the app does: they all open it at the same moment, write to each other, and call each other. Some of them talk in
real calls through LiveKit while everybody writes. It fails when a phone was refused, when something was not checked,
or when a warning came later than the plan allows.

The words come from a stand-in that needs no time. So the times are those of the way, and what is left up to the limit
is what a real speech model and a real text model may take.
Needs the services of docker-compose.dev.yml and a free port 8000, to which LiveKit tells who came and who left.
"""

import asyncio
import itertools
import json
import logging
import math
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
from edrak_ai.models.speech import LoudVoices, Recogniser
from edrak_ai.standins.speech import FixedWords
from edrak_listener.main import Ears, listen
from edrak_server.api.parts import Services
from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.services.accounts import Phone
from edrak_server.services.crypto import invite_hash, new_invite
from livekit import rtc
from sqlalchemy import make_url, select, text
from sqlalchemy.ext.asyncio import create_async_engine
from websockets.asyncio.client import connect
from websockets.exceptions import ConnectionClosed, InvalidStatus

ROOT = Path(__file__).resolve().parent.parent
PORT = 8000
WRITES_S = 40
TALKS_S = 30
RINGS_S = 12
# How late a warning may be, in a chat and in a call (sections 9.6 and 10.5 of the plan).
CHAT_S, CALL_S = 1.5, 3.0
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
        # When each decision was here, by the clock of this computer.
        self.got: dict[tuple[str, int], float] = {}
        # What the server said last about its call.
        self.call: dict = {}

    async def sign_up(self, services: Services, number: int) -> None:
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
        except (InvalidStatus, ConnectionClosed):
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
                    elif message["type"] == "call":
                        self.call = message
                    elif message["type"] == "item":
                        await line.send(json.dumps({"type": "ack", "item_ids": [message["item_id"]]}))
                        if message["kind"] == "decision":
                            self.got.setdefault((message["card_id"], message["revision"]), time.time())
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


class Voice:
    """Somebody who talks in a call: 5 seconds of a tone, 3 seconds of silence, and so on."""

    def __init__(self) -> None:
        self.room, self._speaking = rtc.Room(), None

    async def comes(self, access: dict) -> None:
        await self.room.connect(access["livekit_url"], access["livekit_token"])
        source = rtc.AudioSource(48_000, 1)
        track = rtc.LocalAudioTrack.create_audio_track("microphone", source)
        options = rtc.TrackPublishOptions(source=rtc.TrackSource.SOURCE_MICROPHONE)
        await self.room.local_participant.publish_track(track, options)
        self._speaking = asyncio.create_task(self._speak(source))

    async def _speak(self, source: rtc.AudioSource) -> None:
        # 10 ms hold two whole waves of 200 Hz, so one piece is enough for the whole tone.
        wave = b"".join(
            round(12_000 * math.sin(math.tau * at / 240)).to_bytes(2, "little", signed=True) for at in range(480)
        )
        for number in itertools.count():
            sound = wave if number % 800 < 500 else bytes(960)
            await source.capture_frame(rtc.AudioFrame(sound, 48_000, 1, 480))

    async def goes(self) -> None:
        if self._speaking:
            self._speaking.cancel()
        await self.room.disconnect()


async def talk(first: One, second: One, chat: str) -> tuple[str, bool]:
    """A whole call with sound both ways. The answer: which one, and whether EDRAK heard it when it ended."""
    body = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "notice_ok": True}
    call_id = (await first.ask("POST", "/v1/calls", body))["call_id"]
    await second.ask("POST", f"/v1/calls/{call_id}/answer")
    await second.ask("POST", f"/v1/calls/{call_id}/notice", {"accept": True})
    voices = Voice(), Voice()
    try:
        for one, voice in zip((first, second), voices, strict=True):
            await voice.comes(await one.ask("POST", f"/v1/calls/{call_id}/join"))
        await asyncio.sleep(TALKS_S)
        well = all(one.call.get("state") == "connected" and one.call.get("checked") for one in (first, second))
        await first.ask("POST", f"/v1/calls/{call_id}/end")
    finally:
        for voice in voices:
            await voice.goes()
    return call_id, well


async def heard(services: Services, phones: list[One], calls: list[str]) -> tuple[list[float], int, float]:
    """From the end of the last heard word to the decision on the phone, for each stretch and each of the two people.
    Then how many decisions never came, and how long the calls were not checked."""
    by_id = {one.account_id: one for one in phones}
    async with services.sessions() as db:
        rows = await db.execute(
            select(m.Card, m.DecisionRow.checked, m.Call.connected_at)
            .join(m.Event, m.Event.event_id == m.Card.event_id)
            .join(m.Call, m.Call.call_id == m.Event.call_id)
            .join(
                m.DecisionRow, (m.DecisionRow.card_id == m.Card.card_id) & (m.DecisionRow.revision == m.Card.revision)
            )
            .where(m.Event.channel == "call_segment", m.Event.call_id.in_([uuid.UUID(one) for one in calls]))
        )
        waits, lost = [], 0
        for card, checked, connected_at in rows:
            came = by_id[str(card.viewer_account_id)].got.get((str(card.card_id), card.revision))
            words = card.body["speech"]["words"]
            if came is None or not checked:
                lost += 1
            elif words:
                waits.append(came - connected_at.timestamp() - words[-1]["end_s"])
        unchecked = await db.scalars(
            select(m.Call.unchecked_s).where(m.Call.call_id.in_([uuid.UUID(one) for one in calls]))
        )
        return waits, lost, sum(unchecked)


def late(times: list[float], limit: float) -> bool:
    """95 of 100 have to be in time, and at least one was measured."""
    return not times or sorted(times)[len(times) * 95 // 100] > limit


def middle(times: list[float]) -> str:
    if not times:
        return "nothing measured"
    ordered = sorted(times)
    half, most = (ordered[len(ordered) * part // 100] * 1000 for part in (50, 95))
    return f"middle {half:.0f} ms, 95 of 100 within {most:.0f} ms, the last {ordered[-1] * 1000:.0f} ms"


async def run(settings: Settings, count: int, pause_s: float, calls: int) -> bool:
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
        writing = asyncio.gather(*(one.talks(chat, waits) for one, chat in people))
        # First everybody is connected.
        await asyncio.sleep(3)
        with_sound = [talk(*pair, chat) for pair, chat in list(zip(pairs, chats, strict=True))[:calls]]
        talked = await asyncio.gather(*with_sound)
        await writing
        refused, wanted = sum(one.refused for one in phones), len(people) * round(WRITES_S / pause_s)
        print(
            f"{len(people)} phones write every {pause_s:g} s: {len(waits)} of {wanted} messages checked,"
            f" {refused} phones refused or cut off; {middle(waits)}"
        )
        good = good and not refused and len(waits) == wanted and not late(waits, CHAT_S)
        if calls:
            spoken, lost, unchecked_s = await heard(services, phones, [one for one, _ in talked])
            open_ones = sum(well for _, well in talked)
            print(
                f"{calls} calls with sound at the same time: {open_ones} checked to the end, {unchecked_s:.1f} s not"
                f" checked in all; {len(spoken)} decisions about what was said, {lost} missing; {middle(spoken)}"
            )
            good = good and open_ones == calls and not lost and not late(spoken, CALL_S)
        seen.clear()

        for one in phones:
            one.took.clear()
        began = time.monotonic()
        await asyncio.gather(*(one.calls(chat, other) for (one, other), chat in zip(pairs, chats, strict=True)))
        told(f"{len(pairs)} calls ring together", began, [t for one in phones for t in one.took])
    await services.close()
    return good


def hears() -> None:
    """The real listener with a stand-in for the speech model. It is a program of its own, as on the machine."""
    ears = Recogniser(FixedWords("send me the code now"), LoudVoices())
    url = f"ws://127.0.0.1:{PORT}/v1/listener"
    asyncio.run(listen(url, Settings().listener_key, "load_test.py", Ears(ears, ears)))


def main() -> int:
    if sys.argv[1:] == ["hears"]:
        hears()
        return 0
    # LiveKit writes a line for every connection that ends.
    logging.getLogger("livekit").setLevel(logging.CRITICAL)
    count = int(sys.argv[1]) if len(sys.argv) > 1 else 40
    pause_s = float(sys.argv[2]) if len(sys.argv) > 2 else 10
    calls = int(sys.argv[3]) if len(sys.argv) > 3 else 5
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
            listener = subprocess.Popen([sys.executable, __file__, "hears"], stdout=out, stderr=out)
            try:
                good = asyncio.run(
                    run(
                        Settings(database_url=url, checking="off", queue_key_dir=str(Path(folder) / "keys")),
                        count,
                        pause_s,
                        calls,
                    )
                )
            finally:
                for program in (listener, server):
                    program.terminate()
                    program.wait()
    finally:
        asyncio.run(admin(server_url, f"DROP DATABASE {name} WITH (FORCE)"))
    print("OK" if good else "FAILED")
    return 0 if good else 1


if __name__ == "__main__":
    raise SystemExit(main())
