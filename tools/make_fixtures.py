"""Makes the example messages in contracts/fixtures/ from the golden set (task 1.7).

People, texts, times and decisions come from the golden conversations: the copied reference rules decide, and their
`render` writes the text. Only what the golden set does not hold is added here: ids, tokens and addresses, all invented.

Usage, from anywhere:  uv run python tools/make_fixtures.py          writes the files
                       uv run python tools/make_fixtures.py --check  only compares them
"""

import json
import sys
import uuid
from datetime import UTC, datetime
from pathlib import Path

from edrak_ai.registry import Slots
from edrak_server.engine.reference import edrak_floor as floor

ROOT = Path(__file__).resolve().parent.parent
FIXTURES = ROOT / "contracts/fixtures"
FOLDERS = ("phone", "rest", "listener")  # poc/ holds copies and is left alone
GOLDEN = json.loads((ROOT / "contracts/golden/EDRAK_golden_v0.json").read_text(encoding="utf-8"))
CONVERSATIONS = {c["id"]: c for c in GOLDEN["conversations"]}
START = datetime(2026, 12, 4, 18, tzinfo=UTC).timestamp()


def uid(name: str) -> str:
    """The same name always gives the same id."""
    return str(uuid.uuid5(uuid.NAMESPACE_URL, f"https://edrak.example/fixtures/{name}"))


def at(seconds: float) -> float:
    return START + seconds


def event(conversation: str, seq: int) -> dict:
    return next(e for e in CONVERSATIONS[conversation]["events"] if e["seq"] == seq)


def event_id(conversation: str, seq: int) -> str:
    return uid(f"{conversation}-e{seq:02d}")


def account(conversation: str, role: str) -> str:
    return uid("U") if role == "U" else uid(f"{conversation}-O")


def utf16(text: str) -> int:
    return len(text.encode("utf-16-le")) // 2


def place(text: str, part: str) -> dict:
    """Where `part` stands in `text`, counted as Dart counts."""
    start = utf16(text[: text.index(part)])
    return {"start": start, "end": start + utf16(part)}


def decisions(conversation: str) -> dict[int, tuple[dict, dict]]:
    """Card and decision of every event, as in `main` of the reference."""
    conv = CONVERSATIONS[conversation]
    brands = floor.parse_brands(GOLDEN["conventions"])
    registry, tracker, policy = {}, floor.Tracker(), floor.Policy()
    last_text, out = {"U": "", "O": ""}, {}
    for ev in conv["events"]:
        other = "U" if ev["from"] == "O" else "O"
        cue = floor.cue_context(last_text[other], tracker, ev["from"])
        card, _ = floor.build_card(conv, ev, brands, cue, f"{conversation}-{ev['seq']:02d}", 0)
        if ev.get("text"):
            last_text[ev["from"]] = ev["text"]
        read, refs = floor.oracle_s1(card, ev, registry)
        decision, _ = policy.decide(card, read, tracker, tracker.step(card, read, refs))
        out[ev["seq"]] = (card, json.loads(json.dumps(decision)))
    return out


def decision_body(conversation: str, seq: int, marked: tuple[str, ...] = (), voice: dict | None = None) -> dict:
    ev = event(conversation, seq)
    card, decision = decisions(conversation)[seq]
    this = event_id(conversation, seq)
    links = [
        {
            "event_id": this,
            **place(ev["text"], ev["world"]["url"]),
            "site": link["registered_domain"],
            "risk": link["risk"],
        }
        for link in card["links"]
    ]
    marks = [{"event_id": this, **place(ev["text"], part)} for part in marked]
    body = {
        "conversation_id": uid(conversation),
        "event_id": this,
        "card_id": decision["card_id"],
        "revision": decision["revision"],
        "decision_seq": seq,
        "decided_at": at(card["available_at"]),
        "level": decision["level"],
        "checked": decision["checked"],
        "reason": decision["reason"],
        "help": decision["help"],
        "ui": decision["ui"],
        "slots": decision["slots"],
        "text": floor.render(decision),
        "links": links,
        "marks": marks,
    }
    if voice:
        body |= {"note_id": uid(f"{conversation}-n{seq:02d}"), "part": 1, "marks": [{"event_id": this, **voice}]}
    return body


