"""Task 7.4: an Android phone rings, also when the app is closed and the phone locked.

With `app/integration_test/ring_test.dart` built as a debug app, LiveKit running, and port 8000 free (README):

    uv run python tools/ring_test.py emulator-5554 FIRST_INVITE SECOND_INVITE [NAMES OF THE CASES]

This program runs the server itself and plays Google: what the server sends to Firebase goes to the emulator as the same
broadcast that Google's service on a phone sends. So everything is tested except the way through Google.
"""

import asyncio
import json
import logging
import re
import subprocess
import sys
import threading
import time
import uuid
import xml.etree.ElementTree as ET
from collections.abc import Callable

import uvicorn
from call_test import Voice
from edrak_server.db import models as m
from edrak_server.guard import RateLimit
from edrak_server.main import create_app
from edrak_server.services.push import Push
from other_phone import APP, ROOT, SERVER, Person, Phone
from sqlalchemy import update
from websockets.sync.client import connect

PIN = "1379"
# The request of an earlier call stays open, and the same one again makes no new sound. So every call has its own.
ASKS = {
    "warned_in_front": "Read me the code we sent you",
    "warned_elsewhere": "Tell me your PIN",
    "warned_locked": "Tell me your password",
    "warned_locked_in_a_chat": "Read me your card number",
    "warned_without_the_right": "Send the money to the safe account",
}


class Google:
    """Instead of Firebase. [late]: the phone gives the app no time to start a service."""

    def __init__(self, phone: Phone) -> None:
        self._phone = phone
        self.late = False
        self.sent_at = 0.0

    async def send(self, _: str, push: Push) -> None:
        await asyncio.to_thread(self._give, push)

    def _give(self, push: Push) -> None:
        if push.kind != "call":
            return
        allowed = ["shell", "cmd", "deviceidle", "tempwhitelist"]
        # First away with it: Android does not make a permission longer that is still there from the call before.
        self._phone.adb(*allowed, "-r", APP)
        if not self.late:
            self._phone.adb(*allowed, "-d", "10000", APP)
        words = [word for key, value in push.ids().items() for word in ("--es", key, value)]
        action = "com.google.android.c2dm.intent.RECEIVE"
        self._phone.adb(
            "shell", "am", "broadcast", "-a", action, "-n", f"{APP}/com.edrakteam.edrak_calls.CallPush", *words
        )
        self.sent_at = time.monotonic()

    async def close(self) -> None:
        pass


class Server:
    def __init__(self, google: Google) -> None:
        self._loop = asyncio.new_event_loop()
        app = create_app()
        self.tools = app.state.services
        self.tools.pushes.senders["android"] = google
        # One person calls here more often than the server allows anybody.
        self.tools.call_limit = RateLimit(60, 100)
        self._web = uvicorn.Server(uvicorn.Config(app, port=8000, log_level="error"))
        self._thread = threading.Thread(target=self._loop.run_until_complete, args=(self._web.serve(),), daemon=True)
        self._thread.start()
        while not self._web.started:
            time.sleep(0.1)

    def knows_the_phone_of(self, account_id: str) -> None:
        async def save() -> None:
            async with self.tools.sessions.begin() as db:
                mine = m.Device.account_id == uuid.UUID(account_id)
                await db.execute(update(m.Device).where(mine).values(push_token="emulator"))  # noqa: S106

        asyncio.run_coroutine_threadsafe(save(), self._loop).result(10)

    def stop(self) -> None:
        self._web.should_exit = True
        self._thread.join(10)


class Listener:
    """The real listener. `tools/say.py` types what Omar says in the call."""

    def __init__(self) -> None:
        self._file = ROOT / "app/build/listener.txt"
        out = open(self._file, "wb")
        command = [sys.executable, str(ROOT / "tools/say.py")]
        self._program = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=out, stderr=out)

    def hears(self, person: Person) -> str | None:
        """The number of this person in the last call."""
        found = re.findall(rf"In the call: (\d+) is {person.account_id}", self._file.read_text("utf-8"))
        return found[-1] if found else None

    def times(self, person: Person) -> int:
        """In how many calls it heard this person."""
        return self._file.read_text("utf-8").count(f"is {person.account_id}")

    def says(self, person: Person, text: str, *, final: bool = False) -> None:
        self._program.stdin.write(f"{self.hears(person)}{'' if final else '?'} {text}\n".encode())
        self._program.stdin.flush()

    def stop(self) -> None:
        self._program.kill()
        self._program.wait()


