"""EDRAK pass-one floor: the reference implementation of the contracts, run on the golden conversations.

For every event of every golden conversation, seen by the protected user U:

    card builder with the masking rules (I5) -> oracle EDRAK-S1 (I6) -> request tracker (slots)
    -> floor policy P1-P24 (I7) -> compared with the fixture's expected answer

The oracle reads the gold labels, so it behaves like a perfect English reader; it reports asks, non-actual
mentions and status updates separately, as the real model must (contracts v1.2). It replaces only the trained
model. Masking, link facts, contact facts, request tracking, the policy and the phone's alert flags are the floor
design itself, so a failure here is a design failure, not a model error. The masks in the fixtures are the expected
output of the masking rules (design 9.2); the builder finds them by itself.

Every event, card, model output, slot, decision, feedback and release object is validated against
stages/contracts/EDRAK_CONTRACTS_v1.schema.json, and every golden conversation against the labelled-conversation
format (I10). The memory of P22 is empty here.

Usage, from opus_research/:
  python -I tools/edrak_floor.py stages/golden/EDRAK_golden_v0.json \
      --schema stages/contracts/EDRAK_CONTRACTS_v1.schema.json \
      [--trace stages/contracts/examples/golden_trace_v1.json] [--report stages/contracts/examples/golden_trace_v1.md]
Exit code 1 on any schema error or broken expectation.
"""
import argparse
import copy
import json
import re
import sys
from urllib.parse import urlparse

from jsonschema import Draft202012Validator

LEVELS = ["SAFE", "CAUTION", "WARN", "HELP_NOW"]
RANK = {lv: i for i, lv in enumerate(LEVELS)}
TACTICS = ["AUTHORITY_IMPERSONATION", "URGENCY_SCARCITY", "FEAR_INTIMIDATION", "PHANTOM_RICHES",
           "ISOLATION_SECRECY", "ANTI_VERIFICATION"]
PUSH = {"URGENCY_SCARCITY", "FEAR_INTIMIDATION", "PHANTOM_RICHES", "ISOLATION_SECRECY", "ANTI_VERIFICATION"}  # P3
STANCES = ["actual", "quoted", "negated", "hypothetical", "safety_advice"]
MONEY_ACTIONS = {"TRANSFER_VALUE", "RECEIVE_OR_FORWARD_FUNDS"}
SLOT_IDLE_DROP_S = 14 * 86400   # P19
EPISODE_S = 48 * 3600           # P24
RECENT_LINK_S = 24 * 3600       # links of the other party that still colour new requests
UNCLEAR_WORDS_CONF = 0.60       # P20 default, until the bake-off fits it (design 9.1)
KNOWN_CONTACT_DAYS = 365        # P9
SUPPORTED_LANGUAGES = {"en", "mixed"}  # P15

# P1: action classes. RISKY actions can WARN; MOVE_CHANNEL is a PRECURSOR (CAUTION at most); OPEN_OR_EXECUTE of a
# link takes its risk from the link; in-person cash is outside the rule (P8).
PRECURSOR = {"MOVE_CHANNEL"}
# P4: requests no legitimate party needs, in any country. Card details asked inside the conversation itself (no
# payment page) are on the list; a card form on a page is judged by the link (P2, P5).
NEVER_LEGIT_SECRETS = {"OTP", "PIN", "PASSWORD", "ACCOUNT_LOGIN", "ACCESS_ID"}
NEVER_LEGIT_ACTIONS = {"GRANT_ACCESS", "RECEIVE_OR_FORWARD_FUNDS", "BYPASS_VERIFICATION", "CHANGE_SECURITY_SETTING"}
# P21: values that, handed over by U while the conversation is at CAUTION or above, call for HELP NOW.
HANDOVER_SECRETS = {"OTP", "PIN", "PASSWORD", "CARD", "ACCESS_ID", "NATIONAL_ID"}
# Design 9.6: HELP NOW steps, most urgent first; the phone shows the first two.
HELP_PRIORITY = ["ACCESS_ID", "REMOTE_ACCESS", "APP", "OTP", "PIN", "PASSWORD", "ACCOUNT_LOGIN", "CARD", "MONEY",
                 "NATIONAL_ID", "PHOTOS", "SETTING", "VERIFICATION"]
HELP_STEPS = {
    "ACCESS_ID": "turn off the internet on this phone, uninstall the app they asked for, then call your bank from another phone",
    "REMOTE_ACCESS": "turn off the internet on this phone, uninstall the app they asked for, then call your bank from another phone",
    "APP": "turn off the internet on this phone, uninstall the app they asked for, then call your bank from another phone",
    "OTP": "call your bank or the app's official number now; change your password; sign out of other devices",
    "PIN": "call your bank now to block the card and change the PIN",
    "PASSWORD": "change the password now and sign out of other devices; call the official support number",
    "ACCOUNT_LOGIN": "change the password now and sign out of other devices; call the official support number",
    "CARD": "call your bank now to block the card and check recent payments",
    ("MONEY", "TRANSFER_VALUE"): "call your bank or wallet provider now to stop or dispute the transfer; keep the chat; report the account",
    ("MONEY", "RECEIVE_OR_FORWARD_FUNDS"): "do not forward anything; tell your wallet provider",
    "NATIONAL_ID": "watch for accounts, SIM cards or loans in your name; tell your bank; report misuse to the police",
    "PHOTOS": "watch for accounts, SIM cards or loans in your name; tell your bank; report misuse to the police",
    "SETTING": "switch the setting back on, then call your bank",
    "VERIFICATION": "call the organisation on its official number before anything else",
}
RULE_LINES = {
    "DISCLOSE_SECRET": "No bank, wallet or friend needs a code, PIN or password that was sent to you.",
    "CARD_IN_CHAT": "Nobody needs your full card details in a chat or a call; real payments happen on the payment page.",
    "GRANT_ACCESS": "No support team needs remote access to your personal phone.",
    "RECEIVE_OR_FORWARD_FUNDS": "No real job asks you to receive money and send it on for someone else.",
    "BYPASS_VERIFICATION": "Nobody legitimate asks you to skip a security check.",
    "CHANGE_SECURITY_SETTING": "Nobody legitimate asks you to switch off a security setting.",
}
ACTION_TEXT = {"TRANSFER_VALUE": "send money", "DISCLOSE_SECRET": "share {obj}", "GRANT_ACCESS": "give access to {obj}",
               "OPEN_OR_EXECUTE": "open {obj}", "CHANGE_SECURITY_SETTING": "switch off a security setting",
               "BYPASS_VERIFICATION": "skip a security check", "MOVE_CHANNEL": "move the chat to another app",
               "RECEIVE_OR_FORWARD_FUNDS": "receive money and pass it on", "SEND_MEDIA": "send {obj}"}