def by_time(conversation: str, seq: int) -> dict:
    """HELP NOW ends after 48 hours (rule L5): the next revision of the last card, without sound and without places."""
    body = decision_body(conversation, seq)
    for key in ("checked", "links", "marks"):
        del body[key]
    body["revision"] += 1
    body["decision_seq"] += 1
    body["decided_at"] = at(event(conversation, 3)["t_s"] + 48 * 3600)
    body["level"] = "SAFE"
    body["reason"] = body["help"] = None
    body["text"] = ""
    body["ui"] |= {"sound": False, "vibrate": False}
    body["slots"] = []
    return body


def item(kind: str, name: str, body: dict) -> dict:
    return {"type": "item", "kind": kind, "item_id": uid(f"item-{name}"), **body}


def message(conversation: str, seq: int) -> dict:
    ev = event(conversation, seq)
    body = {
        "event_id": event_id(conversation, seq),
        "conversation_id": uid(conversation),
        "seq": seq,
        "from": account(conversation, ev["from"]),
        "channel": ev["channel"],
        "sent_at": at(ev["t_s"]),
    }
    if ev["channel"] == "voice_note":
        body["note"] = {"note_id": uid(f"{conversation}-n{seq:02d}"), "duration_s": float(ev["duration_s"])}
    else:
        body["text"] = ev["text"]
    return item("message", f"{conversation}-{seq}", body)


def profile(consent: str | None = "2026-12") -> dict:
    return {
        "account_id": uid("U"),
        "display_name": "Nour Hassan",
        "verified_business": False,
        "status": "active",
        "consent_version": consent,
    }


def contact(conversation: str, saved_name: str | None) -> dict:
    other = CONVERSATIONS[conversation]["setup"]["O"]
    brands = floor.parse_brands(GOLDEN["conventions"])
    official = [b["domain"] for b in brands.values() if b["key"] in other["display_name"].lower()]
    return {
        "account_id": account(conversation, "O"),
        "display_name": other["display_name"],
        "saved_name": saved_name,
        "verified_business": other["verified_business"],
        "official_domains": official if other["verified_business"] else [],
        "blocked": False,
        "conversation_id": uid(conversation),
    }