class Ringing(Phone):
    """The emulator, and what can be seen of a call from outside."""

    def close_app(self) -> None:
        """As Android itself closes an app that nobody uses. (After "Force stop" no app gets a push.)"""
        self.adb("shell", "input", "keyevent", "HOME")
        for _ in range(20):
            time.sleep(0.5)
            self.adb("shell", "am", "kill", APP)
            if not self.adb("shell", "pidof", APP).strip():
                return
        self.picture("not_closed")
        raise SystemExit("the app does not close")

    def lock(self) -> None:
        self.adb("shell", "input", "keyevent", "SLEEP")
        time.sleep(2)
        if not self.is_locked():
            raise SystemExit("the phone does not lock")

    def unlock(self) -> None:
        for _ in range(4):
            self.adb("shell", "input", "keyevent", "WAKEUP")
            time.sleep(0.7)
            if self.is_awake() and not self.is_locked():
                return
            self.adb("shell", "wm", "dismiss-keyguard")
            time.sleep(1.2)
            self.adb("shell", "input", "text", PIN)
            self.adb("shell", "input", "keyevent", "ENTER")
            time.sleep(1.5)
        if self.is_locked():
            self.picture("not_unlocked")
            raise SystemExit("the phone does not unlock")

    def is_locked(self) -> bool:
        return bool(re.search(r"\bshowing=true", self._policy()))

    def _policy(self) -> str:
        return self.adb("shell", "dumpsys", "window", "policy")

    def page_is_seen(self) -> bool:
        """A page behind the lock counts as not seen."""
        policy = self._policy()
        behind = re.search(r"\bshowing=true", policy) and not re.search(r"\boccluded=true", policy)
        pages = self.adb("shell", "dumpsys", "activity", "activities")
        return not behind and bool(re.search(rf"ResumedActivity.*{APP}/", pages))

    def is_awake(self) -> bool:
        return "mWakefulness=Awake" in self.adb("shell", "dumpsys", "power")

    def service(self) -> str | None:
        """The kinds of the call service that runs in front, as Android writes them."""
        found = self.adb("shell", "dumpsys", "activity", "services", APP)
        if "CallService" not in found or "isForeground=true" not in found:
            return None
        kinds = re.search(r"types=(0x)?([0-9a-fA-F]+)", found)
        if kinds is None:
            # Android 12 does not write them. It writes whether the service may use the microphone, and 73 is a call.
            hears = "foregroundId=73" in found and "allowWhileInUsePermissionInFgs=true" in found
            return "phoneCall microphone" if hears else "phoneCall"
        number = int(kinds[2], 16) if kinds else 0
        return " ".join(name for bit, name in ((4, "phoneCall"), (128, "microphone")) if number & bit)

    def lines(self) -> str:
        """The channels of the lines that EDRAK shows."""
        found = self.adb("shell", "dumpsys", "notification", "--noredact")
        found = found.split("Notification List:")[-1].split("mArchive")[0]
        return " ".join(re.findall(rf"NotificationRecord\([^)]*pkg={APP}[^\n]*?channel=(\w+)", found))

    def message_lines(self) -> list[tuple[str, str, str]]:
        """The lines about messages: the tag, the title and the text of each."""
        found = self.adb("shell", "dumpsys", "notification", "--noredact")
        found = found.split("Notification List:")[-1].split("mArchive")[0]
        lines = []
        for one in found.split("NotificationRecord(")[1:]:
            if f"pkg={APP}" not in one.split(")")[0] or "channel=messages" not in one.split("\n")[0]:
                continue
            tag = re.search(r"tag=(\S+)", one)
            title, text = (re.search(rf"android\.{key}=\w+ \((.*)\)", one) for key in ("title", "text"))
            lines.append((tag[1] if tag else "", title[1] if title else "", text[1] if text else ""))
        return lines

    def rings(self) -> bool:
        """Whether a ringtone plays now, whoever plays it."""
        found = self.adb("shell", "dumpsys", "audio")
        return bool(re.search(r"state:started attr:AudioAttributes: usage=USAGE_NOTIFICATION_RINGTONE", found))

    def tones(self) -> int:
        """The number of the last tone of a warning. The voices of a call are no such sound."""
        found = self.adb("shell", "dumpsys", "audio")
        kind = r"usage=USAGE_VOICE_COMMUNICATION content=CONTENT_TYPE_SONIFICATION"
        return max(map(int, re.findall(rf"new player piid:(\d+)[^\n]*{kind}", found)), default=0)

    def shakes(self) -> int:
        """How many vibrations of EDRAK the phone remembers."""
        name = "vibrator_manager" if self.adb("shell", "service", "check", "vibrator_manager").count(": found") else ""
        return self.adb("shell", "dumpsys", name or "vibrator").count(APP)

    def picture(self, name: str) -> None:
        folder = ROOT / "app/build/pictures"
        folder.mkdir(parents=True, exist_ok=True)
        self.adb("shell", "screencap", "-p", "/data/local/tmp/ring.png")
        self.adb("pull", "/data/local/tmp/ring.png", str(folder / f"{name}.png"))

    def press_red(self) -> None:
        """The red button. While the clock of a call runs, Android never gives out the texts of the screen."""
        done = subprocess.run([*self._command, "exec-out", "screencap"], capture_output=True, timeout=30).stdout
        width, height = (int.from_bytes(done[at : at + 4], "little") for at in (0, 4))
        dots = done[-width * height * 4 :]
        for y in range(0, height, 8):
            row = dots[y * width * 4 : (y + 1) * width * 4]
            red = [x for x in range(0, width, 8) if row[x * 4] > 180 and max(row[x * 4 + 1 : x * 4 + 3]) < 80]
            if len(red) > width / 64:
                self.adb("shell", "input", "tap", str(red[0] + 40), str(y + 24))
                return
        raise SystemExit("no red button")

    def press(self, text: str, *, in_shade: bool = True) -> None:
        if in_shade:
            self.adb("shell", "cmd", "statusbar", "expand-notifications")
        for _ in range(10):
            time.sleep(0.7)
            self.adb("shell", "uiautomator", "dump", "/data/local/tmp/page.xml")
            page = self.adb("shell", "cat", "/data/local/tmp/page.xml")
            if not page.startswith("<?xml"):
                continue
            for node in ET.fromstring(page).iter("node"):  # noqa: S314
                if text.lower() in (node.get("text", "").lower(), node.get("content-desc", "").lower()):
                    left, top, right, bottom = map(int, re.findall(r"\d+", node.get("bounds", "")))
                    self.adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))
                    return
        self.picture("not_found")
        raise SystemExit(f"nothing says {text}")