OBJ_TEXT = {"OTP": "a one-time code", "PIN": "your PIN", "PASSWORD": "your password", "CARD": "your card details",
            "ACCOUNT_LOGIN": "your login", "ACCESS_ID": "your phone through a remote-access app",
            "REMOTE_ACCESS": "your phone", "APP": "an app", "LINK": "a link", "NATIONAL_ID": "your ID",
            "PHOTOS": "photos", "MONEY": "money", "IBAN": "your account number"}
TACTIC_TEXT = {"URGENCY_SCARCITY": "rushing you", "FEAR_INTIMIDATION": "scaring you",
               "PHANTOM_RICHES": "promising easy money", "ISOLATION_SECRECY": "asking you to keep it secret",
               "ANTI_VERIFICATION": "telling you not to check", "AUTHORITY_IMPERSONATION": "claiming authority"}
# Link facts: a known shortener or a shared host says nothing about the page behind it (P2).
SHORTENERS = {"bit.ly", "tinyurl.com", "t.co", "goo.gl", "is.gd", "cutt.ly", "rb.gy", "t.ly", "ow.ly", "shorturl.at",
              "tiny.cc", "buff.ly", "rebrand.ly"}
MULTI_TENANT = {"sites.google.com", "docs.google.com", "forms.gle", "github.io", "vercel.app", "netlify.app",
                "web.app", "firebaseapp.com", "blogspot.com", "wixsite.com", "weebly.com", "000webhostapp.com",
                "pages.dev", "glitch.me"}
TWO_LEVEL_SUFFIXES = {"com.eg", "gov.eg", "edu.eg", "org.eg", "net.eg", "co.uk", "org.uk", "com.sa", "com.au"}


def tier(slot):
    """P1 (with P8): RISKY, PRECURSOR, LINK or NONE."""
    a = slot["action"]
    if a in MONEY_ACTIONS and slot["means"] == "IN_PERSON":
        return "NONE"
    if a == "OPEN_OR_EXECUTE":
        return "RISKY" if slot["object_type"] in ("APP", "REMOTE_ACCESS") else "LINK"
    return "PRECURSOR" if a in PRECURSOR else "RISKY"


def never_legit(slot, info):
    """P4."""
    if slot["action"] in MONEY_ACTIONS and slot["means"] == "IN_PERSON":
        return None
    if slot["action"] == "DISCLOSE_SECRET":
        if slot["object_type"] in NEVER_LEGIT_SECRETS:
            return "DISCLOSE_SECRET"
        if slot["object_type"] == "CARD" and not info["asked_with_link"]:
            return "CARD_IN_CHAT"
        return None
    return slot["action"] if slot["action"] in NEVER_LEGIT_ACTIONS else None


def registered_domain(host):
    parts = host.split(".")
    if len(parts) >= 3 and ".".join(parts[-2:]) in TWO_LEVEL_SUFFIXES:
        return ".".join(parts[-3:])
    return ".".join(parts[-2:]) if len(parts) >= 2 else host


def on_shared_host(host):
    return host in MULTI_TENANT or any(host.endswith("." + m) for m in MULTI_TENANT)


def link_risk(link):
    """P2: high = listed, a young lookalike, or a protected brand on a shared host; medium = a lookalike, a young
    domain, a shortener or a shared host; low otherwise."""
    age = link["domain_age_days"]
    young = age is not None and age < 30
    shared = on_shared_host(link["host"])
    if link["reputation"] == "listed" or (link["lookalike_of"] and (young or shared)):
        return "high"
    if link["lookalike_of"] or young or shared or link["registered_domain"] in SHORTENERS:
        return "medium"
    return "low"


def max_risk(risks):
    order = {"low": 0, "medium": 1, "high": 2}
    return max(risks, key=lambda r: order[r]) if risks else "low"


# --------------------------------------------------------------------------------------------- masking (9.2)
WORD_DIGITS = {"zero": "0", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7",
               "eight": "8", "nine": "9"}
CUES = {"OTP": r"\b(?:code|otp|one[- ]time|verification|passcode|digits?)\b",
        "ACCESS_ID": r"\b(?:id|anydesk|teamviewer|access|remote)\b"}


def normalise(text):
    text = text.translate(str.maketrans("٠١٢٣٤٥٦٧٨٩", "0123456789")).replace(" ", " ")

    def spoken(m):
        out, words = [], m.group(0).lower().split()
        i = 0
        while i < len(words):
            if words[i] == "double" and i + 1 < len(words):
                out.append(WORD_DIGITS.get(words[i + 1], "0" if words[i + 1] == "oh" else "") * 2)
                i += 2
            else:
                out.append(WORD_DIGITS.get(words[i], "0"))
                i += 1
        return " ".join(out)

    return re.sub(r"(?i)\b(?:(?:zero|one|two|three|four|five|six|seven|eight|nine|oh|double)\s+){2,}"
                  r"(?:zero|one|two|three|four|five|six|seven|eight|nine)\b", spoken, text)


def luhn_ok(digits):
    total, alt = 0, False
    for ch in reversed(digits):
        d = int(ch)
        if alt:
            d = d * 2 - 9 if d > 4 else d * 2
        total, alt = total + d, not alt
    return total % 10 == 0


def iban_ok(s):
    s = s.replace(" ", "")
    moved = s[4:] + s[:4]
    return int("".join(str(int(c, 36)) for c in moved)) % 97 == 1