def phone() -> dict[str, dict]:
    call = uid("G02-call")
    return {
        # Phone to server
        "hello": {
            "type": "hello",
            "token": "example-access-token",
            "device_id": uid("device-U"),
            "app_version": "0.1.0",
            "protocol": 1,
        },
        "message.send": {
            "type": "message.send",
            "client_id": uid("G01-c04"),
            "conversation_id": uid("G01"),
            "text": event("G01", 4)["text"],
        },
        "ack": {"type": "ack", "item_ids": [uid("item-G01-3"), uid("item-decision-G01-3")]},
        "read": {"type": "read", "conversation_id": uid("G01"), "up_to_seq": 3},
        "typing": {"type": "typing", "conversation_id": uid("G01"), "on": True},
        "feedback": {
            "type": "feedback",
            "client_id": uid("feedback-G06"),
            "card_id": "G06-01",
            "revision": 0,
            "slot_id": "s1",
            "kind": "already_did_it",
            "at": at(181),
        },
        "ping": {"type": "ping"},
        # Server to phone
        "ready": {"type": "ready", "account_id": uid("U"), "server_time": at(0)},
        "accepted": {
            "type": "accepted",
            "client_id": uid("G01-c04"),
            "event_id": event_id("G01", 4),
            "seq": 4,
            "at": at(90.05),
        },
        "rejected": {"type": "rejected", "client_id": uid("G01-c04"), "code": "slow_down"},
        "item.message": message("G01", 3),
        "item.message.emoji": message("G04", 3),
        "item.message.voice_note": message("G15", 3),
        "item.decision.safe": item("decision", "decision-G04-3", decision_body("G04", 3)),
        "item.decision.caution": item("decision", "decision-G01-1", decision_body("G01", 1)),
        # The amount stands after an emoji, which is one letter in Python and two units in Dart.
        "item.decision.caution_emoji": item("decision", "decision-G18-1", decision_body("G18", 1, ("3,000 EGP",))),
        "item.decision.warn": item("decision", "decision-G01-3", decision_body("G01", 3, ("6-digit code",))),
        "item.decision.warn_link": item("decision", "decision-G06-1", decision_body("G06", 1, ("national ID",))),
        "item.decision.warn_in_call": item("decision", "decision-G02-7", decision_body("G02", 7)),
        "item.decision.warn_voice_note": item(
            "decision", "decision-G15-3", decision_body("G15", 3, voice={"from_s": 1.8, "to_s": 3.6})
        ),
        "item.decision.help_now": item("decision", "decision-G06-3", decision_body("G06", 3)),
        "item.decision.not_checked": item("decision", "decision-G07-1", decision_body("G07", 1)),
        "item.decision.by_time": item("decision", "decision-G06-time", by_time("G06", 4)),
        "item.call": item(
            "call",
            "G02-call",
            {
                "call_id": call,
                "conversation_id": uid("G02"),
                "from": account("G02", "O"),
                "started_at": at(0),
                "duration_s": float(event("G02", 11)["t_s"]),
                "end_reason": "hung_up",
                "warned": True,
            },
        ),
        "item.contact.gone": item("contact.gone", "gone", {"account_id": account("G06", "O")}),
        "status": {"type": "status", "conversation_id": uid("G01"), "delivered_up_to": 4, "read_up_to": 2},
        "call": {
            "type": "call",
            "call_id": call,
            "conversation_id": uid("G02"),
            "state": "connected",
            "checked": True,
        },
        "call.ended": {
            "type": "call",
            "call_id": call,
            "conversation_id": uid("G02"),
            "state": "ended",
            "checked": False,
            "end_reason": "hung_up",
        },
        "feedback.saved": {"type": "feedback.saved", "client_id": uid("feedback-G06")},
        "parts": {
            "type": "parts",
            "parts": {"chats": "basic", "links": "basic", "voice_notes": "off", "calls": "off"},
        },
        "signed_out": {"type": "signed_out", "why": "other_phone"},
        "pong": {"type": "pong"},
        "error": {"type": "error", "error": {"code": "bad_request", "retry_after_s": 0}},
    }


