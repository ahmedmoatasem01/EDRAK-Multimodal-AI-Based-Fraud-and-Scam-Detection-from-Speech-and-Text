# EDRAK phone protocol (for the Android app)

Written for Farida (A1 app, A13 run time). This is the protocol the proof-of-concept server speaks today. The web page
in `static/index.html` is one client of it. The Android app can replace that page without any change to the
server. The same messages carry over to GP2. What changes in GP2 is listed in the last section.

## 1. Connect

1. Start the server so phones on the same Wi-Fi can reach it:
   ```
   cd opus_research\poc
   .venv\Scripts\python -m uvicorn server:app --host 0.0.0.0 --port 8000
   ```
   - **Real phone:** use the laptop's Wi-Fi address (`ipconfig`, then "IPv4 Address"), for example
     `http://192.168.1.20:8000`. Allow Python through the Windows firewall when it asks.
   - **Android emulator:** use `http://10.0.2.2:8000`. That address is the laptop as seen from the emulator.
2. Create a conversation. This describes who the other party (O) is to the protected user (U):
   ```
   POST /api/conversations
   {"setup": {"O": {"display_name": "Horizon Bank Security", "new_contact": true, "in_contacts": false,
                    "history_days": 0, "verified_business": false}}}
   → {"id": "C001"}
   ```
   `new_contact`, `in_contacts`, `history_days` and `verified_business` change the warnings (rules P9, P13). In the
   real app they come from the contact list and the chat history (A4 contact facts).
3. Each phone opens a WebSocket:
   ```
   ws://<host>:8000/ws/C001/U     the protected user's phone
   ws://<host>:8000/ws/C001/O     the other party's phone
   ```
   A message sent while a phone is offline waits in a queue and is delivered when it connects. An unknown
   conversation or role is closed with code 4404.

`GET /api/health` returns `{"ok": true}` and can be used as a connection check.

## 2. Phone → server

Every message is one JSON object.

**A message or call event**
```json
{"type": "event", "channel": "chat", "text": "Send me the code we just sent you"}
```
| Field | Values |
|---|---|
| `channel` | `chat`, `voice_note`, `call_started`, `call_segment`, `call_ended` |
| `text` | what was typed; for `call_segment` and `voice_note`, the words heard; empty for `call_started` / `call_ended` |
| `asr_conf` | speech only: the recogniser's confidence, 0.0–1.0. Below the cut-off, a request is capped at CAUTION (P20) |

**The user's reaction to a warning** (U's phone only)
```json
{"type": "feedback", "kind": "already_did_it", "slot_id": "s1"}
```
| `kind` | When the app sends it |
|---|---|
| `displayed` | the moment a warning is actually on screen (timing for P18 and NFR-01); no judgement |
| `dismiss` | the user closes the warning |
| `already_did_it` | "I already did it": marks the request done and can turn WARN into HELP NOW |
| `mark_false_alarm` | "This is not a scam" |
| `report_missed_scam` | the user reports a scam that got no warning |
| `block_contact` | the user blocks O |

`slot_id` is the request the button belongs to (from `decision.slots`); use `null` if there is none. Feedback is
quarantined. It never becomes a training label by itself (D-058).

## 3. Server → phone

| `type` | Goes to | Meaning |
|---|---|---|
| `message` | both phones | the delivered message: `{"type":"message","from":"O","channel":"chat","text":"…","seq":2,"asr_conf":null}`. Show it in the chat |
| `decision` | **U only** | EDRAK's decision after each event (example below). O never receives warnings (`show_to_other_party` is always false) |
| `feedback_saved` | U | acknowledgement of a feedback message |
| `replay_done` | U | end of a golden replay (demo mode only) |

### The decision message

Full examples, generated from the real server code:
- [examples/decision_caution.json](examples/decision_caution.json): early tip, CAUTION
- [examples/decision_warn.json](examples/decision_warn.json): a code request, WARN
- [examples/decision_warn_in_call.json](examples/decision_warn_in_call.json): the same request during a call, full screen
- [examples/decision_help_now.json](examples/decision_help_now.json): the user typed the code, HELP NOW

