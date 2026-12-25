"""Task 5.2: a copied file with chats cannot be read, a killed app keeps them, and a new install starts empty.

On an Android emulator, with `app/integration_test/storage_test.dart` built as a debug app (README):

    uv run python tools/storage_test.py emulator-5554
"""

import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APK = ROOT / "app/build/app/outputs/flutter-apk/app-debug.apk"
APP = "com.edrakteam.edrak"
WORDS = [b"readable-words", b"551802", b"mona", b"CREATE TABLE", b"SQLite format 3"]


def main() -> int:
    device = sys.argv[1]
    if not device.startswith("emulator-"):
        # It takes the app off, and with it everything that belongs to it.
        raise SystemExit("only for an emulator")
    name = shutil.which("adb") or str(Path(os.environ["ANDROID_HOME"]) / "platform-tools" / "adb")

    def adb(*words: str) -> bytes:
        done = subprocess.run([name, "-s", device, *words], capture_output=True, timeout=60)
        return done.stdout

    def run() -> int:
        """Starts the app and gives the number of messages it found. Then it is killed."""
        adb("logcat", "-c")
        adb("shell", "am", "start", "-n", f"{APP}/.MainActivity")
        for _ in range(60):
            time.sleep(0.5)
            written = adb("logcat", "-d", "-s", "flutter").decode(errors="replace")
            if found := re.search(r"STORAGE found (\d+) (.*), now", written):
                adb("shell", "am", "force-stop", APP)
                print(f"found {found[1]} {found[2]}")
                return int(found[1])
            if "EXCEPTION" in written:
                raise SystemExit(written)
        raise SystemExit("the app said nothing")

    adb("uninstall", APP)
    adb("install", str(APK))
    ok = run() == 0
    ok &= run() == 1
    ok &= run() == 2

    # flutter_assets is the program itself. In a debug app it holds the text of this test.
    names = [
        one
        for one in adb("shell", "run-as", APP, "find", ".", "-type", "f").decode().split()
        if "/flutter_assets/" not in one
    ]
    copies = {one: adb("exec-out", "run-as", APP, "cat", one) for one in names}
    chats = [one for one in names if "/private/" in one]
    print("files:", *(f"{one} ({len(copies[one])})" for one in chats))
    ok &= any(one.endswith("chats.db") and len(copies[one]) > 4000 for one in chats)
    for one, content in copies.items():
        for word in WORDS:
            if word in content:
                print("READABLE", word, "in", one)
                ok = False
    print(f"searched {len(copies)} files of the app")

    backups = adb("shell", "dumpsys", "package", APP).decode()
    print("may be backed up:", "ALLOW_BACKUP" in backups)
    ok &= "ALLOW_BACKUP" not in backups

    adb("uninstall", APP)
    adb("install", str(APK))
    ok &= run() == 0
    adb("uninstall", APP)
    print("OK" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