def rest() -> dict[str, dict]:
    def call(method: str, path: str, request: object = None, answer: object = None) -> dict:
        return {"method": method, "path": f"/v1{path}", "request": request, "answer": answer}

    tokens = {"access": "example-access-token", "refresh": "example-refresh-token"}
    device = {"device_id": uid("device-U"), "platform": "android", "app_version": "0.1.0"}
    signed_in = {**tokens, "account_id": uid("U"), "is_new": True}
    conversation = {
        "conversation_id": uid("G01"),
        "account_id": account("G01", "O"),
        "delivered_up_to": 4,
        "read_up_to": 2,
    }
    bank, friend = contact("G01", None), contact("G04", "Mona")
    note = event("G15", 3)
    codes = {"code_wrong": 0, "code_expired": 0, "too_many_tries": 600, "invite_needed": 0, "invite_wrong": 0}
    return {
        "auth.email.start": call("POST", "/auth/email/start", {"email": "nour@mail.example"}),
        "auth.email.verify": call(
            "POST",
            "/auth/email/verify",
            {"email": "nour@mail.example", "code": "135790", "invite": "EXAMPLE-INVITE", "device": device},
            signed_in,
        ),
        "auth.google": call(
            "POST", "/auth/google", {"id_token": "example-id-token", "device": device}, {**signed_in, "is_new": False}
        ),
        "auth.refresh": call("POST", "/auth/refresh", {"refresh": tokens["refresh"]}, tokens),
        "auth.logout": call("POST", "/auth/logout", {"refresh": tokens["refresh"]}),
        "me.get": call("GET", "/me", None, profile()),
        "me.patch": call("PATCH", "/me", {"display_name": "Nour Hassan"}, profile()),
        "me.delete": call("DELETE", "/me", None, {"status": "deleting"}),
        "me.consent": call("POST", "/me/consent", {"version": "2026-12", "age_ok": True, "accepted": True}, profile()),
        "me.device": call(
            "PUT",
            "/me/device",
            {"push_token": "example-push-token", "voip_token": None, "full_screen_ok": True},
        ),
        "contacts.list": call("GET", "/contacts", None, [bank, contact("G03", "My bank"), friend]),
        "contacts.find": call(
            "POST",
            "/contacts/find",
            {"email": "friend@mail.example"},
            {key: friend[key] for key in ("account_id", "display_name", "verified_business")},
        ),
        "contacts.add": call(
            "POST", "/contacts", {"account_id": friend["account_id"], "saved_name": friend["saved_name"]}, friend
        ),
        "contacts.change": call("PATCH", "/contacts/{account_id}", {"saved_name": friend["saved_name"]}, friend),
        "contacts.remove": call("DELETE", "/contacts/{account_id}", None, {**friend, "saved_name": None}),
        "blocks.add": call("PUT", "/blocks/{account_id}", {"card_id": "G01-03", "revision": 0}),
        "blocks.remove": call("DELETE", "/blocks/{account_id}"),
        "conversations.list": call("GET", "/conversations", None, [conversation]),
        "conversations.open": call("POST", "/conversations", {"account_id": account("G01", "O")}, conversation),
        "conversations.protection": call(
            "GET",
            "/conversations/{conversation_id}/protection",
            None,
            decision_body("G01", 3, ("6-digit code",)),
        ),
        "notes.send": call(
            "POST",
            "/notes",
            {
                "client_id": uid("G15-c03"),
                "conversation_id": uid("G15"),
                "duration_s": float(note["duration_s"]),
                "sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
            },
            {"event_id": event_id("G15", 3), "seq": 3, "note_id": uid("G15-n03")},
        ),
        "notes.audio": call("GET", "/notes/{note_id}/audio"),
        "notes.received": call("POST", "/notes/{note_id}/received"),
        "calls.start": call(
            "POST",
            "/calls",
            {"client_id": uid("G02-c01"), "conversation_id": uid("G02"), "notice_ok": True},
            {"call_id": uid("G02-call"), "state": "ringing"},
        ),
        "calls.answer": call("POST", "/calls/{call_id}/answer", None, {"state": "answered"}),
        "calls.decline": call("POST", "/calls/{call_id}/decline", None, {"state": "ended"}),
        "calls.cancel": call("POST", "/calls/{call_id}/cancel", None, {"state": "ended"}),
        "calls.end": call("POST", "/calls/{call_id}/end", None, {"state": "ended"}),
        "calls.notice": call("POST", "/calls/{call_id}/notice", {"accept": True}, {"state": "connecting"}),
        "calls.join": call(
            "POST",
            "/calls/{call_id}/join",
            None,
            {"livekit_url": "wss://calls.example", "livekit_token": "example-livekit-token"},
        ),
        "calls.get": call(
            "GET",
            "/calls/{call_id}",
            None,
            {"state": "ringing", "end_reason": None, "other_account_id": account("G02", "O")},
        ),
        "reports.person": call(
            "POST",
            "/reports",
            {
                "client_id": uid("report-G06"),
                "kind": "person",
                "reason": "scam",
                "account_id": account("G06", "O"),
                "conversation_id": uid("G06"),
            },
            {"report_id": uid("report-1")},
        ),
        "reports.missed_scam": call(
            "POST",
            "/reports",
            {
                "client_id": uid("report-G08"),
                "kind": "missed_scam",
                "reason": "scam",
                "conversation_id": uid("G08"),
                "event_id": event_id("G08", 1),
            },
            {"report_id": uid("report-2")},
        ),
        "sandbox.actions": call(
            "POST",
            "/sandbox/actions",
            {"client_id": uid("sandbox-1"), "conversation_id": uid("G01"), "kind": "test_code"},
        ),
        "config": call(
            "GET",
            "/config",
            None,
            {
                "min_app_version": "0.1.0",
                "protocol": 1,
                "parts": {"chats": "basic", "links": "basic", "voice_notes": "off", "calls": "off"},
            },
        ),
        "health": call("GET", "/health", None, {"status": "ok", "slots": Slots().kinds()}),
        **{f"error.{code}": {"error": {"code": code, "retry_after_s": wait}} for code, wait in codes.items()},
        "error.not_found": {"error": {"code": "not_found", "retry_after_s": 0}},
    }