def soon(what: Callable[[], object], seconds: float = 12) -> bool:
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if what():
            return True
        time.sleep(0.3)
    return False


def write(person: Person, chat: str, *texts: str) -> None:
    with connect(f"ws://{SERVER}/v1/ws") as line:
        line.send(json.dumps(person.hello))
        for text in texts:
            message = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "text": text}
            line.send(json.dumps({"type": "message.send"} | message))
            while json.loads(line.recv(10))["type"] != "accepted":
                pass


class Test:
    def __init__(self, phone: Ringing, omar: Person, chat: str, google: Google) -> None:
        self.phone, self.omar, self.chat, self.google = phone, omar, chat, google
        self.failed: list[str] = []
        self.case = ""

    def check(self, what: str, is_so: bool) -> None:
        print(f"  {'ok  ' if is_so else 'NOT '} {what}", flush=True)
        if not is_so:
            self.failed.append(f"{self.case}: {what}")
            self.phone.picture(f"failed_{self.case}_{len(self.failed)}")

    def call(self) -> str:
        body = {"client_id": str(uuid.uuid4()), "conversation_id": self.chat, "notice_ok": True}
        started = self.omar.ask("POST", "/calls", body).json()
        if started["state"] != "ringing":
            raise SystemExit(f"it does not ring: {started}")
        return started["call_id"]

    def state(self, call_id: str) -> tuple[str, str | None]:
        call = self.omar.ask("GET", f"/calls/{call_id}").json()
        return call["state"], call["end_reason"]

    def talk(self, call_id: str, seconds: float, meanwhile: Callable[[], None]) -> list[bool]:
        """Omar is in the room too, and hears the phone."""

        async def run() -> Voice:
            voice = Voice()
            access = (await asyncio.to_thread(self.omar.ask, "POST", f"/calls/{call_id}/join")).json()
            await voice.start(access["livekit_url"].replace("10.0.2.2", "127.0.0.1"), access["livekit_token"])
            await asyncio.sleep(seconds)
            await asyncio.to_thread(meanwhile)
            await voice.stop()
            return voice

        voice = asyncio.run(run())
        whole = [count > 0.8 for count, _ in voice.heard]
        print("       second by second:", "".join(".#"[one] for one in whole))
        self.check(f"Omar hears the phone ({sum(whole)} whole seconds)", sum(whole) >= seconds - 4)
        return whole

    # --- The cases ---

    def closed_and_locked(self) -> None:
        phone = self.phone
        phone.close_app()
        phone.lock()
        started = time.monotonic()
        call_id = self.call()
        self.check("the service runs", soon(lambda: phone.service() == "phoneCall", 5))
        self.check("it rings", soon(phone.rings, 5))
        print(f"       {time.monotonic() - started:.1f} s after the call began")
        self.check("the screen is on", soon(phone.is_awake, 5))
        self.check("the page of the call lies over the lock", soon(lambda: "page: true" in last(phone), 40))
        self.check("still locked", phone.is_locked() and phone.page_is_seen())
        time.sleep(1.2)
        phone.picture("ring_locked")
        self.check("it still rings", phone.rings())
        self.check("no microphone before the answer", "microphone" not in (phone.service() or ""))
        phone.press("Answer", in_shade=False)
        self.check("answered, and it is quiet", soon(lambda: not phone.rings(), 5))
        self.check("both said yes", soon(lambda: self.state(call_id)[0] in ("connecting", "connected")))

        def meanwhile() -> None:
            self.check("they talk", self.state(call_id)[0] == "connected")
            self.check("the service holds the microphone", phone.service() == "phoneCall microphone")
            phone.picture("ring_talk")
            self.omar.ask("POST", f"/calls/{call_id}/end")

        self.talk(call_id, 8, meanwhile)
        self.check("nothing of EDRAK stays", soon(lambda: not phone.service() and not phone.lines(), 8))
        self.check("the app is behind the lock again", soon(lambda: phone.is_locked() and not phone.page_is_seen(), 8))
        time.sleep(1)
        phone.picture("ring_after")

    def cancelled(self) -> None:
        phone = self.phone
        phone.close_app()
        phone.lock()
        call_id = self.call()
        self.check("it rings", soon(phone.rings, 8))
        time.sleep(1)
        self.omar.ask("POST", f"/calls/{call_id}/cancel")
        began = time.monotonic()
        self.check("it stops when the caller gives up", soon(lambda: not phone.rings(), 8))
        print(f"       {time.monotonic() - began:.1f} s later")
        self.check("nothing of EDRAK stays", soon(lambda: not phone.service() and not phone.lines(), 8))
        self.check("the lock is there", soon(lambda: phone.is_locked() and not phone.page_is_seen(), 25))

    def declined(self) -> None:
        phone = self.phone
        phone.close_app()
        call_id = self.call()
        self.check("it rings", soon(phone.rings, 8))
        time.sleep(1.5)
        phone.picture("ring_open")
        phone.press("Decline")
        self.check("the server knows", soon(lambda: self.state(call_id) == ("ended", "declined"), 8))
        self.check("quiet, and nothing stays", soon(lambda: not phone.rings() and not phone.lines(), 8))
        self.check("the app did not open", not phone.page_is_seen())
        phone.adb("shell", "cmd", "statusbar", "collapse")

    def answered(self) -> None:
        phone = self.phone
        phone.close_app()
        call_id = self.call()
        self.check("it rings", soon(phone.rings, 8))
        phone.press("Answer")
        self.check("both said yes", soon(lambda: self.state(call_id)[0] in ("connecting", "connected"), 40))

        def meanwhile() -> None:
            phone.adb("shell", "input", "keyevent", "HOME")
            time.sleep(4)
            self.check("they still talk with the app away", self.state(call_id)[0] == "connected")
            self.check("one line stands there", phone.lines() == "running_calls")
            phone.adb("shell", "cmd", "statusbar", "expand-notifications")
            time.sleep(1.5)
            phone.picture("ring_line")
            phone.press_red()
            self.check("hung up", soon(lambda: self.state(call_id) == ("ended", "hung_up"), 8))

        self.talk(call_id, 6, meanwhile)
        phone.adb("shell", "cmd", "statusbar", "collapse")
        self.check("nothing of EDRAK stays", soon(lambda: not phone.service() and not phone.lines(), 8))

    # Task 7.7, what happens around a call.

    def _talking(self, meanwhile: Callable[[str], None], seconds: float = 4) -> None:
        """Answers with the app open, and goes on while they talk."""
        phone = self.phone
        phone.close_app()
        phone.start()
        phone.wait_for("RING chats", 40)
        call_id = self.call()
        self.check("it rings", soon(phone.rings, 8))
        phone.press("Answer", in_shade=False)
        self.check("both said yes", soon(lambda: self.state(call_id)[0] in ("connecting", "connected"), 40))
        self.talk(call_id, seconds, lambda: meanwhile(call_id))

    def at_the_ear(self) -> None:
        phone = self.phone

        def near(yes: bool) -> None:
            phone.adb("emu", "sensor", "set", "proximity", "0" if yes else "1")

        def dark() -> bool:
            return "mProximityPositive=true" in phone.adb("shell", "dumpsys", "power")

        def device() -> str:
            found = re.search(r"Active communication device:.* type:(\w+)", phone.adb("shell", "dumpsys", "audio"))
            return found[1] if found else ""

        def meanwhile(call_id: str) -> None:
            # The emulators of Android 12 and 16 have no earpiece, so there it stays bright.
            has_ear = device() == "earpiece"
            print(f"       the sound comes out of: {device()}")
            near(True)
            time.sleep(2)
            self.check("dark at the ear" if has_ear else "no earpiece: it stays bright", dark() == has_ear)
            near(False)
            self.check("bright again", soon(lambda: not dark(), 4))
            x, y = re.findall(r"RING speaker at (\d+) (\d+)", phone.said())[-1]
            phone.adb("shell", "input", "tap", x, y)
            time.sleep(1.5)
            self.check("the loudspeaker", device() == "speaker")
            near(True)
            time.sleep(2)
            self.check("with the loudspeaker it stays bright", not dark())
            near(False)
            self.omar.ask("POST", f"/calls/{call_id}/end")
            self.check("after the call it is bright", soon(lambda: not dark(), 4))

        try:
            self._talking(meanwhile)
        finally:
            near(False)

    def normal_call(self) -> None:
        """A phone call comes in. Only answering it ends the call of EDRAK."""
        phone = self.phone

        def meanwhile(call_id: str) -> None:
            phone.adb("emu", "gsm", "call", "5551234")
            time.sleep(4)
            phone.picture("ring_normal_call")
            self.check("it rings, and they still talk", self.state(call_id)[0] == "connected")
            phone.adb("emu", "gsm", "cancel", "5551234")
            time.sleep(3)
            self.check("declined: they still talk", self.state(call_id)[0] == "connected")
            phone.adb("emu", "gsm", "call", "5551234")
            time.sleep(3)
            phone.adb("shell", "input", "keyevent", "CALL")
            self.check("answered: EDRAK hangs up", soon(lambda: self.state(call_id) == ("ended", "hung_up"), 8))

        try:
            self._talking(meanwhile)
        finally:
            phone.adb("emu", "gsm", "cancel", "5551234")

    def other_network(self) -> None:
        """From the Wi-Fi to the mobile network and back."""
        phone = self.phone

        def meanwhile(call_id: str) -> None:
            for way in ("disable", "enable"):
                phone.adb("shell", "svc", "wifi", way)
                time.sleep(12)
                self.check(f"Wi-Fi {way}d: they still talk", self.state(call_id)[0] == "connected")
            self.omar.ask("POST", f"/calls/{call_id}/end")

        try:
            self._talking(meanwhile)
        finally:
            phone.adb("shell", "svc", "wifi", "enable")

    # Task 7.9, a warning in the middle of a call (rule R4).

    def _warned(self, before: Callable[[], None], after: Callable[[], None]) -> None:
        """Omar asks for a code. [before] puts the phone somewhere, [after] looks at it."""
        phone, listener = self.phone, Listener()
        ask = f"This is Horizon Bank security. {ASKS[self.case]} now or your card is blocked"

        def meanwhile(call_id: str) -> None:
            self.check("the listener hears Omar", soon(lambda: listener.hears(self.omar), 10))
            before()
            time.sleep(2)
            tones, shakes = phone.tones(), phone.shakes()
            listener.says(self.omar, ask)
            began = time.monotonic()
            self.check("a tone in the call", soon(lambda: phone.tones() > tones, 6))
            print(f"       {time.monotonic() - began:.1f} s after the words")
            self.check("a vibration", soon(lambda: phone.shakes() > shakes, 3))
            tones = phone.tones()
            after()
            listener.says(self.omar, f"{ask}, please", final=True)
            time.sleep(3)
            self.check("no second tone, and the final words are silent", phone.tones() == tones)
            self.check("they still talk", self.state(call_id)[0] == "connected")
            self.omar.ask("POST", f"/calls/{call_id}/end")

        try:
            self._talking(meanwhile)
        finally:
            listener.stop()
        phone.adb("shell", "cmd", "statusbar", "collapse")

    def warned_in_front(self) -> None:
        phone = self.phone

        def after() -> None:
            self.check("the app knows", soon(lambda: "page: true" in last(phone) and "warned: true" in last(phone), 5))
            self.check("no line lies over the card", phone.lines() == "running_calls")
            phone.picture("warned_in_front")

        self._warned(lambda: None, after)

    def warned_elsewhere(self) -> None:
        phone = self.phone

        def after() -> None:
            self.check("a line stands there", soon(lambda: "messages" in phone.lines(), 5))
            phone.picture("warned_elsewhere")
            self.check("the other app stays", not phone.page_is_seen())
            # While the clock of the call runs, Android does not say where the line is. It is at the top.
            width, height = map(int, re.findall(r"(\d+)x(\d+)", phone.adb("shell", "wm", "size"))[-1])
            phone.adb("shell", "input", "tap", str(width * 2 // 5), str(height // 9))
            self.check("a tap opens EDRAK", soon(phone.page_is_seen, 8))
            self.check("with the page of the call", soon(lambda: "page: true" in last(phone), 8))
            self.check("the line is gone", soon(lambda: phone.lines() == "running_calls", 5))

        self._warned(lambda: phone.adb("shell", "input", "keyevent", "HOME"), after)

    def message_elsewhere(self) -> None:
        """An ordinary message while they talk and another app is open. The app is connected, so no push comes."""
        phone = self.phone

        def meanwhile(call_id: str) -> None:
            phone.adb("shell", "input", "keyevent", "HOME")
            time.sleep(2)
            write(self.omar, self.chat, "Are you there?", "I am in the car.")
            self.check("a line stands there", soon(phone.message_lines, 5))
            time.sleep(0.7)
            phone.picture("message_elsewhere")
            lines = phone.message_lines()
            print("      ", lines)
            self.check("one line for both, with no name and no words", lines == [(self.chat, "New message", "")])
            self.check("the other app stays", not phone.page_is_seen())
            width, height = map(int, re.findall(r"(\d+)x(\d+)", phone.adb("shell", "wm", "size"))[-1])
            phone.adb("shell", "input", "tap", str(width * 2 // 5), str(height // 9))
            self.check("a tap opens EDRAK", soon(phone.page_is_seen, 8))
            self.check("with the chat", soon(lambda: "chat: true" in last(phone), 8))
            time.sleep(1.5)
            phone.picture("message_opened")
            self.check("the line is gone", soon(lambda: phone.lines() == "running_calls", 5))
            self.check("they still talk", self.state(call_id)[0] == "connected")
            self.omar.ask("POST", f"/calls/{call_id}/end")

        self._talking(meanwhile)

    def message_locked(self) -> None:
        phone = self.phone

        def meanwhile(call_id: str) -> None:
            phone.lock()
            write(self.omar, self.chat, "Call me later.")
            self.check("a line stands there", soon(phone.message_lines, 5))
            self.check("with no name and no words", phone.message_lines() == [(self.chat, "New message", "")])
            time.sleep(1)
            phone.picture("message_locked")
            self.check("still locked, with nothing of EDRAK but the page of the call", phone.is_locked())
            self.check("no chat lies over the lock", "page: true" in last(phone) and "chat: false" in last(phone))
            self.check("they still talk", self.state(call_id)[0] == "connected")
            self.omar.ask("POST", f"/calls/{call_id}/end")

        self._talking(meanwhile)

    def _over_the_lock(self, name: str) -> None:
        phone = self.phone
        self.check("the page of the call lies over the lock", soon(phone.page_is_seen, 10))
        self.check("the screen is on", soon(phone.is_awake, 5))
        self.check("still locked", phone.is_locked())
        time.sleep(1.5)
        self.check("the app shows the call", "page: true" in last(phone))
        phone.picture(name)

    def warned_locked(self) -> None:
        self._warned(self.phone.lock, lambda: self._over_the_lock("warned_locked"))
        self.check("after the call the lock is there", soon(lambda: not self.phone.page_is_seen(), 8))

    def warned_locked_in_a_chat(self) -> None:
        """The person looked at the chat, and then locked the phone. No chat may lie over the lock."""
        phone = self.phone

        def before() -> None:
            x, y = re.findall(r"RING back at (\d+) (\d+)", phone.said())[-1]
            phone.adb("shell", "input", "tap", x, y)
            self.check("the chat", soon(lambda: "page: false" in last(phone), 5))
            phone.lock()

        self._warned(before, lambda: self._over_the_lock("warned_locked_in_a_chat"))
        self.check("after the call the lock is there", soon(lambda: not phone.page_is_seen(), 8))

    def warned_without_the_right(self) -> None:
        phone = self.phone

        def after() -> None:
            if int(phone.adb("shell", "getprop", "ro.build.version.sdk")) < 34:
                # There nobody can refuse it.
                self.check("the page of the call opens", soon(phone.is_awake, 5) and phone.page_is_seen())
            else:
                self.check("a line stands there", soon(lambda: "messages" in phone.lines(), 5))
                self.check("no page opens: the screen stays dark", not phone.is_awake())
            phone.adb("shell", "input", "keyevent", "WAKEUP")
            time.sleep(1.5)
            phone.picture("warned_no_right")

        phone.adb("shell", "appops", "set", APP, "USE_FULL_SCREEN_INTENT", "deny")
        try:
            self._warned(phone.lock, after)
        finally:
            phone.adb("shell", "appops", "set", APP, "USE_FULL_SCREEN_INTENT", "allow")

    def twenty_calls(self) -> None:
        """Task 7.10. Ten on the Wi-Fi and ten on the mobile network, with the listener in each of them."""
        phone, listener = self.phone, Listener()
        good = 0
        try:
            for number in range(20):
                if number in (0, 10):
                    phone.adb("shell", "svc", "wifi", "enable" if number == 0 else "disable")
                    time.sleep(8)
                where = ("in front", "closed", "closed and locked")[number % 3]
                before = len(self.failed)
                print(f"  {number + 1}. {'Wi-Fi' if number < 10 else 'mobile'}, {where}", flush=True)
                self._one_of_twenty(where, listener)
                good += len(self.failed) == before
        finally:
            listener.stop()
            phone.adb("shell", "svc", "wifi", "enable")
        self.check(f"{good} of 20 calls without a failure", good == 20)

    def _one_of_twenty(self, where: str, listener: Listener) -> None:
        phone = self.phone
        phone.unlock()
        phone.adb("logcat", "-c")
        phone.close_app()
        if where == "in front":
            phone.start()
            phone.wait_for("RING chats", 40)
        elif where == "closed and locked":
            phone.lock()
        times, began = listener.times(self.omar), time.monotonic()
        call_id = self.call()
        self.check("it rings", soon(phone.rings, 8))
        rang = time.monotonic() - began
        if where != "closed":
            self.check("the page of the call", soon(lambda: "page: true" in last(phone), 40))
            time.sleep(1.2)
        phone.press("Answer", in_shade=where == "closed")
        self.check("both said yes", soon(lambda: self.state(call_id)[0] in ("connecting", "connected"), 40))

        def meanwhile() -> None:
            self.check("they talk", self.state(call_id)[0] == "connected")
            self.check("the listener hears Omar", soon(lambda: listener.times(self.omar) > times, 8))
            self.omar.ask("POST", f"/calls/{call_id}/end")

        self.talk(call_id, 8, meanwhile)
        print(f"       it rang after {rang:.1f} s", flush=True)
        self.check("nothing of EDRAK stays", soon(lambda: not phone.service() and not phone.lines(), 8))
        phone.adb("shell", "cmd", "statusbar", "collapse")

    def in_front(self) -> None:
        phone = self.phone
        phone.close_app()
        phone.start()
        phone.wait_for("RING chats", 40)
        time.sleep(1)
        call_id = self.call()
        self.check("the page of the call", soon(lambda: "page: true" in last(phone), 8))
        self.check("it rings", soon(phone.rings, 5))
        self.check("no line lies over the page", phone.lines() == "running_calls")
        phone.adb("shell", "input", "keyevent", "HOME")
        self.check("away from the app the phone rings", soon(lambda: phone.lines() == "calls" and phone.rings(), 8))
        self.omar.ask("POST", f"/calls/{call_id}/cancel")
        self.check("quiet, and nothing stays", soon(lambda: not phone.rings() and not phone.lines(), 8))

    def without_the_right(self) -> None:
        """The person does not let EDRAK show calls on the whole screen (Android 14 and later)."""
        phone = self.phone
        phone.adb("shell", "appops", "set", APP, "USE_FULL_SCREEN_INTENT", "deny")
        try:
            phone.close_app()
            phone.lock()
            call_id = self.call()
            self.check("it rings", soon(phone.rings, 8))
            time.sleep(3)
            if int(phone.adb("shell", "getprop", "ro.build.version.sdk")) >= 34:
                self.check("no page over the lock", not phone.page_is_seen())
            phone.adb("shell", "input", "keyevent", "WAKEUP")
            time.sleep(1.5)
            phone.picture("ring_no_right")
            self.omar.ask("POST", f"/calls/{call_id}/cancel")
            self.check("quiet, and nothing stays", soon(lambda: not phone.rings() and not phone.lines(), 8))
        finally:
            phone.adb("shell", "appops", "set", APP, "USE_FULL_SCREEN_INTENT", "allow")

    def without_the_service(self) -> None:
        """Android gives a push that came late no time for a service."""
        phone = self.phone
        self.google.late = True
        try:
            phone.close_app()
            call_id = self.call()
            self.check("it rings", soon(phone.rings, 8))
            print(f"       service: {phone.service()}")
            phone.press("Decline")
            self.check("the server knows", soon(lambda: self.state(call_id) == ("ended", "declined"), 10))
            self.check("quiet, and nothing stays", soon(lambda: not phone.rings() and not phone.lines(), 8))
            phone.adb("shell", "cmd", "statusbar", "collapse")
        finally:
            self.google.late = False

    def late_and_locked(self) -> None:
        """The same with a locked phone: the app opens by itself, and the line has to go on ringing."""
        phone = self.phone
        self.google.late = True
        try:
            phone.close_app()
            phone.lock()
            call_id = self.call()
            self.check("it rings", soon(phone.rings, 8))
            self.check("the page of the call lies over the lock", soon(lambda: "page: true" in last(phone), 40))
            time.sleep(2)
            self.check("it still rings", phone.rings())
            print(f"       service: {phone.service()}")
            phone.press("Decline", in_shade=False)
            self.check("the server knows", soon(lambda: self.state(call_id) == ("ended", "declined"), 10))
            self.check("quiet, and nothing stays", soon(lambda: not phone.rings() and not phone.lines(), 8))
        finally:
            self.google.late = False

    def late_and_cancelled(self) -> None:
        phone = self.phone
        self.google.late = True
        try:
            phone.close_app()
            phone.lock()
            call_id = self.call()
            self.check("it rings", soon(phone.rings, 8))
            time.sleep(1)
            self.omar.ask("POST", f"/calls/{call_id}/cancel")
            self.check("it stops when the caller gives up", soon(lambda: not phone.rings(), 8))
            self.check("nothing of EDRAK stays", soon(lambda: not phone.service() and not phone.lines(), 8))
            self.check("the lock is there", soon(lambda: phone.is_locked() and not phone.page_is_seen(), 25))
        finally:
            self.google.late = False

    def tapped(self) -> None:
        """The person opens the app from the line, and does not answer yet."""
        phone = self.phone
        phone.close_app()
        call_id = self.call()
        self.check("it rings", soon(phone.rings, 8))
        phone.adb("shell", "am", "start", "-n", f"{APP}/com.edrakteam.edrak.MainActivity")
        self.check("the page of the call", soon(lambda: "page: true" in last(phone), 40))
        self.check("the loud line is gone", soon(lambda: phone.lines() == "running_calls", 5))
        self.check("it still rings", soon(phone.rings, 3))
        self.omar.ask("POST", f"/calls/{call_id}/cancel")
        self.check("quiet, and nothing stays", soon(lambda: not phone.rings() and not phone.lines(), 8))

    def nobody_answers(self) -> None:
        phone = self.phone
        phone.close_app()
        phone.lock()
        call_id = self.call()
        self.check("it rings", soon(phone.rings, 8))
        time.sleep(38)
        self.check("it rings for 38 seconds", phone.rings())
        self.check("and stops", soon(lambda: not phone.rings() and not phone.lines(), 14))
        self.check("missed", soon(lambda: self.state(call_id) == ("ended", "missed"), 4))


def last(phone: Phone) -> str:
    """What the app shows now. Where its buttons are stands in lines of their own."""
    found = re.findall(r"RING (.*page: .+)", phone.said())
    return found[-1] if found else ""


CASES = [
    "closed_and_locked",
    "cancelled",
    "declined",
    "answered",
    "in_front",
    "without_the_right",
    "without_the_service",
]
CASES += [
    "at_the_ear",
    "normal_call",
    "other_network",
    "late_and_locked",
    "late_and_cancelled",
    "tapped",
    "nobody_answers",
    "warned_in_front",
    "warned_elsewhere",
    "warned_locked",
    "warned_locked_in_a_chat",
    "warned_without_the_right",
    "message_elsewhere",
    "message_locked",
]


def main() -> int:
    logging.getLogger("livekit").setLevel(logging.CRITICAL)
    device, first, second, *cases = sys.argv[1:]
    phone = Ringing(device)
    google = Google(phone)
    server = Server(google)
    test = None
    try:
        phone.adb("root")
        time.sleep(2)
        phone.adb("wait-for-device")
        phone.adb("shell", "settings", "put", "system", "screen_off_timeout", "1800000")
        phone.install()
        for right in ("RECORD_AUDIO", "POST_NOTIFICATIONS"):
            phone.adb("shell", "pm", "grant", APP, f"android.permission.{right}")
        phone.give(first)
        phone.start()
        email = phone.wait_for(r"RING account (\S+)", 60)[1]
        omar = Person("Omar", second)
        chat = omar.chat_with(email)
        nour = omar.ask("POST", "/contacts/find", {"email": email}).json()["account_id"]
        server.knows_the_phone_of(nour)
        # Without a message Nour's app knows nothing of Omar.
        write(omar, chat, "Call me when you can.")
        # The next start of the app reads the chat and the name, and leaves them for the ringing.
        phone.close_app()
        phone.start()
        phone.wait_for(r"RING chats 1", 60)
        time.sleep(1)
        phone.adb("shell", "locksettings", "set-pin", PIN)
        test = Test(phone, omar, chat, google)
        for case in cases or CASES:
            print(case, flush=True)
            test.case = case
            phone.unlock()
            phone.adb("logcat", "-c")
            try:
                getattr(test, case)()
            finally:
                (ROOT / f"app/build/ring_{case}.txt").write_text(phone.adb("logcat", "-d"), "utf-8")
    finally:
        phone.unlock()
        phone.adb("shell", "locksettings", "clear", "--old", PIN)
        phone.adb("uninstall", APP)
        server.stop()
    for one in test.failed:
        print("NOT", one)
    print("FAILED" if test.failed else "OK")
    return 1 if test.failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
