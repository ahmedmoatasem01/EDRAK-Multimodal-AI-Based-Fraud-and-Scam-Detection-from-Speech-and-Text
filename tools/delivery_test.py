"""Task 5.4: the app is killed again and again while messages come in, and loses none and shows none twice.

On an Android emulator, with `app/integration_test/delivery_test.dart` built as a debug app, and with the server running
(README):

    uv run python tools/delivery_test.py emulator-5554 SECOND_INVITE
"""

import json
import os
import random
import re
import shutil
import subprocess
import sys
import threading
import time
import uuid
from pathlib import Path

import httpx
from websockets.sync.client import connect

ROOT = Path(__file__).resolve().parent.parent
APK = ROOT / "app/build/app/outputs/flutter-apk/app-debug.apk"
APP = "com.edrakteam.edrak"
SERVER = "127.0.0.1:8000"
MAILBOX = "http://127.0.0.1:8025"
KILLS = 8
MESSAGES = 800


class Phone:
    """The emulator with the app."""

    def __init__(self, device: str) -> None:
        name = shutil.which("adb") or str(Path(os.environ["ANDROID_HOME"]) / "platform-tools" / "adb")
        self._command = [name, "-s", device]

    def adb(self, *words: str) -> str:
        done = subprocess.run([*self._command, *words], capture_output=True, timeout=60)
        return done.stdout.decode(errors="replace")

    def start(self) -> None:
        self.adb("logcat", "-c")
        self.adb("shell", "am", "start", "-n", f"{APP}/.MainActivity")

    def said(self) -> str:
        written = self.adb("logcat", "-d", "-s", "flutter")
        if "EXCEPTION" in written:
            raise SystemExit(written[-3000:])
        return written

    def wait_for(self, pattern: str, seconds: float) -> re.Match:
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            if found := re.search(pattern, self.said()):
                return found
            time.sleep(0.2)
        raise SystemExit(f"it never said {pattern}. The last lines:\n{self.said()[-1500:]}")

    def has(self) -> tuple[int, int, bool]:
        """How many messages there are, how many different ones, and whether they are in order."""
        found = re.findall(r"DELIVERY has (\d+) different (\d+) in order (\w+)", self.said())
        return (int(found[-1][0]), int(found[-1][1]), found[-1][2] == "true") if found else (0, 0, True)


class Mona:
    """The other person, without an app."""

    def __init__(self, invite: str) -> None:
        self._http = httpx.Client(base_url=f"http://{SERVER}/v1", timeout=20)
        self._device = str(uuid.uuid4())
        email = f"mona.{uuid.uuid4().hex[:8]}@mail.example"
        self._ask("POST", "/auth/email/start", {"email": email})
        device = {"device_id": self._device, "platform": "android", "app_version": "0.1.0"}
        body = {"email": email, "code": _code(email), "invite": invite, "device": device}
        self._access = self._ask("POST", "/auth/email/verify", body).json()["access"]
        self._ask("POST", "/me/consent", {"version": "1", "age_ok": True, "accepted": True})
        self._ask("PATCH", "/me", {"display_name": "Mona"})

    def _ask(self, method: str, path: str, body: dict) -> httpx.Response:
        headers = {"Authorization": f"Bearer {self._access}"} if hasattr(self, "_access") else {}
        answer = self._http.request(method, path, json=body, headers=headers)
        answer.raise_for_status()
        return answer

    def chat_with(self, email: str) -> str:
        found = self._ask("POST", "/contacts/find", {"email": email}).json()
        return self._ask("POST", "/conversations", {"account_id": found["account_id"]}).json()["conversation_id"]

    def write(self, chat: str, first: int, last: int, pause: float) -> None:
        hello = {"type": "hello", "token": self._access, "device_id": self._device, "app_version": "0.1.0"}
        with connect(f"ws://{SERVER}/v1/ws") as line:
            line.send(json.dumps(hello | {"protocol": 1}))
            line.recv(10)
            for number in range(first, last + 1):
                message = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "text": f"number {number}"}
                line.send(json.dumps({"type": "message.send"} | message))
                answer = json.loads(line.recv(20))
                if (answer["type"], answer.get("seq")) != ("accepted", number):
                    raise SystemExit(f"message {number}: {answer}")
                time.sleep(pause)


def _code(email: str) -> str:
    for _ in range(50):
        found = httpx.get(f"{MAILBOX}/api/v1/search", params={"query": f"to:{email}"}).json()["messages"]
        if found:
            return httpx.get(f"{MAILBOX}/api/v1/message/{found[0]['ID']}").json()["Text"][:6]
        time.sleep(0.2)
    raise SystemExit("no email came")


def main() -> int:
    device, invite = sys.argv[1:3]
    if not device.startswith("emulator-"):
        # It takes the app off, and with it everything that belongs to it.
        raise SystemExit("only for an emulator")
    phone, chance = Phone(device), random.Random(54)  # noqa: S311
    phone.adb("uninstall", APP)
    phone.adb("install", str(APK))
    phone.start()
    email = phone.wait_for(r"DELIVERY account (\S+)", 40)[1]
    mona = Mona(invite)
    chat = mona.chat_with(email)

    # A stream of messages, faster than the limit of the server lets one phone write for long.
    writing = threading.Thread(target=mona.write, args=(chat, 1, MESSAGES, 0.02))
    writing.start()
    shown = between = 0
    ok = True
    for number in range(KILLS):
        # The first number after "0" is what was in the file, except at the very first start. Messages that it showed
        # and had not saved are not in it.
        saved = int(phone.wait_for(r"DELIVERY has ([1-9]\d*)", 40)[1])
        between += saved < shown
        # Then new ones come in, and in the middle of that it is killed.
        end = time.monotonic() + 40
        while phone.has()[0] <= max(saved, shown) and time.monotonic() < end:
            pass
        time.sleep(chance.uniform(0, 0.3))
        phone.adb("shell", "am", "force-stop", APP)
        shown, different, in_order = phone.has()
        print(f"kill {number + 1}: from the file {saved}, then {shown}, in order: {in_order}", flush=True)
        ok &= shown == different and shown > saved and in_order
        phone.start()
    print(f"killed between showing and saving: {between} times")
    writing.join()
    for _ in range(100):
        if phone.has()[0] >= MESSAGES:
            break
        time.sleep(0.3)
    total, different, in_order = phone.has()
    print(f"at the end: {total} of {MESSAGES} messages, {different} different, in order: {in_order}")
    ok &= (total, different, in_order) == (MESSAGES, MESSAGES, True)
    # And once more from the file alone.
    time.sleep(1)
    phone.adb("shell", "am", "force-stop", APP)
    phone.start()
    phone.wait_for(rf"DELIVERY has {MESSAGES} different {MESSAGES} in order true", 40)
    print("after a new start: all there")
    phone.adb("uninstall", APP)
    print("OK" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
