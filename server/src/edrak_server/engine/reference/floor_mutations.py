"""Mutation test for the floor policy: does every rule have a golden conversation that fails without it?

Each mutation switches off or bends one rule in tools/edrak_floor.py (in memory; the file is never changed) and
re-runs the golden conversations. A mutation that is CAUGHT makes at least one expectation fail; one that SURVIVES
means no golden conversation depends on that rule. Run it after every change to the policy or the fixtures.

Usage, from opus_research/:
  python -I tools/floor_mutations.py stages/golden/EDRAK_golden_v0.json stages/contracts/EDRAK_CONTRACTS_v1.schema.json
Exit code 1 if the unmutated run fails, a mutation no longer applies, or a mutation outside KNOWN_SURVIVORS survives.
"""
import contextlib
import io
import sys
import types

NL = "\n"
MUTATIONS = [
    ("P1 move-channel treated as risky", 'PRECURSOR = {"MOVE_CHANNEL"}', 'PRECURSOR = set()'),
    ("P2 medium link gives no CAUTION", '("WARN" if slot_risk == "high" else "CAUTION")',
     '("WARN" if slot_risk == "high" else "SAFE")'),
    ("P2 shared hosts ignored", 'shared = on_shared_host(link["host"])', 'shared = False'),
    ("P3 pressure from any later message", 'elif t == "RISKY" and (info["pressure"] or info["claim"]',
     'elif t == "RISKY" and (info["pressure"] or bool(PUSH & run) or info["claim"]'),
    ("P4 rule pack off", 'def never_legit(slot, info):' + NL + '    """P4."""',
     'def never_legit(slot, info):' + NL + '    """P4."""' + NL + '    return None'),
    ("P4 checked after the marketing exemption", 'why = "P8"' + NL + '            elif nl:',
     'why = "P8"' + NL + '            elif info["marketing"] and slot_risk == "low" and recent_risk == "low":' + NL
     + '                why = "P7"' + NL + '            elif nl:'),
    ("P5 pressure ignored", 'info["pressure"] or info["claim"] or', 'info["claim"] or'),
    ("P5 organisation claim ignored", 'info["pressure"] or info["claim"] or', 'info["pressure"] or'),
    ("P6 verified business ignored", 'elif c["verified_business"] and all(', 'elif False and all('),
    ("P7 marketing ignored", 'elif info["marketing"] and slot_risk == "low" and recent_risk == "low":' + NL
     + '                why = "P7"' + NL + '            elif t == "RISKY"',
     'elif False:' + NL + '                why = "P7"' + NL + '            elif t == "RISKY"'),
    ("P8 in-person cash treated as remote", 'if a in MONEY_ACTIONS and slot["means"] == "IN_PERSON":' + NL
     + '        return "NONE"', 'if False:' + NL + '        return "NONE"'),
    ("P9 known-contact cap off", 'if elig == "WARN" and known and', 'if False and known and'),
    ("P10 HELP NOW for any done request", '.get(s["max_level"], "SAFE")', '.get(s["max_level"], "HELP_NOW")'),
    ("P10 a done CAUTION drops to SAFE", '{"WARN": "HELP_NOW", "CAUTION": "CAUTION"}', '{"WARN": "HELP_NOW"}'),
    ("P10 a withdrawn WARN drops to SAFE",
     '"CAUTION" if s["max_level"] == "WARN" and now - s["status_at"] <= EPISODE_S else "SAFE"', '"SAFE"'),
    ("P10 done cannot follow a withdrawal", 'upd["object_type"], ("pending", "dropped"))',
     'upd["object_type"], ("pending",))'),
    ("P12 every ask opens a new request", 'if hit:' + NL + '                slot, kind = hit[0], "reask"',
     'if False:' + NL + '                slot, kind = hit[0], "reask"'),
    ("P13 early tip off", '"P13" not in self.flags:' + NL + '            self.flags["P13"]',
     'False:' + NL + '            self.flags["P13"]'),
    ("P14 name match off", 'if from_o and c["name_matches_saved_contact"] and "P14" not in self.flags:', 'if False:'),
    ("P15 language rule off", 'SUPPORTED_LANGUAGES = {"en", "mixed"}',
     'SUPPORTED_LANGUAGES = {"en", "mixed", "arz-Arab", "arz-Latn"}'),
    ("P16 move-channel CAUTION off", 'elif t == "PRECURSOR" and c["new_contact"]:', 'elif False:'),
    ("P20 unclear words ignored", 'if elig == "WARN" and info["uncertain"]:', 'if False:'),
    ("P21 handed-over secrets ignored", 'if card["sender_role"] == "U" and handed and not quoted and', 'if False and'),
    ("P21 only from WARN", 'and not quoted and RANK[self.prev_level] >= RANK["CAUTION"]',
     'and not quoted and RANK[self.prev_level] >= RANK["WARN"]'),
    ("P21 ignores quoted codes", 'and handed and not quoted and', 'and handed and'),
    ("P23 calm new-contact ask gets nothing", 'elif t == "RISKY" and c["new_contact"]:' + NL
     + '                elig, why = "CAUTION", "P23"', 'elif False:' + NL + '                elig, why = "CAUTION", "P23"'),
    ("P24 window of 10 s instead of 48 h", "EPISODE_S = 48 * 3600", "EPISODE_S = 10"),
    ("card revisions ignored",
     'self.card_links[cid], self.card_time[cid], self.card_from[cid] = card["links"], now, card["sender_role"]',
     'self.card_links.setdefault(cid, card["links"]); self.card_time.setdefault(cid, now); '
     'self.card_from.setdefault(cid, card["sender_role"])'),
    ("no full-screen card when a call starts at WARN",
     'call_alert = self.in_call and RANK[level] >= RANK["WARN"] and not self.call_alerted', 'call_alert = False'),
    ("masking off", 'masked, masks, values = mask_text(raw, prev_other, speech_channel) if raw else ("", [], [])',
     'masked, masks, values = (raw, [], []) if raw else ("", [], [])'),
    ("masking ignores the previous message's cue", ' or re.search(CUES["OTP"], prev_other or "", re.I)', ''),
    # v1.0.3 (found by the proof of concept): bare replies to PIN and access-ID requests; G27 and G28 need them
    ("masking ignores a PIN request before a bare reply", 'if re.search(r"(?i)\\bpin\\b", prev_other or ""):', 'if False:'),
    ("masking ignores an access-ID request before a bare reply",
     ' or re.search(CUES["ACCESS_ID"], prev_other or "", re.I)', ''),
    ("masking ignores secret requests still open (v1.0.4)",
     'if sender == "U" and s["status"] == "pending" and s["object_type"] in SECRET_CUE]',
     'if False]'),
]
KNOWN_SURVIVORS = set()  # every rule has a golden conversation that fails without it


