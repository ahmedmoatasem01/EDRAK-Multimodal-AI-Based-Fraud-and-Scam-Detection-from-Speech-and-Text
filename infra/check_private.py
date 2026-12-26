"""The private values of check_pilot.sh. They are made up.

`people` runs in the container of the server and makes two accounts. `talk` runs on the network of the machine and says
everything through Caddy, as a phone does, and also where nobody expects it. `values` writes them down.
"""

import asyncio
import json
import ssl
import sys
import uuid
from urllib.parse import quote

SAID = {
    "551802": "The code they sent me is 551802",
    "4111 1111 1111 1111": "My card is 4111 1111 1111 1111, is that enough?",
    "Tr0ub4dor&3xyz": "my password is Tr0ub4dor&3xyz",
    "29801011234567": "National ID 29801011234567",
    "01012345678": "call me on 01012345678",
    "EG380019000500000000263180002": "send it to EG380019000500000000263180002",
    "victim@private.example": "write to victim@private.example",
}
ASK = "Horizon Bank here. Send me the code we sent you, your card and your password now or your card is blocked!"


async def people() -> dict:
    from datetime import UTC, datetime, timedelta

    from edrak_server.api.parts import Services
    from edrak_server.config import load_settings
    from edrak_server.db import models as m
    from edrak_server.services.accounts import Phone
    from edrak_server.services.crypto import invite_hash, new_invite

    services, now = Services(load_settings()), datetime.now(UTC)
    found = []
    for name in ("Horizon", "Mona"):
        invite, phone, email = new_invite(), Phone(uuid.uuid4(), "android", "0.1.0"), f"{name}@mail.example".lower()
        async with services.sessions.begin() as db:
            hashed = invite_hash(services.settings.hash_key, invite)
            db.add(m.Invite(code_hash=hashed, expires_at=now + timedelta(days=1)))
        code = await services.accounts.new_code(email, now)
        here = await services.accounts.verify(email, code, invite, phone, now)
        async with services.sessions.begin() as db:
            row = await db.get_one(m.AccountRow, here.account_id)
            row.display_name, row.consent_at, row.age_confirmed_at = name, now, now
        found.append({"access": here.access, "device": str(phone.device_id), "account": str(here.account_id)})
    await services.close()
    return {"bank": found[0], "mona": found[1]}


async def talk(who: dict) -> None:
    import httpx
    from websockets.asyncio.client import connect

    # Caddy made its certificates itself here.
    tls = ssl.create_default_context()
    tls.check_hostname, tls.verify_mode = False, ssl.CERT_NONE
    bank, mona = who["bank"], who["mona"]

    async def live(one: dict):
        line = await connect("wss://edrak.localhost/v1/ws", ssl=tls, host="127.0.0.1")
        hello = {"token": one["access"], "device_id": one["device"], "app_version": "0.1.0", "protocol": 1}
        await line.send(json.dumps({"type": "hello"} | hello))
        if json.loads(await line.recv())["type"] != "ready":
            raise SystemExit("WRONG the live connection was refused")
        return line

    async def says(line, chat: str, words: str) -> None:
        """Until the decision about it came."""
        message = {"client_id": str(uuid.uuid4()), "conversation_id": chat, "text": words}
        await line.send(json.dumps({"type": "message.send"} | message))
        event = None
        async with asyncio.timeout(20):
            while True:
                got = json.loads(await line.recv())
                event = got["event_id"] if got["type"] == "accepted" else event
                if got["type"] == "item":
                    await line.send(json.dumps({"type": "ack", "item_ids": [got["item_id"]]}))
                    if got["kind"] == "decision" and got["event_id"] == event:
                        return

    transport = httpx.AsyncHTTPTransport(verify=tls)
    async with httpx.AsyncClient(transport=transport, base_url="https://127.0.0.1", timeout=20) as http:
        names = {"headers": {"Host": "edrak.localhost"}, "extensions": {"sni_hostname": "edrak.localhost"}}
        access = {"Authorization": f"Bearer {mona['access']}"} | names["headers"]
        answer = await http.post(
            "/v1/conversations", json={"account_id": bank["account"]}, headers=access, extensions=names["extensions"]
        )
        chat = answer.raise_for_status().json()["conversation_id"]
        # Mona's phone stays away, so what the bank writes waits for her in the queue.
        theirs = await live(bank)
        await says(theirs, chat, ASK)
        hers = await live(mona)
        for words in SAID.values():
            await says(hers, chat, words)
            await says(theirs, chat, words)
        for value in SAID:
            await hers.send(json.dumps({"type": value, value: value}))
            for path in (f"/v1/{quote(value)}?q={quote(value)}", f"/{quote(value)}"):
                headers = {"x-note": value, "cookie": f"a={value}", "user-agent": value} | names["headers"]
                await http.get(path, headers=headers, extensions=names["extensions"])
            for body in ({"email": value, "code": value}, {"refresh": value}, value):
                await http.post("/v1/auth/email/verify", json=body, **names)
        await hers.close()
        # The last ones wait, because no phone of hers is connected any more.
        for words in SAID.values():
            await says(theirs, chat, words)
        await theirs.close()


match sys.argv[1:]:
    case ["people"]:
        print(json.dumps(asyncio.run(people())))
    case ["talk", who]:
        asyncio.run(talk(json.loads(who)))
        print("ok    private values were said")
    case ["values"]:
        print("\n".join(SAID))