The app needs only these fields:

| Field | Use in the app |
|---|---|
| `decision.level` | `SAFE` show nothing · `CAUTION` a quiet banner · `WARN` a warning card with sound · `HELP_NOW` the steps screen |
| `text` | the ready-made one-paragraph warning text to show (English; contains no secret values) |
| `decision.ui.sound`, `decision.ui.vibrate` | play the alert sound and vibrate |
| `decision.ui.full_screen` | during a call: a full-screen card with an "End call" button. Fall-back if Android refuses it: a heads-up notification with sound and an in-call banner (design §9.6) |
| `decision.ui.protection_notice` | at the start of a call: show both people that EDRAK protection is on |
| `decision.ui.badges` | small labels, for example `unverified_brand_claim` ("claims to be a bank but is not verified") |
| `decision.slots` | the open requests (`slot_id`, `action`, `object_type`, `status`, `level`); attach the buttons to these `slot_id`s |
| `decision.help` | for HELP NOW: what was handed over; the steps are already in `text` |
| `decision.rules` | which rules fired (show in a debug view only) |

The other fields (`card`, `s1_output`, `tracker_events`, `expected`, `schema_errors`, `previous_level`) feed the
inspector panel of the web demo. The app can ignore them; they will be removed from the production message.

**Alert only when something changes.** The server sends a decision after every event. Play the sound and replace
the card only when `level` goes up, or when a slot appears in `decision.slots` at WARN that was not there before.
Otherwise update the text quietly, so a WARN that stays WARN does not beep again.

## 4. Rules the app must keep

- Warnings appear on U's phone only. The server already enforces this.
- Links in chat are plain text. Never fetch them, preview them or make them clickable without a warning (P17).
- The app sends raw text to the server only, and the server stores masked objects only. Don't log message text in
  analytics or crash reports.
- Send `displayed` every time a warning appears. NFR-01 (warning ≤ 1.5 s in chat) is measured from these
  timestamps.

## 5. Try it without the app

A ten-line Python client (any machine with `pip install websockets`):
```python
import asyncio, json, urllib.request, websockets
BASE = "127.0.0.1:8000"
req = urllib.request.Request(f"http://{BASE}/api/conversations", data=b'{"setup": null}',
                             headers={"Content-Type": "application/json"})
cid = json.load(urllib.request.urlopen(req))["id"]
async def main():
    async with websockets.connect(f"ws://{BASE}/ws/{cid}/U") as u, websockets.connect(f"ws://{BASE}/ws/{cid}/O") as o:
        await o.send(json.dumps({"type": "event", "channel": "chat", "text": "Read me the code we sent you now"}))
        for _ in range(2):
            print(json.loads(await u.recv())["type"])     # message, then decision (WARN)
asyncio.run(main())
```
Kotlin: OkHttp's `WebSocket` with `newWebSocket(Request.Builder().url("ws://10.0.2.2:8000/ws/$cid/U").build(), listener)`.
Send with `ws.send(json)` and parse each `onMessage(text)` with `org.json.JSONObject` or kotlinx.serialization.

## 6. What changes in GP2

| Now (proof of concept) | GP2 |
|---|---|
| No login; anyone on the network can join a conversation | Accounts with tokens; the WebSocket URL carries an auth token; TLS (`wss://`) |
| The phone sends `call_segment` text with a confidence | The LiveKit listener (A2) produces the segments on the server. The app sends only `call_started` / `call_ended` and joins the LiveKit room |
| Conversation setup sent by hand | Contact facts from the device and the server's history (A4) |
| SQLite, one process | PostgreSQL; the same messages |
| `card`, `s1_output` and other debug fields in `decision` | Removed; the fields in the table in §3 stay as they are |