def run(src, argv):
    m = types.ModuleType("floor_mutant")
    exec(compile(src, "floor_mutant", "exec"), m.__dict__)
    sys.argv = argv
    buf, code = io.StringIO(), 0
    with contextlib.redirect_stdout(buf):
        try:
            m.main()
        except SystemExit as e:
            code = e.code or 0
    lines = buf.getvalue().splitlines()
    summary = next((ln for ln in lines if ln.startswith("conversations")), "?")
    first = next((ln[6:] for ln in lines if ln.startswith("ERROR")), "")
    return code, summary, first


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    fixtures, schema = sys.argv[1], sys.argv[2]
    src = open("tools/edrak_floor.py", encoding="utf-8").read()
    argv = ["edrak_floor.py", fixtures, "--schema", schema]
    code, summary, first = run(src, argv)
    print(f"{'unmutated':46s} {'ok' if code == 0 else 'FAILS'} | {summary}")
    bad = code != 0
    caught = 0
    for name, old, new in MUTATIONS:
        if src.count(old) != 1:
            print(f"{name:46s} cannot apply (the code changed): update this mutation")
            bad = True
            continue
        code, summary, first = run(src.replace(old, new), argv)
        state = "CAUGHT" if code else "survived"
        caught += bool(code)
        print(f"{name:46s} {state:8s} | {summary.split(', ')[-2] if ', ' in summary else summary} | {first[:80]}")
        if not code and name not in KNOWN_SURVIVORS:
            bad = True
    print(f"caught {caught} of {len(MUTATIONS)}; known survivors: {', '.join(sorted(KNOWN_SURVIVORS)) or 'none'}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