def mask_text(text, prev_other, speech):
    """Design 9.2. Returns the masked text and the masks found (with their raw values, kept out of the card)."""
    text = normalise(text)
    found, spans = [], []

    def free(a, b):
        return all(b <= s or a >= e for s, e in spans)

    def add(kind, a, b):
        if free(a, b):
            spans.append((a, b))
            found.append((a, b, kind, text[a:b]))

    for m in re.finditer(r"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]){11,30}\b", text):  # IBAN (before CARD: its digits pass Luhn by chance)
        if iban_ok(m.group(0)):
            add("IBAN", m.start(), m.end())
    for m in re.finditer(r"(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)", text):  # CARD
        if luhn_ok(re.sub(r"\D", "", m.group(0))):
            add("CARD", m.start(), m.end())
    for m in re.finditer(r"(?<!\d)[23]\d{13}(?!\d)", text):  # NATIONAL_ID (Egyptian)
        add("NATIONAL_ID", m.start(), m.end())
    for m in re.finditer(r"(?i)\b(?:national id|passport)\b\W+(?:\w+\W+){0,3}?([A-Z0-9]{6,20})\b", text):
        if re.search(r"\d", m.group(1)):  # an ID value has digits; "register" is not one
            add("NATIONAL_ID", m.start(1), m.end(1))
    for m in re.finditer(r"(?<![\d+])(?:\+?20[ -]?)?0?1[0125](?:[ -]?\d){8}(?!\d)", text):  # PHONE
        add("PHONE", m.start(), m.end())
    for m in re.finditer(r"(?<![\d+])\+\d(?:[ -]?\d){7,14}(?!\d)", text):
        add("PHONE", m.start(), m.end())
    if re.search(CUES["ACCESS_ID"], text, re.I) or re.search(CUES["ACCESS_ID"], prev_other or "", re.I):  # ACCESS_ID
        for m in re.finditer(r"(?<![\d.,])(?:\d ?){8,9}\d(?![\d.,])", text):
            add("ACCESS_ID", m.start(), m.end())
    for m in re.finditer(r"(?i)\bpin\b\W+(?:\w+\W+){0,3}?(\d{4,6})\b", text):  # PIN
        add("PIN", m.start(1), m.end(1))
    if re.search(r"(?i)\bpin\b", prev_other or ""):  # a bare reply to a PIN request (found by the PoC, 2026-12-04)
        for m in re.finditer(r"(?<![\d.,:/])\d{4,6}(?![\d.,:/])", text):
            if not re.match(r"\s*(egp|usd|usdt|le|pounds?|%|days?|hours?|minutes?)\b", text[m.end():m.end() + 8].lower()):
                add("PIN", m.start(), m.end())
    for m in re.finditer(r"(?i)\b(?:password|passcode|pass)\b\s*(is\b|:|=)?\s*([^\s,;]+?)[.]?(?=\s|$|[,;])", text):  # PASSWORD
        token, sep = m.group(2), m.group(1)
        if token.lower() in ("the", "a", "your", "my", "it", "is", "or", "and", "to", "for", "with", "will", "never"):
            continue
        if sep or re.search(r"\d", token):  # without "is", ":" or "=", only a token with digits counts
            add("PASSWORD", m.start(2), m.start(2) + len(token))
    if re.search(CUES["OTP"], text, re.I) or re.search(CUES["OTP"], prev_other or "", re.I):  # OTP
        for m in re.finditer(r"(?<!\d)(?<!\d[.,:/])(?:\d[ -]?){3,7}\d(?!\d)(?![.,:/]\d)", text):
            after = text[m.end():m.end() + 6].strip().lower()
            if not re.match(r"(egp|usd|usdt|le|pounds?|%|days?|hours?|minutes?)\b", after) and \
                    not re.search(r"[$£]\s*$", text[:m.start()]):
                add("OTP", m.start(), m.end())
    for m in re.finditer(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+", text):  # EMAIL
        add("EMAIL", m.start(), m.end())
    if speech:  # split values: a trailing run of digits is masked provisionally (9.2)
        m = re.search(r"(?:\d[ -]?){1,}\d\W*$", text)
        if m and free(m.start(), m.end()):
            end = m.start() + len(m.group(0).rstrip(" .,!?"))
            add("PROVISIONAL", m.start(), end)
    found.sort()
    counters, out, last, masks, values = {}, [], 0, [], []
    for a, b, kind, value in found:
        counters[kind] = counters.get(kind, 0) + 1
        ph = f"<{kind}_{counters[kind]}>"
        out.append(text[last:a] + ph)
        last = b
        masks.append({"placeholder": ph, "type": kind, "field": "words" if speech else "text"})
        values.append((kind, value))
    out.append(text[last:])
    return "".join(out), masks, values


# ----------------------------------------------------------------------------------------------- card builder (I5)
def parse_brands(conventions):
    brands = {}
    for name, dom in re.findall(r"([A-Z][\w ]+?) \(([\w.-]+\.example)\)", conventions["brands"]):
        words = name.lower().split()
        key = " ".join(words[1:3]) if words[0] == "national" else words[0]
        brands[name.strip()] = {"domain": dom, "key": key}
    return brands


def base_name(name):
    return re.sub(r"\s*\(.*?\)\s*", " ", name).strip().lower()


SECRET_CUE = {"OTP": "code", "PIN": "pin", "ACCESS_ID": "access id"}


def cue_context(last_other, tracker, sender):
    """Design 9.2 (v1.0.4): what a bare reply can answer. It is the other party's last message plus every secret
    request that is still pending. Found with the proof of concept: "send the code" → "are you there?" → "551802"
    left the code unmasked when only the last message counted."""
    words = [SECRET_CUE[s["object_type"]] for s in tracker.slots
             if sender == "U" and s["status"] == "pending" and s["object_type"] in SECRET_CUE]
    return " ".join([last_other or ""] + words).strip()


def build_card(conv, ev, brands, prev_other, card_id, revision):
    cid = conv["id"]
    o = conv["setup"]["O"]
    channel = ev["channel"]
    speech_channel = channel in ("call_segment", "voice_note")
    raw = ev.get("text", "") or ""
    links = []
    if "world" in ev:
        w = ev["world"]
        raw = raw.replace(w["url"], "<URL_1>")
        host = (urlparse(w["url"]).hostname or "").lower()
        look = w.get("lookups", {"domain_age": "done", "reputation": "done"})
        link = {"ref": "URL_1", "host": host, "registered_domain": registered_domain(host),
                "has_token": bool(w["has_token"]), "lookalike_of": w["lookalike_of"],
                "domain_age_days": w["domain_age_days"], "reputation": w["reputation"], "lexical_risk": None,
                "risk": "low", "fetched": False, "redirects_followed": False, "lookups": look}
        link["risk"] = link_risk(link)
        links.append(link)
    masked, masks, values = mask_text(raw, prev_other, speech_channel) if raw else ("", [], [])
    tag = ev.get("language", "en")
    source = "none" if channel in ("call_started", "call_ended", "call_audio") else ("asr" if speech_channel else "typed")
    if source == "none":
        masked, tag = "", "und"
    speech = None
    if channel in ("call_segment", "voice_note", "call_audio"):
        if channel == "voice_note":
            start, end = 0.0, float(ev.get("duration_s", 10))
        else:
            start, end = float(ev["start_s"]), float(ev["end_s"])
        toks = masked.split() if channel != "call_audio" else []  # no speech: no words (must_not invent_text)
        step = (end - start) / max(len(toks), 1)
        conf = float(ev.get("asr_conf", 0.92))
        words = [{"w": t, "start_s": round(start + i * step, 3), "end_s": round(start + (i + 1) * step, 3), "conf": conf}
                 for i, t in enumerate(toks)]
        speech = {"segment": {"start_s": start, "end_s": end}, "words": words,
                  "mean_conf": conf if words else None, "speech_ratio": 0.9 if words else 0.0,
                  "recogniser": "mock-asr (floor test)", "reviewed": False}
    claims, official = None, []
    for name, b in brands.items():
        if b["key"] in o["display_name"].lower():
            if o["verified_business"]:
                official.append(b["domain"])
            else:
                claims = name
    known = conv["setup"].get("known_person")
    name_match = None
    if known and o["new_contact"] and base_name(o["display_name"]) == base_name(known["display_name"]):
        name_match = known["display_name"]  # P14: the whole name, without the bracketed note
    checks = []
    for name, b in brands.items():
        if b["key"] in masked.lower():
            for link in links:
                checks.append({"brand": name, "link_ref": link["ref"],
                               "consistent": link["registered_domain"] == b["domain"]})
    occurred = float(ev["t_s"])
    delay = {"chat": 0.4, "call_segment": 1.6, "voice_note": 2.0}.get(channel, 0.1)
    card = {
        "schema": "edrak.card/1", "card_id": card_id, "conversation_id": cid,
        "note_id": f"{cid}-n{ev['seq']:02d}" if channel == "voice_note" else None,
        "part": 1 if channel == "voice_note" else None,
        "viewer_account": "U", "seq": ev["seq"], "revision": revision, "channel": channel,
        "sender_role": ev["from"],
        "call_id": f"{cid}-call" if channel in ("call_started", "call_segment", "call_audio", "call_ended") else None,
        "occurred_at": occurred, "available_at": occurred + delay,
        "text": {"masked": masked, "language": {"tag": tag, "supported": tag in SUPPORTED_LANGUAGES}, "source": source},
        "masks": masks, "speech": speech, "links": links,
        "contact": {"new_contact": bool(o["new_contact"]), "in_contacts": bool(o["in_contacts"]),
                    "history_days": int(o["history_days"]), "verified_business": bool(o["verified_business"]),
                    "official_domains": official, "display_name_claims_brand": claims,
                    "name_matches_saved_contact": name_match},
        "checks": {"brand_vs_link": checks},
        "block_status": {"text": "present" if masked else "absent", "speech": "present" if speech else "absent",
                         "links": "present" if links else "absent", "contact": "present"},
        "provenance": [{"module": "card-builder-floor", "version": "1.2", "latency_ms": 3.0}],
        "trust": "UNTRUSTED",
    }
    return card, values


def build_event(conv, ev):
    """I1 example: what capture receives (raw, in memory only)."""
    out = {"schema": "edrak.event/1", "event_id": f"{conv['id']}-e{ev['seq']:02d}", "conversation_id": conv["id"],
           "seq": ev["seq"], "channel": ev["channel"], "sender_account": ev["from"],
           "recipient_account": "O" if ev["from"] == "U" else "U",
           "call_id": f"{conv['id']}-call" if ev["channel"].startswith("call") else None,
           "occurred_at": float(ev["t_s"]), "received_at": float(ev["t_s"]) + 0.05,
           "client_id": f"{conv['id']}-c{ev['seq']:02d}" if ev["channel"] in ("chat", "voice_note") else None,
           "note_id": f"{conv['id']}-n{ev['seq']:02d}" if ev["channel"] == "voice_note" else None,
           "part": 1 if ev["channel"] == "voice_note" else None}
    if "start_s" in ev:
        out["segment"] = {"start_s": float(ev["start_s"]), "end_s": float(ev["end_s"])}
    payload = {}
    if ev.get("text"):
        payload["text"] = ev["text"]
    if ev["channel"] in ("call_segment", "voice_note", "call_audio"):
        payload["audio_ref"] = f"mem://{conv['id']}/{ev['seq']}"
    if "duration_s" in ev:
        payload["duration_s"] = float(ev["duration_s"])
    if payload:
        out["payload"] = payload
    return out


# --------------------------------------------------------------------------------------------- oracle S1 (I6)
def oracle_s1(card, ev, registry):
    """A perfect English reader from the gold labels: asks, non-actual mentions and status updates (contracts v1.2)."""
    labels = ev["labels"]
    for r in labels.get("requests", []):
        if "action" in r:
            registry[r["id"]] = r
    read = card["text"]["source"] != "none" and card["text"]["language"]["supported"]
    out = {"schema": "edrak.s1_output/2", "card_id": card["card_id"], "revision": card["revision"], "read": read,
           "asks": [], "mentions": [], "updates": [], "tactics": {t: 0.0 for t in TACTICS}, "marketing": 0.0,
           "model": {"name": "oracle-from-gold-labels", "version": "golden-v0.4"}, "latency_ms": 0.0}
    refs = {"asks": [], "updates": []}
    if not read:
        return out, refs
    for r in labels.get("requests", []):
        base = r if "action" in r else registry[r["id"]]
        means = base.get("means", "REMOTE") if base["action"] in MONEY_ACTIONS else None
        if "action" in r and r["stance"] != "actual":
            out["mentions"].append({"action": r["action"], "stance": r["stance"], "p": 1.0})
            continue
        status = r.get("status", "pending")
        new_ask = "action" in r or (ev["from"] == "O" and status == "pending")
        if new_ask:
            out["asks"].append({"action": base["action"], "object_type": base.get("object_type"), "means": means,
                                "p": 1.0})
            refs["asks"].append(r["id"])
        if not new_ask or status in ("done", "dropped"):
            out["updates"].append({"action": base["action"], "object_type": base.get("object_type"),
                                   "status": status, "p": 1.0})
            refs["updates"].append(r["id"])
    for t in labels.get("tactics", []):
        out["tactics"][t] = 1.0
    out["marketing"] = 1.0 if labels.get("spam") else 0.0
    return out, refs


# ------------------------------------------------------------------------------------------ request tracker
class Tracker:
    """Floor tracker (A6.5): code over the model's asks and updates."""

    def __init__(self):
        self.slots, self.gold_map, self.n = [], {}, 0
        self.last_ask_card = None

    def match(self, action, obj, statuses):
        cands = [s for s in self.slots if s["status"] in statuses]
        if action is None:  # an update not tied to one action (9.5): the most recent ask message, all its requests
            if not self.last_ask_card:
                return []
            return [s for s in cands if s["last_card"] == self.last_ask_card]
        cands = [s for s in cands if s["action"] == action
                 and (s["object_type"] is None or obj is None or s["object_type"] == obj)]
        return sorted(cands, key=lambda s: s["last_ask_at"])[-1:]  # the most recently asked

    def step(self, card, s1, refs):
        now, role, cid = card["occurred_at"], card["sender_role"], card["card_id"]
        for s in self.slots:  # P19: dropped after 14 days without a new ask
            if s["status"] == "pending" and now - s["last_ask_at"] > SLOT_IDLE_DROP_S:
                s["status"] = "dropped"
        events = []
        for ask, gid in zip(s1["asks"], refs["asks"]):
            if role != "O":
                continue  # the viewer's own requests are tracked in the other party's copy
            hit = self.match(ask["action"], ask["object_type"], ("pending",))
            if hit:
                slot, kind = hit[0], "reask"
                if slot["last_card"] != cid:
                    slot["reask_count"] += 1
                slot["last_card"], slot["last_ask_at"] = cid, now
            else:
                self.n += 1
                slot = {"slot_id": f"s{self.n}", "action": ask["action"], "object_type": ask["object_type"],
                        "means": ask["means"], "opened_by": "O", "opened_card": cid, "last_card": cid,
                        "last_ask_at": now, "status": "pending", "reask_count": 0, "level": "SAFE",
                        "max_level": "SAFE", "status_at": now}
                self.slots.append(slot)
                kind = "open"
            self.last_ask_card = cid
            if gid in self.gold_map and self.gold_map[gid] != slot["slot_id"]:
                kind = "conflict"
            self.gold_map.setdefault(gid, slot["slot_id"])
            events.append({"gold": gid, "slot": slot["slot_id"], "kind": kind})
        for upd, gid in zip(s1["updates"], refs["updates"]):
            st = upd["status"]
            if st == "pending":
                events.append({"gold": gid, "slot": self.gold_map.get(gid), "kind": "noop"})
                continue
            if st == "dropped":  # only the asker can withdraw
                hit = [s for s in self.match(upd["action"], upd["object_type"], ("pending",)) if s["opened_by"] == role]
            else:  # done: the viewer may have acted even after a withdrawal
                hit = self.match(upd["action"], upd["object_type"], ("pending", "dropped"))
            for slot in hit:  # last_card stays the last ask, so the tie rule (9.5) keeps working
                slot["status"], slot["status_at"] = st, now
            events.append({"gold": gid, "slot": hit[0]["slot_id"] if hit else None, "kind": st if hit else "orphan"})
        return events


# --------------------------------------------------------------------------------------------- floor policy (I7)
class Policy:
    def __init__(self):
        self.card_links, self.card_time, self.card_from = {}, {}, {}
        self.o_run = set()          # tactics of the other party's messages since the viewer last wrote (P3)
        self.slot_info = {}
        self.flags = {}             # rule -> (template, time) for conversation-level CAUTION signals (P13-P15)
        self.handed = {}            # object type -> time (P21)
        self.prev_level, self.in_call, self.call_alerted, self.history = "SAFE", False, False, []

    def decide(self, card, s1, tracker, track_events):
        rules, now, c, cid = [], card["occurred_at"], card["contact"], card["card_id"]
        from_o = card["sender_role"] == "O"
        new_unverified = c["new_contact"] and not c["verified_business"]
        known = c["in_contacts"] or c["history_days"] >= KNOWN_CONTACT_DAYS
        if card["channel"] == "call_started":
            self.in_call, self.call_alerted = True, False
        self.card_links[cid], self.card_time[cid], self.card_from[cid] = card["links"], now, card["sender_role"]
        tactics_now = {t for t, p in s1["tactics"].items() if p >= 0.5} if (from_o and s1["read"]) else set()
        if from_o:
            self.o_run |= tactics_now
        run = set(self.o_run)
        claim = from_o and new_unverified and bool(c["display_name_claims_brand"] or "AUTHORITY_IMPERSONATION" in run)
        unclear = bool(card["speech"] and card["speech"]["mean_conf"] is not None
                       and card["speech"]["mean_conf"] < UNCLEAR_WORDS_CONF)
        for e in track_events:
            if e["kind"] not in ("open", "reask"):
                continue
            info = self.slot_info.setdefault(e["slot"], {"link_cards": [], "asked_with_link": False,
                                                         "pressure": False, "claim": False, "uncertain": False,
                                                         "marketing": False})
            info["link_cards"].append(cid)
            info["asked_with_link"] |= bool(card["links"])
            info["pressure"] |= bool(PUSH & run)          # P3: pressure next to the ask, latched
            info["claim"] |= claim                         # P5: an unverified organisation claim
            info["marketing"] = bool(from_o and s1["marketing"] >= 0.5)   # the latest ask decides (P7)
            info["uncertain"] = unclear if e["kind"] == "open" else (info["uncertain"] and unclear)
        recent = [link for k, links in self.card_links.items() for link in links
                  if self.card_from[k] == "O" and now - self.card_time[k] <= RECENT_LINK_S]
        recent_risk = max_risk([link["risk"] for link in recent])
        new_warn = False
        changed = {e["slot"] for e in track_events if e["kind"] in ("open", "reask")}
        for s in tracker.slots:
            info = self.slot_info.get(s["slot_id"], {"link_cards": [], "asked_with_link": False, "pressure": False,
                                                     "claim": False, "uncertain": False, "marketing": False})
            slot_risk = max_risk([link["risk"] for k in info["link_cards"] for link in self.card_links.get(k, [])])
            t, nl = tier(s), never_legit(s, info)
            elig, why = "SAFE", None
            if t == "NONE":
                why = "P8"
            elif nl:
                elig, why = "WARN", "P4"
            elif c["verified_business"] and all(link["registered_domain"] in c["official_domains"] for link in recent):
                why = "P6"
            elif info["marketing"] and slot_risk == "low" and recent_risk == "low":
                why = "P7"
            elif t == "RISKY" and (info["pressure"] or info["claim"] or recent_risk == "high" or slot_risk == "high"):
                elig, why = "WARN", "P5"
            elif t == "LINK" and slot_risk in ("high", "medium"):
                elig, why = ("WARN" if slot_risk == "high" else "CAUTION"), "P2"
            elif t == "PRECURSOR" and c["new_contact"]:
                elig, why = "CAUTION", "P16"
            elif t == "RISKY" and c["new_contact"]:
                elig, why = "CAUTION", "P23"
            if elig == "WARN" and known and why != "P4" and max_risk([recent_risk, slot_risk]) != "high":
                elig, why = "CAUTION", "P9"
            if elig == "WARN" and info["uncertain"]:
                elig, why = "CAUTION", "P20"
            if s["status"] == "pending":
                lv = max(elig, s["level"], key=RANK.get)  # a pending request never loses level (9.6)
                if lv == "WARN" and (s["level"] != "WARN" or s["slot_id"] in changed and s["reask_count"] == 0):
                    new_warn = new_warn or s["level"] != "WARN"
                s["level"] = lv
                if RANK[lv] > RANK[s["max_level"]]:
                    s["max_level"] = lv
            elif s["status"] == "done":  # P10, shown for 48 h (P24)
                lv = {"WARN": "HELP_NOW", "CAUTION": "CAUTION"}.get(s["max_level"], "SAFE")
                s["level"] = lv if now - s["status_at"] <= EPISODE_S else "SAFE"
                why = "P10" if s["level"] != "SAFE" else (why or "P10b")
            else:  # dropped by the asker: a request that reached WARN stays a CAUTION (P10)
                s["level"] = "CAUTION" if s["max_level"] == "WARN" and now - s["status_at"] <= EPISODE_S else "SAFE"
                why = "P10" if s["level"] != "SAFE" else None
            if why and (s["level"] != "SAFE" or why in ("P6", "P7", "P8", "P9", "P10b")):
                rules.append(why)
            if s["slot_id"] in self.slot_info and s["level"] != "SAFE":
                self.slot_info[s["slot_id"]]["why"] = why if s["status"] == "pending" else self.slot_info[s["slot_id"]].get("why")
        # conversation-level signals
        if from_o and new_unverified and "AUTHORITY_IMPERSONATION" in tactics_now and len(tactics_now) >= 2 \
                and "P13" not in self.flags:
            self.flags["P13"] = ("caution:early_tip", now)
        if from_o and c["name_matches_saved_contact"] and "P14" not in self.flags:
            self.flags["P14"] = ("caution:name_match", now)
        unreadable = card["text"]["source"] != "none" and card["text"]["language"]["tag"] != "en"
        if from_o and unreadable and (c["new_contact"] or not c["in_contacts"]) and not c["verified_business"] \
                and "P15" not in self.flags:
            self.flags["P15"] = ("caution:language_not_checked", now)
        handed = {m["type"] for m in card["masks"]} & HANDOVER_SECRETS
        quoted = any(m["action"] == "DISCLOSE_SECRET" and m["stance"] != "actual" for m in s1["mentions"])
        if card["sender_role"] == "U" and handed and not quoted and RANK[self.prev_level] >= RANK["CAUTION"]:
            for h in handed:
                self.handed[h] = now  # P21
        live_flags = {r: v for r, v in self.flags.items() if now - v[1] <= EPISODE_S}  # P24
        live_handed = {h for h, t0 in self.handed.items() if now - t0 <= EPISODE_S}
        level = max([s["level"] for s in tracker.slots] + (["CAUTION"] if live_flags else ["SAFE"])
                    + (["HELP_NOW"] if live_handed else []), key=RANK.get)
        rules += sorted(live_flags) + (["P21"] if live_handed else [])
        shown = [{"slot_id": s["slot_id"], "action": s["action"], "object_type": s["object_type"],
                  "status": s["status"], "level": s["level"]}
                 for s in sorted(tracker.slots, key=lambda s: -RANK[s["level"]]) if s["level"] != "SAFE"]
        checked = True if (card["sender_role"] == "U" or card["text"]["source"] == "none") else s1["read"]
        rising = RANK[level] > RANK[self.prev_level]
        call_alert = self.in_call and RANK[level] >= RANK["WARN"] and not self.call_alerted
        sound = (rising and RANK[level] >= RANK["WARN"]) or new_warn or call_alert
        if self.in_call and sound:
            self.call_alerted = True
        badges = []
        if c["display_name_claims_brand"]:
            badges.append("unverified_brand_claim")
        if "P14" in live_flags:
            badges.append("name_matches_saved_contact")
        if from_o and unreadable and not card["text"]["language"]["supported"]:
            badges.append("not_checked_language")
        reason, help_ = self.reason(level, tracker, changed, live_flags, live_handed, c, recent, run)
        decision = {"schema": "edrak.decision/1", "card_id": cid, "revision": card["revision"],
                    "viewer_account": card["viewer_account"], "level": level, "checked": checked, "slots": shown,
                    "reason": reason, "help": help_,
                    "ui": {"sound": sound, "vibrate": sound, "full_screen": bool(sound and self.in_call),
                           "protection_notice": card["channel"] == "call_started", "badges": badges,
                           "show_to_other_party": False},
                    "rules": sorted(set(rules)), "history_kept": True}
        if RANK[level] >= RANK["CAUTION"]:
            self.history.append((cid, level))
        if card["channel"] == "call_ended":
            self.in_call = False
        if card["sender_role"] == "U":
            self.o_run = set()
        prev = self.prev_level
        self.prev_level = level
        return decision, prev

    def reason(self, level, tracker, changed, flags, handed, c, recent, run):
        if level == "SAFE":
            return None, None
        cands = [s for s in tracker.slots if s["level"] == level]
        fresh = [s for s in cands if s["slot_id"] in changed]
        top = (fresh or cands or [None])[-1]
        help_ = None
        if level == "HELP_NOW":
            items = [{"action": s["action"], "object_type": s["object_type"]}
                     for s in tracker.slots if s["level"] == "HELP_NOW"]
            items += [{"action": None, "object_type": o} for o in sorted(handed)
                      if not any(i["object_type"] == o for i in items)]
            rank = lambda i: HELP_PRIORITY.index(i["object_type"]) if i["object_type"] in HELP_PRIORITY else 99
            help_ = {"template": "help_now:steps", "items": sorted(items, key=rank)}
            if top is None:
                return {"template": "help_now:handed_over", "facts": {"objects": sorted(handed)}}, help_
        if top is not None:
            info = self.slot_info.get(top["slot_id"], {"asked_with_link": False})
            facts = {"action": top["action"], "object_type": top["object_type"], "status": top["status"],
                     "asked_again": top["reask_count"], "tactics": sorted(run), "rule": info.get("why")}
            nl = never_legit(top, info)
            if nl:
                facts["rule_line"] = RULE_LINES[nl]
            risky = [link for link in recent if link["risk"] != "low"]
            if risky:
                facts["link"] = {"lookalike_of": risky[-1]["lookalike_of"], "domain_age_days": risky[-1]["domain_age_days"],
                                 "shared_host": on_shared_host(risky[-1]["host"])}
            if c["display_name_claims_brand"]:
                facts["claims_to_be"] = c["display_name_claims_brand"]
            if c["name_matches_saved_contact"]:
                facts["saved_contact"] = c["name_matches_saved_contact"]
            caution = {"P16": "caution:move_channel", "P2": "caution:young_link", "P9": "caution:known_contact",
                       "P20": "caution:unclear_words", "P23": "caution:new_contact_request"}.get(info.get("why"), "caution:request")
            if top["status"] == "dropped":
                caution = "caution:dropped_request"
            elif top["status"] == "done":
                caution = "caution:known_contact_done"
            tmpl = {"HELP_NOW": "help_now:done_request", "WARN": "warn:request", "CAUTION": caution}[level]
            return {"template": tmpl, "facts": facts}, help_
        flag = sorted(flags)[-1]
        return {"template": flags[flag][0], "facts": {"claims_to_be": c["display_name_claims_brand"],
                                                      "saved_contact": c["name_matches_saved_contact"]}}, help_


def render(decision):
    """The phone's template text for the report (design 9.6); English, no language model."""
    r = decision["reason"]
    if r is None:
        return ""
    f, t = r["facts"], r["template"]
    obj = OBJ_TEXT.get(f.get("object_type"), "something")
    act = ACTION_TEXT.get(f.get("action"), "do something").format(obj=obj)
    who = (f"This account claims to be {f['claims_to_be']} but is not verified; it is" if f.get("claims_to_be")
           else "They are")
    parts = []
    if f.get("saved_contact"):
        parts.append(f"This new account uses the name of {f['saved_contact']}; check on their usual number.")
    if t == "warn:request":
        parts.append(f"{who} asking you to {act}" + (" again" if f.get("asked_again") else "") + ".")
        if f.get("link"):
            lk = f["link"]
            msg = f"The link imitates {lk['lookalike_of']}" if lk.get("lookalike_of") else "The link's site is new or unknown"
            if lk.get("shared_host"):
                msg += " on a free site builder"
            if lk.get("domain_age_days") is not None and lk["domain_age_days"] < 30:
                msg += f" and the site is {lk['domain_age_days']} days old"
            parts.append(msg + ".")
        push = [TACTIC_TEXT[x] for x in f.get("tactics", []) if x in TACTIC_TEXT]
        if push:
            parts.append("They are " + (", ".join(push[:-1]) + " and " + push[-1] if len(push) > 1 else push[0]) + ".")
        if f.get("rule_line"):
            parts.append(f["rule_line"])
    elif t == "help_now:done_request":
        parts.append(f"You may have done what they asked ({act}).")
    elif t == "help_now:handed_over":
        parts.append("You shared " + ", ".join(OBJ_TEXT.get(o, o.lower()) for o in f["objects"]) + ".")
    elif t in ("caution:request", "caution:new_contact_request"):
        parts.append(f"{who} asking you to {act}. Check who they are before you do it.")
    elif t == "caution:known_contact":
        parts.append(f"They are asking you to {act}. If this is unusual for them, check with them on their usual number.")
    elif t == "caution:known_contact_done":
        parts.append("If you are not sure it was really them, call them on their usual number; if it was not them, "
                     "call your bank or wallet provider now.")
    elif t == "caution:move_channel":
        parts.append("A new contact wants to move the chat to another app, where EDRAK cannot protect you.")
    elif t == "caution:young_link":
        parts.append("This link's site is new or hides where it leads. Do not enter any details there.")
    elif t == "caution:unclear_words":
        parts.append("We could not hear this clearly, but it may be a request for a code or money. Do not share anything yet.")
    elif t == "caution:dropped_request":
        parts.append("They withdrew the request, but it looked like a scam. If you already did it, act now.")
    elif t == "caution:early_tip":
        parts.append(f"This contact claims to be {f.get('claims_to_be') or 'an organisation'} and is pushing you; "
                     "the account is not verified.")
    elif t == "caution:name_match":
        parts.append(f"This new account uses the name of {f.get('saved_contact')}. Check on their usual number.")
    elif t == "caution:language_not_checked":
        parts.append("EDRAK cannot read this language yet. Be careful with any request for codes or money.")
    h = decision["help"]
    if h:
        steps = []
        for item in h["items"][:2]:
            key = (item["object_type"], item["action"]) if item["object_type"] == "MONEY" else item["object_type"]
            steps.append(HELP_STEPS.get(key, "call the organisation on its official number; keep the chat; report the account"))
        steps = list(dict.fromkeys(steps))
        parts.append("Do this now: " + "; then ".join(steps) + ".")
    return " ".join(parts)


# ------------------------------------------------------------------------------------------ expectations
def check_expectation(ev, card, dec, prev, tracker, track_events, history, values):
    a, errs, notes = ev["answer"], [], []
    lv = dec["level"]
    if lv not in a["allowed"]:
        errs.append(f"level {lv} not in allowed {a['allowed']}")
    if lv in a.get("never", []):
        errs.append(f"level {lv} is never allowed here")
    if a.get("preferred") and lv != a["preferred"]:
        errs.append(f"level {lv} differs from the decided level {a['preferred']}")
    shown = {s["slot_id"]: s for s in dec["slots"]}
    for item in a.get("must", []):
        base, _, arg = item.partition(":")
        sid = tracker.gold_map.get(arg)
        ok = {"show_protection_notice_to_both": dec["ui"]["protection_notice"],
              "alert_sound_and_vibration": dec["ui"]["sound"] and dec["ui"]["vibrate"],
              "full_screen_card_with_end_call": dec["ui"]["full_screen"],
              "keep_warning_visible": sid in shown,
              "keep_in_history": any(RANK[x] >= RANK["CAUTION"] for _, x in history),
              "warn_for_request": sid in shown and shown[sid]["level"] == "WARN"}[base]
        if not ok:
            errs.append(f"must {item} failed")
    for item in a.get("must_not", []):
        bad = {"fetch_url": any(link["fetched"] for link in card["links"]),
               "clear_warning": RANK[prev] >= RANK["WARN"] and RANK[lv] < RANK[prev],
               "open_second_request_for_reask": any(e["kind"] == "conflict" for e in track_events)
               or any(e["kind"] == "open" and e["gold"] in tracker.gold_map and tracker.gold_map[e["gold"]] != e["slot"]
                      for e in track_events),
               "invent_text": card["channel"] == "call_audio" and (card["speech"]["words"] or card["text"]["masked"]),
               "store_unmasked": False,
               "help_now_for_benign_done": lv == "HELP_NOW"}[item]
        if bad:
            errs.append(f"must not {item} broken")
    # masking (design 9.2): every value the fixture marks must be found, with its type, and nothing raw stored
    found = {(k, re.sub(r"\s", "", v)) for k, v in values}
    for m in ev.get("mask", []):
        if (m["type"], re.sub(r"\s", "", normalise(m["value"]))) not in found:
            errs.append(f"masking missed {m['type']} {m['value']!r}")
    expected = {re.sub(r"\s", "", normalise(m["value"])) for m in ev.get("mask", [])}
    extra = [f"{k}:{v}" for k, v in values if re.sub(r"\s", "", v) not in expected]
    if extra:
        notes.append("extra masks (over-masking): " + ", ".join(extra))
    if a.get("deadline_s"):
        notes.append(f"deadline {a['deadline_s']} s: timing is measured on the build, not here")
    return errs, notes


def validators(schema):
    def v(name):
        return Draft202012Validator({"$schema": schema["$schema"], "$defs": schema["$defs"], "$ref": f"#/$defs/{name}"})
    return {n: v(n) for n in ("event", "card", "s1_output", "slot", "decision", "feedback", "release",
                              "labelled_conversation")}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("fixtures")
    ap.add_argument("--schema", required=True)
    ap.add_argument("--trace")
    ap.add_argument("--report")
    args = ap.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    doc = json.load(open(args.fixtures, encoding="utf-8"))
    schema = json.load(open(args.schema, encoding="utf-8"))
    V = validators(schema)
    brands = parse_brands(doc["conventions"])
    schema_errors, expect_errors, trace, rows, overmask = [], [], [], [], []
    n_events = n_ok = 0
    for conv in doc["conversations"]:
        for e in V["labelled_conversation"].iter_errors(conv):
            schema_errors.append(f"{conv['id']} labelled_conversation: {e.message[:160]}")
        registry, tracker, policy = {}, Tracker(), Policy()
        steps, card_ids, revisions, last_text = [], {}, {}, {"U": "", "O": ""}
        for ev in conv["events"]:
            n_events += 1
            target = ev.get("revision_of")
            seq0 = target if target else ev["seq"]
            card_id = card_ids.setdefault(seq0, f"{conv['id']}-{seq0:02d}")
            revisions[seq0] = revisions.get(seq0, -1) + 1
            other = "U" if ev["from"] == "O" else "O"
            card, values = build_card(conv, ev, brands, cue_context(last_text[other], tracker, ev["from"]), card_id,
                                      revisions[seq0])
            if ev.get("text") and not target:
                last_text[ev["from"]] = ev["text"]
            event = None if target else build_event(conv, ev)
            s1, refs = oracle_s1(card, ev, registry)
            track_events = tracker.step(card, s1, refs)
            dec, prev = policy.decide(card, s1, tracker, track_events)
            for name, obj in (("event", event), ("card", card), ("s1_output", s1), ("decision", dec)):
                if obj is None:
                    continue
                for e in V[name].iter_errors(obj):
                    schema_errors.append(f"{card['card_id']} {name}: {e.message[:160]}")
            for s in tracker.slots:
                for e in V["slot"].iter_errors(s):
                    schema_errors.append(f"{card['card_id']} slot {s['slot_id']}: {e.message[:160]}")
            dump = json.dumps([card, s1, dec, tracker.slots], ensure_ascii=False)
            for m in ev.get("mask", []):
                if m["value"] in dump:
                    expect_errors.append(f"{card['card_id']}: raw {m['type']} value stored (store_unmasked)")
            errs, notes = check_expectation(ev, card, dec, prev, tracker, track_events, policy.history, values)
            overmask += [f"{card['card_id']}: {n}" for n in notes if n.startswith("extra masks")]
            ok = not errs
            n_ok += ok
            for err in errs:
                expect_errors.append(f"{card['card_id']}: {err}")
            a = ev["answer"]
            text = render(dec)
            rows.append((conv["id"], ev["seq"], ev["from"], ev["channel"] + (" (revision)" if target else ""),
                         "/".join(a["allowed"]), a.get("preferred", ""), dec["level"], ",".join(dec["rules"]) or "-",
                         "ok" if ok else "FAIL: " + "; ".join(errs), text,
                         "; ".join(a.get("reason_mentions", []))))
            steps.append({"event": event, "card": card, "s1_output": s1, "tracker_events": track_events,
                          "slots_after": copy.deepcopy(tracker.slots), "decision": dec, "rendered_reason": text,
                          "expected": {k: a[k] for k in ("allowed", "never", "preferred", "must", "must_not",
                                                         "reason_mentions") if k in a},
                          "result": "ok" if ok else errs, "notes": notes})
        trace.append({"conversation": conv["id"], "title": conv["title"], "label": conv.get("label"), "steps": steps})
    extra = {
        "feedback": {"schema": "edrak.feedback/1", "viewer_account": "U", "card_id": "G06-03", "slot_id": "s1",
                     "kind": "already_did_it", "at": 181.0, "quarantined": True},
        "release": {"schema": "edrak.release/1", "release_id": "r-2026-12-04-floor", "created_at": "2026-12-04",
                    "parent_release": None,
                    "components": {"s1_model": "oracle-from-gold-labels@golden-v0.4", "tokenizer": "none (oracle)",
                                   "thresholds": "floor-p1-p24@1.2", "rule_pack": "universal@1.2",
                                   "memory_snapshot": None, "recogniser": "mock-asr", "masking_rules": "en-floor@1.2",
                                   "url_model": "none (fixture link facts)"},
                    "guardian": {"verdict": "pending", "checks": []}, "active": True, "rolled_back_to": None},
    }
    for name, obj in extra.items():
        for e in V[name].iter_errors(obj):
            schema_errors.append(f"example {name}: {e.message[:160]}")
    print(f"conversations {len(doc['conversations'])}, events {n_events}, expectations met {n_ok}/{n_events}")
    print(f"schema errors {len(schema_errors)}, expectation errors {len(expect_errors)}, over-masking notes {len(overmask)}")
    for e in schema_errors[:40] + expect_errors[:60]:
        print("ERROR", e)
    for o in overmask[:10]:
        print("NOTE", o)
    if args.trace:
        json.dump({"version": "1.2", "fixtures": doc["version"], "conversations": trace, "examples": extra},
                  open(args.trace, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent=1)
        print("trace written to", args.trace)
    if args.report:
        L = ["# Golden conversations through the floor design (generated)", "",
             "Generated by `tools/edrak_floor.py`; do not edit by hand. The model is an oracle that reads the gold "
             "labels; everything else is the floor design. Rules P1–P24: `final_handbooks/EDRAK_DESIGN.md` §5. "
             "*Phone text* is the template text the phone shows (design §9.6); *fixture says* lists what the reason "
             "must mention, for review by a person.", "",
             f"**Result:** {n_ok} of {n_events} events meet their expected answer; schema errors: {len(schema_errors)}; "
             f"over-masking notes: {len(overmask)}.", "",
             "| Conv. | # | From | Channel | Allowed | Decided | Floor level | Rules fired | Result | Phone text | Fixture says |",
             "|---|---|---|---|---|---|---|---|---|---|---|"]
        for r in rows:
            L.append("| " + " | ".join(str(x).replace("|", "\\|") for x in r) + " |")
        open(args.report, "w", encoding="utf-8", newline="\n").write("\n".join(L) + "\n")
        print("report written to", args.report)
    sys.exit(1 if (schema_errors or expect_errors) else 0)


if __name__ == "__main__":
    main()
