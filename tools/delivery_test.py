"""Task 5.4: the app is killed again and again while messages come in, and loses none and shows none twice.

On an Android emulator, with `app/integration_test/delivery_test.dart` built as a debug app, and with the server running
(README):

    uv run python tools/delivery_test.py emulator-5554 SECOND_INVITE
"""

import json
import random
import re
import sys
import threading
import time
import uuid

from other_phone import APP, SERVER, Person, Phone
from websockets.sync.client import connect

KILLS = 8
MESSAGES = 800


class _Phone(Phone):
    def has(self) -> tuple[int, int, bool]:
        """How many messages there are, how many different ones, and whether they are in order."""
        found = re.findall(r"DELIVERY has (\d+) different (\d+) in order (\w+)", self.said())
        return (int(found[-1][0]), int(found[-1][1]), found[-1][2] == "true") if found else (0, 0, True)


class _Mona(Person):
    def write(self, chat: str, first: int, last: int, pause: float) -> None:
        with connect(f"ws://{SERVER}/v1/ws") as line:
            line.send(json.dumps(self.hello))
            line.recv(10)
            for number in range(first, last + 1):
                message = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "text": f"number {number}"}
                line.send(json.dumps({"type": "message.send"} | message))
                answer = json.loads(line.recv(20))
                if (answer["type"], answer.get("seq")) != ("accepted", number):
                    raise SystemExit(f"message {number}: {answer}")
                time.sleep(pause)


def main() -> int:
    device, invite = sys.argv[1:3]
    phone, chance = _Phone(device), random.Random(54)  # noqa: S311
    phone.install()
    phone.start()
    email = phone.wait_for(r"DELIVERY account (\S+)", 40)[1]
    mona = _Mona("Mona", invite)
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
