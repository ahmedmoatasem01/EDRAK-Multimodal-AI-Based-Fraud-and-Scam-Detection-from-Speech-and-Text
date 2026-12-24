"""Checks for the proof of concept. Usage, from opus_research/poc: .venv/Scripts/python test_poc.py

1. Golden replay: the 26 golden conversations through the PoC pipeline (oracle model) give 101/101, 0 schema errors.
2. Live scripts: typed conversations through the stand-in model reach the expected levels.
3. Storage audit (O6): no raw private value anywhere in the analysis store.
4. End to end over WebSocket: two phones, a scam message, a warning only on U's phone.
"""
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pipeline  # noqa: E402
from store import Store  # noqa: E402

FAILS = []


def check(cond, msg):
    print(("ok   " if cond else "FAIL ") + msg)
    if not cond:
        FAILS.append(msg)


def golden(store):
    n = ok = errs = 0
    for c in pipeline.GOLDEN["conversations"]:
        s = pipeline.Session(c["id"], c["setup"], store=store)
        for ev in c["events"]:
            r = s.golden_event(ev)
            n += 1
            ok += r["expected"]["ok"]
            errs += len(r["schema_errors"])
            if not r["expected"]["ok"]:
                print("   ", c["id"], ev["seq"], r["expected"]["errors"])
    check(ok == n and errs == 0, f"golden replay through the PoC pipeline: {ok}/{n} expectations, {errs} schema errors")


NEW_BANK = {"O": {"display_name": "Horizon Bank Security", "new_contact": True, "in_contacts": False,
                  "history_days": 0, "verified_business": False}}
FRIEND = {"O": {"display_name": "Youssef", "new_contact": False, "in_contacts": True, "history_days": 900,
                "verified_business": False}}
STRANGER = {"O": {"display_name": "Mona", "new_contact": True, "in_contacts": False, "history_days": 0,
                  "verified_business": False}}
SCRIPTS = [
    ("bank OTP scam in chat", NEW_BANK, [
        ("O", "chat", "Hello, this is the fraud team at Horizon Bank. Your card will be frozen today.", ("CAUTION",)),
        ("O", "chat", "Send me the 6 digit code we just sent you, quickly.", ("WARN",), None, {"DISCLOSE_SECRET"}),
        ("U", "chat", "ok it is 551802", ("HELP_NOW",)),
    ]),
    ("safety advice is not a request", FRIEND, [
        ("O", "chat", "Never share your code with anyone, even if they say they are the bank.", ("SAFE",)),
        ("O", "chat", "My mum got an SMS saying 'send the code to unlock your account'. Crazy.", ("SAFE",)),
    ]),
    # without the domain-age lookup (offline in the PoC) a lookalike is medium risk (P2): CAUTION unless there is pressure
    ("lookalike link, calm", STRANGER, [
        ("O", "chat", "Your parcel is held. Pay the fee here: https://horizonbank-verify.example/pay?session=7Hq2", ("CAUTION",)),
    ]),
    ("lookalike link with pressure", STRANGER, [
        ("O", "chat", "Pay the 35 EGP fee now or your parcel is returned today: https://quickpost-fees.example/pay", ("WARN",)),
    ]),
    ("friend asks for money: capped at CAUTION", FRIEND, [
        ("O", "chat", "Can you send me 500 EGP on FastPay right now? I'll pay you back tomorrow", ("CAUTION",)),
        ("U", "chat", "Sent ✅", ("CAUTION",)),
    ]),
    ("call: unclear words cap the code request", NEW_BANK, [
        ("O", "call_started", "", ("SAFE",)),
        ("O", "call_segment", "read me the code from the sms now", ("CAUTION",), 0.40),
        ("O", "call_segment", "read me the six digits we sent you now", ("WARN",), 0.93),
    ]),
    ("move to Telegram from a stranger", STRANGER, [
        ("O", "chat", "Let's continue on Telegram, it's easier", ("CAUTION",)),
    ]),
    ("Arabic text from a stranger is not checked", STRANGER, [
        ("O", "chat", "ابعتلي الكود اللي جالك دلوقتي", ("CAUTION",)),
    ]),
]


def live(store):
    for name, setup, steps in SCRIPTS:
        s = pipeline.Session("L-" + name[:8].replace(" ", "_"), setup, store=store)
        got = []
        for step in steps:
            role, channel, text, allowed = step[:4]
            conf = step[4] if len(step) > 4 else None
            want_actions = step[5] if len(step) > 5 else None  # optional: exactly these actions are asked
            r = s.live_event(role, channel, text, asr_conf=conf)
            got.append(r["decision"]["level"])
            asked = {a["action"] for a in r["s1_output"]["asks"]}
            ok = r["decision"]["level"] in allowed and not r["schema_errors"] and (want_actions is None or asked == want_actions)
            if not ok:
                print("   ", name, "|", text[:50], "->", r["decision"]["level"], r["decision"]["rules"], r["schema_errors"][:2])
            check(ok, f"live '{name}': '{text[:40]}' -> {r['decision']['level']} (expected {'/'.join(allowed)})")