def segment(conversation: str, seq: int) -> dict:
    """What the listener heard: the text of the golden set, one word after the other."""
    ev = event(conversation, seq)
    card, _ = decisions(conversation)[seq]
    speech = card["speech"]
    raw = ev["text"].split()
    first, last = speech["segment"]["start_s"], speech["segment"]["end_s"]
    step = (last - first) / len(raw)
    began = 0.0 if ev["channel"].startswith("call") else float(ev["t_s"]) - last
    return {
        "type": "segment",
        **(
            {"call_id": uid(f"{conversation}-call")}
            if ev["channel"].startswith("call")
            else {"note_id": uid(f"{conversation}-n{seq:02d}"), "part": 1}
        ),
        "speaker": account(conversation, ev["from"]),
        "segment_id": f"{conversation}-{seq:02d}",
        "final": True,
        "words": [
            {
                "w": word,
                "start_s": round(first + i * step, 3),
                "end_s": round(first + (i + 1) * step, 3),
                "conf": speech["mean_conf"],
            }
            for i, word in enumerate(raw)
        ],
        "mean_conf": speech["mean_conf"],
        "speech_ratio": speech["speech_ratio"],
        "recogniser": "example-recogniser",
        "start_at": at(began + first),
        "end_at": at(began + last),
    }


def listener() -> dict[str, dict]:
    call, note = uid("G02-call"), uid("G15-n03")
    return {
        # Listener to server
        "hello": {
            "type": "hello",
            "service_token": "example-service-token",
            "listener_id": "listener-1",
            "recogniser": "example-recogniser",
            "live": True,
            "notes": True,
        },
        "segment.call": segment("G02", 7),
        "segment.note": segment("G15", 3),
        "note.done": {"type": "note.done", "note_id": note, "parts": 1},
        "note.done.failed": {"type": "note.done", "note_id": note, "failed": True},
        "heartbeat": {"type": "heartbeat", "calls": [call], "clock": at(33)},
        # Server to listener
        "ready": {"type": "ready", "server_time": at(0)},
        "call.join": {
            "type": "call.join",
            "call_id": call,
            "livekit_url": "wss://calls.example",
            "token": "example-livekit-token",
            "speakers": {"caller": account("G02", "O"), "callee": uid("U")},
        },
        "call.leave": {"type": "call.leave", "call_id": call},
        "note.check": {"type": "note.check", "note_id": note, "event_id": event_id("G15", 3)},
    }


def files() -> dict[Path, str]:
    made = {"phone": phone(), "rest": rest(), "listener": listener()}
    return {
        FIXTURES / folder / f"{name}.json": json.dumps(example, ensure_ascii=False, indent=1) + "\n"
        for folder in FOLDERS
        for name, example in made[folder].items()
    }


def main() -> int:
    wanted = files()
    found = {path for folder in FOLDERS for path in (FIXTURES / folder).glob("*.json")}
    if "--check" not in sys.argv[1:]:
        for path, text in wanted.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8", newline="\n")
        for path in sorted(found - set(wanted)):
            print(f"not made by this tool: {path.relative_to(ROOT).as_posix()}")
        print(f"fixtures: {len(wanted)} files written")
        return 0
    problems = [f"extra: {path.name}" for path in sorted(found - set(wanted))]
    for path, text in wanted.items():
        if not path.exists():
            problems.append(f"missing: {path.name}")
        elif path.read_text(encoding="utf-8") != text:
            problems.append(f"changed: {path.name}")
    for problem in problems:
        print(problem)
    print(f"fixtures: {len(wanted)} files checked, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
