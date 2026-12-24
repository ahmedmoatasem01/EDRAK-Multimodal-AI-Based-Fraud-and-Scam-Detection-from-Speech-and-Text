"""The EDRAK live path for one conversation (protected viewer U), built from the reference floor code.

event (I1) -> card builder with masking (I4/I5) -> model (I6: stand-in keyword rules, or the oracle on golden
replays) -> request tracker (I6b) -> policy P1-P24 (I7) -> phone text. Every object is validated against the JSON
Schema contracts v1.2, and only masked objects reach storage.
"""
import copy
import json
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)  # opus_research/
sys.path.insert(0, os.path.join(ROOT, "tools"))
import edrak_floor as F  # noqa: E402

import links  # noqa: E402
import stub_s1  # noqa: E402

SCHEMA = json.load(open(os.path.join(ROOT, "stages", "contracts", "EDRAK_CONTRACTS_v1.schema.json"), encoding="utf-8"))
GOLDEN = json.load(open(os.path.join(ROOT, "stages", "golden", "EDRAK_golden_v0.json"), encoding="utf-8"))
V = F.validators(SCHEMA)
BRANDS = F.parse_brands(GOLDEN["conventions"])
ARABIC = re.compile(r"[؀-ۿ]")
ALL_RAW = []  # every private value seen by any session (memory only; the storage audit reads it)


def language_tag(text):
    """Floor stand-in for the language-ID model (design 9.3): Arabic script -> not supported (P15)."""
    letters = [c for c in text if c.isalpha()]
    if not letters:
        return "en"
    share = sum(bool(ARABIC.match(c)) for c in letters) / len(letters)
    return "ar" if share > 0.5 else ("mixed" if share > 0.1 else "en")


class Session:
    def __init__(self, conv_id, setup, store=None, model="stub"):
        self.conv = {"id": conv_id, "setup": copy.deepcopy(setup)}
        self.store, self.model = store, model
        self.tracker, self.policy = F.Tracker(), F.Policy()
        self.registry, self.seq, self.last_text = {}, 0, {"U": "", "O": ""}
        self.card_ids, self.revisions = {}, {}
        self.t0 = time.time()
        self.raw_values = []  # private values seen this run; kept in memory only, for the storage audit (O6)
        self.schema_errors = []
        self.last_card_of = {"U": None, "O": None}

    def now(self):
        return round(time.time() - self.t0, 3)

    # ------------------------------------------------------------------ live events from the two phones
    def live_event(self, role, channel, text="", asr_conf=None):
        self.seq += 1
        t = self.now()
        ev = {"seq": self.seq, "from": role, "channel": channel, "t_s": t, "text": text or ""}
        if channel == "call_segment":
            ev.update(start_s=max(0.0, t - 3.0), end_s=t, asr_conf=float(asr_conf if asr_conf is not None else 0.92))
        if channel == "voice_note":
            ev["duration_s"] = 8.0
            if asr_conf is not None:
                ev["asr_conf"] = float(asr_conf)
        if text:
            ev["language"] = language_tag(text)
            url = links.first_link(text)
            if url:
                ev["world"] = links.world_for(url, BRANDS, F.registered_domain, F.on_shared_host)
        return self._process(ev, oracle=False)

    # ------------------------------------------------------------------ golden replay (oracle model)
    def golden_event(self, ev):
        return self._process(copy.deepcopy(ev), oracle=True)

    def _process(self, ev, oracle):
        target = ev.get("revision_of")
        seq0 = target if target else ev["seq"]
        card_id = self.card_ids.setdefault(seq0, f"{self.conv['id']}-{seq0:02d}")
        self.revisions[seq0] = self.revisions.get(seq0, -1) + 1
        other = "U" if ev["from"] == "O" else "O"
        card, values = F.build_card(self.conv, ev, BRANDS, F.cue_context(self.last_text[other], self.tracker, ev["from"]),
                                    card_id, self.revisions[seq0])
        if ev.get("text") and not target:
            self.last_text[ev["from"]] = ev["text"]
        self.raw_values += [v for _, v in values]
        ALL_RAW.extend(v for _, v in values)
        event = None if target else F.build_event(self.conv, ev)
        t_model = time.perf_counter()
        if oracle:
            s1, refs = F.oracle_s1(card, ev, self.registry)
        else:
            s1, refs = stub_s1.read_card(card, ev["from"])
        s1["latency_ms"] = round((time.perf_counter() - t_model) * 1000, 3)
        track_events = self.tracker.step(card, s1, refs)
        dec, prev = self.policy.decide(card, s1, self.tracker, track_events)
        self.last_card_of[ev["from"]] = card_id
        errors = []
        for name, obj in (("event", event), ("card", card), ("s1_output", s1), ("decision", dec)):
            if obj is not None:
                errors += [f"{name}: {e.message[:140]}" for e in V[name].iter_errors(obj)]
        for s in self.tracker.slots:
            errors += [f"slot {s['slot_id']}: {e.message[:140]}" for e in V["slot"].iter_errors(s)]
        self.schema_errors += errors
        result = {"event": event, "card": card, "s1_output": s1, "tracker_events": track_events,
                  "slots": copy.deepcopy(self.tracker.slots), "decision": dec, "text": F.render(dec),
                  "previous_level": prev, "schema_errors": errors}
        if oracle and "answer" in ev:
            errs, _ = F.check_expectation(ev, card, dec, prev, self.tracker, track_events, self.policy.history, values)
            result["expected"] = {"allowed": ev["answer"]["allowed"], "preferred": ev["answer"].get("preferred"),
                                  "ok": not errs, "errors": errs}
        if self.store:
            self.store.save(self.conv["id"], card, s1, dec, self.tracker.slots)
        return result

    # ------------------------------------------------------------------ feedback (I8)
    def feedback(self, kind, slot_id=None, card_id=None):
        fb = {"schema": "edrak.feedback/1", "viewer_account": "U", "card_id": card_id or self.last_card_of["O"] or "none",
              "slot_id": slot_id, "kind": kind, "at": self.now(), "quarantined": True}
        errors = [f"feedback: {e.message[:140]}" for e in V["feedback"].iter_errors(fb)]
        self.schema_errors += errors
        if self.store:
            self.store.save_feedback(self.conv["id"], fb)
        if kind != "already_did_it":
            return {"feedback": fb, "decision": None, "schema_errors": errors}
        # "I already did it" is the app-side evidence for done (A0.6): the request becomes done, the policy re-runs
        now = self.now()
        hit = [s for s in self.tracker.slots if s["status"] in ("pending", "dropped")
               and (slot_id is None or s["slot_id"] == slot_id)]
        for s in hit[-1:] if slot_id is None else hit:
            s["status"], s["status_at"] = "done", now
        self.seq += 1
        ev = {"seq": self.seq, "from": "U", "channel": "chat", "t_s": now, "text": ""}
        card, _ = F.build_card(self.conv, ev, BRANDS, "", f"{self.conv['id']}-fb{self.seq:02d}", 0)
        s1, _ = stub_s1.read_card(card, "U")
        dec, prev = self.policy.decide(card, s1, self.tracker, [])
        return {"feedback": fb, "decision": dec, "text": F.render(dec), "slots": copy.deepcopy(self.tracker.slots),
                "previous_level": prev, "schema_errors": errors}


def golden_list():
    return [{"id": c["id"], "title": c["title"], "events": len(c["events"])} for c in GOLDEN["conversations"]]


def golden_conv(gid):
    return next(c for c in GOLDEN["conversations"] if c["id"] == gid)
