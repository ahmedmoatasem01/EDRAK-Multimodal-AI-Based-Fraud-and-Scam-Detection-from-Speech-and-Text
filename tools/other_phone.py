"""What the device tests share: an emulator with the app, and another person without one. Only for development."""

import os
import re
import shutil
import subprocess
import time
import uuid
from pathlib import Path

import httpx

ROOT = Path(__file__).resolve().parent.parent
APK = ROOT / "app/build/app/outputs/flutter-apk/app-debug.apk"
APP = "com.edrakteam.edrak"
SERVER = "127.0.0.1:8000"
MAILBOX = "http://127.0.0.1:8025"


class Phone:
    """The emulator with the app."""

    def __init__(self, device: str) -> None:
        if not device.startswith("emulator-"):
            # The tests take the app off, and with it everything that belongs to it.
            raise SystemExit("only for an emulator")
        name = shutil.which("adb") or str(Path(os.environ["ANDROID_HOME"]) / "platform-tools" / "adb")
        self._command = [name, "-s", device]

    def adb(self, *words: str) -> str:
        done = subprocess.run([*self._command, *words], capture_output=True, timeout=60)
        return done.stdout.decode(errors="replace")

    def install(self) -> None:
        self.adb("uninstall", APP)
        self.adb("install", str(APK))

    def give(self, text: str) -> None:
        """What a test needs to know, so that it is not built again for every run."""
        self.adb("shell", f"run-as {APP} sh -c 'mkdir -p files && echo {text} > files/test'")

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


class Person:
    """The other person, without an app."""

    def __init__(self, name: str, invite: str) -> None:
        self._http = httpx.Client(base_url=f"http://{SERVER}/v1", timeout=20)
        self._access = ""
        device = {"device_id": str(uuid.uuid4()), "platform": "android", "app_version": "0.1.0"}
        email = f"{name.lower()}.{uuid.uuid4().hex[:8]}@mail.example"
        self.ask("POST", "/auth/email/start", {"email": email})
        body = {"email": email, "code": _code(email), "invite": invite, "device": device}
        me = self.ask("POST", "/auth/email/verify", body).json()
        self._access, self.account_id = me["access"], me["account_id"]
        self.ask("POST", "/me/consent", {"version": "1", "age_ok": True, "accepted": True})
        self.ask("PATCH", "/me", {"display_name": name})
        # The first message of the live connection.
        self.hello = {
            "type": "hello",
            "token": self._access,
            "device_id": device["device_id"],
            "app_version": "0.1.0",
            "protocol": 1,
        }

    def ask(self, method: str, path: str, body: dict | None = None) -> httpx.Response:
        headers = {"Authorization": f"Bearer {self._access}"} if self._access else {}
        answer = self._http.request(method, path, json=body, headers=headers)
        answer.raise_for_status()
        return answer

    def chat_with(self, email: str) -> str:
        found = self.ask("POST", "/contacts/find", {"email": email}).json()
        return self.ask("POST", "/conversations", {"account_id": found["account_id"]}).json()["conversation_id"]


def _code(email: str) -> str:
    for _ in range(50):
        found = httpx.get(f"{MAILBOX}/api/v1/search", params={"query": f"to:{email}"}).json()["messages"]
        if found:
            return httpx.get(f"{MAILBOX}/api/v1/message/{found[0]['ID']}").json()["Text"][:6]
        time.sleep(0.2)
    raise SystemExit("no email came")
