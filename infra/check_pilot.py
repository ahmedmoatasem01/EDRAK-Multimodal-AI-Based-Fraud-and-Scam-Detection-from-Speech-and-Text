"""The questions of check_pilot.sh. It runs in the image of the server, on the network of the machine."""

import asyncio
import http.client
import json
import os
import socket
import ssl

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


async def live() -> dict:
    async with connect("wss://edrak.localhost/v1/ws", ssl=TLS, host="127.0.0.1") as phone:
        hello = {"type": "hello", "token": "x", "device_id": "x", "app_version": "0.1.0", "protocol": 1}
        await phone.send(json.dumps(hello))
        return json.loads(await phone.recv())


check("the server answers over TLS", ask(web("edrak.localhost"), "/v1/health") == 200)
check("its description is not public", ask(web("edrak.localhost"), "/openapi.json") == 404)
check("a live connection reaches the server", asyncio.run(live())["type"] == "error")
check("LiveKit answers over TLS", ask(web("calls.localhost"), "/") == 200)

# A STUN question (RFC 8489): 0x0001 asks, 0x0101 is the answer.
relay = opened("turn.localhost")
relay.sendall(bytes.fromhex("000100002112a442") + os.urandom(12))
check("the relay answers on port 443", relay.recv(500)[:2] == b"\x01\x01")

line = web("edrak.localhost")
# Nobody gets around the limit by writing another address into the request.
got = {ask(line, "/v1/config", **{"X-Forwarded-For": f"203.0.113.{i % 250}"}) for i in range(400)}
check("a made-up address does not help against the limit", got == {200, 429})
