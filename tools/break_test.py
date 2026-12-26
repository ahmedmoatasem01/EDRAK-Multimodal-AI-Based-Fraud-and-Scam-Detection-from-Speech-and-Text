"""Task 5.1: the app on an Android emulator comes back by itself after airplane mode and after a restart of the server.

`app/integration_test/break_test.dart` runs in the app and says what it needs, in lines that start with "DO". This
program starts the server and does it. README, "The app with the real server", says how to build the app first.

    uv run python tools/break_test.py emulator-5554
"""

import os
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APK = "build/app/outputs/flutter-apk/app-debug.apk"
MOST_S = 200


class Server:
    def __init__(self) -> None:
        self._process: subprocess.Popen | None = None

    def start(self) -> None:
        command = [sys.executable, "-m", "uvicorn", "edrak_server.main:app", "--port", "8000"]
        with (ROOT / "app/build/server.txt").open("ab") as output:
            self._process = subprocess.Popen(command, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT)
        for _ in range(100):
            try:
                with urllib.request.urlopen("http://127.0.0.1:8000/v1/health", timeout=1):
                    return
            except OSError:
                time.sleep(0.1)
        raise SystemExit("the server does not start")

    def stop(self) -> None:
        if self._process is not None:
            self._process.kill()
            self._process.wait(timeout=10)
            self._process = None


def main() -> int:
    device = sys.argv[1]
    if not device.startswith("emulator-"):
        # A real phone on the Wi-Fi would lose the cable-free connection to this program as well.
        raise SystemExit("only for an emulator")
    adb, flutter = _tool("adb"), _tool("flutter")
    server = Server()

    def airplane(way: str) -> None:
        command = [adb, "-s", device, "shell", "cmd", "connectivity", "airplane-mode", way]
        subprocess.run(command, check=True, timeout=20)

    do = {
        "stop the server": server.stop,
        "start the server": server.start,
        "airplane mode on": lambda: airplane("enable"),
        "airplane mode off": lambda: airplane("disable"),
    }
    server.start()
    command = [flutter, "drive", "--no-pub", "-d", device, f"--use-application-binary={APK}"]
    command += ["--driver=integration_test/speed_driver.dart", "--target=integration_test/break_test.dart"]
    test = subprocess.Popen(
        command, cwd=ROOT / "app", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", errors="replace"
    )
    clock = threading.Timer(MOST_S, test.kill)
    clock.start()
    started = time.monotonic()
    try:
        for line in test.stdout:
            if found := re.search(r"(DO|AFTER) (.+)|(All tests passed|EXCEPTION|Expected:|Actual:).*", line):
                print(f"{time.monotonic() - started:6.1f} s  {found[0].strip()}", flush=True)
                if found[1] == "DO":
                    do[found[2].strip()]()
        return test.wait()
    finally:
        clock.cancel()
        test.kill()
        airplane("disable")
        server.stop()


def _tool(name: str) -> str:
    """From the path, or from the Android SDK of this computer."""
    sdk = os.environ.get("ANDROID_HOME", "")
    found = shutil.which(name) or shutil.which(name, path=str(Path(sdk) / "platform-tools"))
    if not found:
        raise SystemExit(f"{name} was not found. Set ANDROID_HOME to the folder of the Android SDK.")
    return found


if __name__ == "__main__":
    raise SystemExit(main())
