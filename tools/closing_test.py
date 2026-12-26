"""Tasks 8.2 and 8.5: what the team does with a reported account reaches the phone.

`app/integration_test/closing_test.dart` runs in the app and says what the team shall do, in lines that start with "DO".
This program starts the server and does it. README, "The app with the real server", says how to build the app first.

    uv run python tools/closing_test.py emulator-5554
"""

import re
import subprocess
import sys
import threading
import time

from break_test import APK, ROOT, Server, _tool

MOST_S = 200


def team(*command: str) -> str:
    line = [sys.executable, "-m", "edrak_server.cli", "--member", "Tester", *command]
    done = subprocess.run(line, cwd=ROOT, capture_output=True, encoding="utf-8", timeout=60)
    if done.returncode:
        raise SystemExit(f"{command[0]}: {done.stdout}{done.stderr}")
    return done.stdout


def main() -> int:
    device = sys.argv[1]
    if not device.startswith("emulator-"):
        raise SystemExit("only for an emulator")
    adb, flutter = _tool("adb"), _tool("flutter")
    server = Server()

    def do(what: str) -> None:
        command, _, account = what.rpartition(" ")
        if command == "reports":
            mine = [one for one in team("reports").split("\n\n") if account in one]
            print(mine[0] if mine else "NOT IN THE LIST")
        elif command == "picture":
            picture = subprocess.run(
                [adb, "-s", device, "exec-out", "screencap", "-p"], capture_output=True, timeout=30
            )
            (ROOT / f"app/build/closing_{account}.png").write_bytes(picture.stdout)
        elif command == "look for":
            print(team("show", account).splitlines()[2])
        else:
            team(command, account)

    server.start()
    command = [flutter, "drive", "--no-pub", "-d", device, f"--use-application-binary={APK}"]
    command += ["--driver=integration_test/speed_driver.dart", "--target=integration_test/closing_test.dart"]
    test = subprocess.Popen(
        command, cwd=ROOT / "app", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", errors="replace"
    )
    clock = threading.Timer(MOST_S, test.kill)
    everything = (ROOT / "app/build/closing.txt").open("w", encoding="utf-8")
    clock.start()
    started = time.monotonic()
    try:
        for line in test.stdout:
            everything.write(line)
            if found := re.search(r"(DO|AFTER) (.+)|(All tests passed|EXCEPTION|Expected:|Actual:).*", line):
                print(f"{time.monotonic() - started:6.1f} s  {found[0].strip()}", flush=True)
                if found[1] == "DO":
                    do(found[2].strip())
        return test.wait()
    finally:
        clock.cancel()
        test.kill()
        server.stop()
        everything.close()


if __name__ == "__main__":
    raise SystemExit(main())