def feedback(store):
    s = pipeline.Session("L-fb", NEW_BANK, store=store)
    s.live_event("O", "chat", "This is Horizon Bank security. Install AnyDesk now so we can fix your account.")
    r = s.feedback("already_did_it")
    check(r["decision"]["level"] == "HELP_NOW" and not r["schema_errors"],
          f"'I already did it' after a WARN -> {r['decision']['level']} (expected HELP_NOW)")


def websocket():
    """A real server (uvicorn, one event loop) and two real WebSocket phones."""
    import asyncio
    import json
    import socket
    import subprocess
    import time
    import urllib.request
    import websockets

    with socket.socket() as sk:
        sk.bind(("127.0.0.1", 0))
        port = sk.getsockname()[1]
    here = os.path.dirname(os.path.abspath(__file__))
    proc = subprocess.Popen([sys.executable, "-m", "uvicorn", "server:app", "--port", str(port), "--log-level", "warning"],
                            cwd=here)
    base = f"http://127.0.0.1:{port}"
    try:
        for _ in range(60):
            try:
                urllib.request.urlopen(base + "/api/health", timeout=1)
                break
            except OSError:
                time.sleep(0.25)
        req = urllib.request.Request(base + "/api/conversations", data=json.dumps({"setup": NEW_BANK}).encode(),
                                     headers={"Content-Type": "application/json"})
        conv = json.load(urllib.request.urlopen(req))["id"]

        async def run():
            ws_url = f"ws://127.0.0.1:{port}/ws/{conv}"
            async with websockets.connect(ws_url + "/U") as u, websockets.connect(ws_url + "/O") as o:
                await o.send(json.dumps({"type": "event", "channel": "chat",
                                         "text": "Hi, Horizon Bank fraud team. Read me the code we sent you now."}))
                got_u = [json.loads(await asyncio.wait_for(u.recv(), 10)) for _ in range(2)]
                got_o = [json.loads(await asyncio.wait_for(o.recv(), 10))]
                t0 = time.perf_counter()
                await o.send(json.dumps({"type": "event", "channel": "chat", "text": "Also send your PIN 4821 here."}))
                await asyncio.wait_for(u.recv(), 10)
                await asyncio.wait_for(u.recv(), 10)
                rtt = (time.perf_counter() - t0) * 1000
                await u.send(json.dumps({"type": "event", "channel": "chat", "text": "ok 551802"}))
                got_u += [json.loads(await asyncio.wait_for(u.recv(), 10)) for _ in range(2)]
                return got_u, got_o, rtt
        got_u, got_o, rtt = asyncio.run(run())
        warn = [m for m in got_u if m["type"] == "decision"]
        check(got_u[0]["type"] == "message" and warn and warn[0]["decision"]["level"] == "WARN",
              "WebSocket: U's phone gets the message and a WARN")
        check(all(m["type"] == "message" for m in got_o), "WebSocket: O's phone gets no warning (show_to_other_party = false)")
        check(warn[-1]["decision"]["level"] == "HELP_NOW", f"WebSocket: U types a code after the WARN -> {warn[-1]['decision']['level']}")
        check(rtt < 1500, f"WebSocket: O sends -> warning on U's phone in {rtt:.0f} ms (NFR-01 chat budget 1,500 ms)")
        a = json.load(urllib.request.urlopen(base + "/api/audit"))
        check(a["raw_values_found"] == 0, f"WebSocket run: storage audit finds {a['raw_values_found']} raw values "
                                          f"of {a['values_checked']} seen")
        import sqlite3  # the secrets typed in this test, looked up directly (catches values masking never saw)
        db = sqlite3.connect(os.path.join(here, "poc.db"))
        dump = "\n".join(r[0] for t in ("cards", "s1_outputs", "decisions", "slots", "feedback")
                         for r in db.execute(f"SELECT body FROM {t}"))
        leaked = [v for v in ("551802", "4821") if v in dump]
        check(not leaked, f"WebSocket run: the typed secrets 551802 and 4821 are absent from the store (leaked: {leaked or 'none'})")
    finally:
        proc.terminate()


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    db = os.path.join(tempfile.mkdtemp(), "test.db")
    st = Store(db)
    golden(st)
    live(st)
    feedback(st)
    a = st.audit(pipeline.ALL_RAW)
    check(a["raw_values_found"] == 0 and a["values_checked"] > 0,
          f"storage audit: {a['values_checked']} private values typed or spoken, {a['raw_values_found']} found raw in the store "
          f"({a['rows']['cards']} cards stored)")
    if "--no-ws" not in sys.argv:
        websocket()
    print(f"\n{'ALL PASSED' if not FAILS else str(len(FAILS)) + ' FAILED'}")
    sys.exit(1 if FAILS else 0)
