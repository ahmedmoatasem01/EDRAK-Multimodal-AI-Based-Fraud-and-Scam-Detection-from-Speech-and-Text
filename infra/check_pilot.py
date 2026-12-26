"""The questions of check_pilot.sh. It runs in the image of the server, on the network of the machine. It reads along on
that network too (SEC-03), and for that it needs to be root there."""

import asyncio
import http.client
import json
import os
import socket
import ssl
import threading
import time

from websockets.asyncio.client import connect

# The certificates are made here by Caddy itself, and nobody signed them.
TLS = ssl.create_default_context()
TLS.check_hostname = False
TLS.verify_mode = ssl.CERT_NONE


def opened(name: str) -> ssl.SSLSocket:
    # Caddy needs a moment for its first certificates.
    return TLS.wrap_socket(socket.create_connection(("127.0.0.1", 443), timeout=20), server_hostname=name)


def ask(line: http.client.HTTPSConnection, path: str, **headers: str) -> int:
    line.request("GET", path, headers=headers)
    answer = line.getresponse()
    answer.read()
    return answer.status


def web(name: str) -> http.client.HTTPSConnection:
    line = http.client.HTTPSConnection(name)
    line.sock = opened(name)
    return line


def check(what: str, good: bool) -> None:
    print("ok   " if good else "WRONG", what)
    if not good:
        raise SystemExit(1)


async def live(said: str = "x") -> dict:
    async with connect("wss://edrak.localhost/v1/ws", ssl=TLS, host="127.0.0.1") as phone:
        hello = {"type": "hello", "token": said, "device_id": "x", "app_version": "0.1.0", "protocol": 1}
        await phone.send(json.dumps(hello))
        return json.loads(await phone.recv())


check("the server answers over TLS", ask(web("edrak.localhost"), "/v1/health") == 200)
check("its description is not public", ask(web("edrak.localhost"), "/openapi.json") == 404)
check("a live connection reaches the server", asyncio.run(live())["type"] == "error")
check("LiveKit answers over TLS", ask(web("calls.localhost"), "/") == 200)


def listening() -> set[int]:
    """The ports that other machines can reach."""
    found = set()
    for name in ("/proc/net/tcp", "/proc/net/tcp6"):
        with open(name) as rows:
            for row in list(rows)[1:]:
                address, state = row.split()[1], row.split()[3]
                host, port = address.split(":")
                # 0100007F is 127.0.0.1, as this file writes it.
                if state == "0A" and not host.endswith(("0100007F", "01000000")):
                    found.add(int(port, 16))
    return found


class Wire(threading.Thread):
    """Reads every packet of the machine."""

    def __init__(self) -> None:
        super().__init__(daemon=True)
        self._line = socket.socket(socket.AF_PACKET, socket.SOCK_DGRAM, socket.ntohs(3))
        self._line.settimeout(0.2)
        self._goes_on = True
        self._packets: list[tuple[set[int], bytes]] = []
        self.start()

    def run(self) -> None:
        while self._goes_on:
            try:
                packet, where = self._line.recvfrom(65535)
            except TimeoutError:
                continue
            head = (packet[0] & 15) * 4 if packet[0] >> 4 == 4 else 40
            protocol = packet[9] if packet[0] >> 4 == 4 else packet[6]
            if where[1] in (0x0800, 0x86DD) and protocol in (6, 17):
                ports = {int.from_bytes(packet[head : head + 2]), int.from_bytes(packet[head + 2 : head + 4])}
                self._packets.append((ports, packet[head:]))

    def end(self) -> list[tuple[set[int], bytes]]:
        time.sleep(1)
        self._goes_on = False
        self.join()
        return self._packets


def refused_by_old_tls() -> bool:
    old = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    old.check_hostname, old.verify_mode = False, ssl.CERT_NONE
    old.set_ciphers("ALL:@SECLEVEL=0")
    old.minimum_version, old.maximum_version = ssl.TLSVersion.TLSv1, ssl.TLSVersion.TLSv1_1
    try:
        old.wrap_socket(socket.create_connection(("127.0.0.1", 443), timeout=20), server_hostname="edrak.localhost")
    except ssl.SSLError as error:
        # The word of the other side, and not of this one.
        return error.reason == "TLSV1_ALERT_PROTOCOL_VERSION"
    return False


# --- Nobody on the way can read anything (SEC-03, task 8.4) ---
wire = Wire()
PRIVATE = "Horizon Bank asks for the code 482913"
line = web("edrak.localhost")
line.request("POST", "/v1/auth/email/start", json.dumps({"email": PRIVATE}), {"Content-Type": "application/json"})
line.getresponse().read()
asyncio.run(live(PRIVATE))
packets = wire.end()
outside = [data for ports, data in packets if ports & {80, 443}]
inside = [data for ports, data in packets if 8000 in ports]
check("reading along works: behind Caddy, inside the machine, the text is there", PRIVATE.encode() in b"".join(inside))
check("what goes over the network cannot be read", len(outside) > 10 and PRIVATE.encode() not in b"".join(outside))
plain = http.client.HTTPConnection("127.0.0.1", 80, timeout=20)
plain.request("GET", "/v1/health", headers={"Host": "edrak.localhost"})
answer = plain.getresponse()
moved = answer.getheader("Location", "")
check("without TLS nobody gets more than the way to TLS", answer.status == 308 and moved.startswith("https://edrak"))
line = web("edrak.localhost")
line.request("GET", "/v1/health")
answer = line.getresponse()
answer.read()
check(
    "a browser that was here once always takes TLS",
    "max-age=31536000" in answer.getheader("Strict-Transport-Security", ""),
)
check("TLS older than 1.2 is refused", refused_by_old_tls())
check("server, LiveKit and database cannot be reached from outside", not listening() & {8000, 7880, 5432, 2019})

# A STUN question (RFC 8489): 0x0001 asks, 0x0101 is the answer.
relay = opened("turn.localhost")
relay.sendall(bytes.fromhex("000100002112a442") + os.urandom(12))
check("the relay answers on port 443", relay.recv(500)[:2] == b"\x01\x01")

line = web("edrak.localhost")
# Nobody gets around the limit by writing another address into the request.
got = {ask(line, "/v1/config", **{"X-Forwarded-For": f"203.0.113.{i % 250}"}) for i in range(1000)}
check("a made-up address does not help against the limit", got == {200, 429})
