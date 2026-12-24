"""Analysis store for the proof of concept (design section 6): masked objects only.

The design names PostgreSQL; the proof of concept uses SQLite with the same tables so it runs with no server. Raw
message text never enters this store: raw content lives only in the in-memory delivery queue until it is delivered.
"""
import json
import re
import sqlite3
import threading

TABLES = {
    "cards": "card_id TEXT, revision INTEGER, conversation_id TEXT, body TEXT",
    "s1_outputs": "card_id TEXT, revision INTEGER, conversation_id TEXT, body TEXT",
    "decisions": "card_id TEXT, revision INTEGER, conversation_id TEXT, level TEXT, body TEXT",
    "slots": "conversation_id TEXT, slot_id TEXT, body TEXT, PRIMARY KEY (conversation_id, slot_id)",
    "feedback": "conversation_id TEXT, kind TEXT, body TEXT",
}


class Store:
    def __init__(self, path):
        self.db = sqlite3.connect(path, check_same_thread=False)
        self.lock = threading.Lock()
        with self.lock:
            for name, cols in TABLES.items():
                self.db.execute(f"CREATE TABLE IF NOT EXISTS {name} ({cols})")
            self.db.commit()

    def save(self, conv_id, card, s1, dec, slots):
        with self.lock:
            self.db.execute("INSERT INTO cards VALUES (?,?,?,?)", (card["card_id"], card["revision"], conv_id, json.dumps(card)))
            self.db.execute("INSERT INTO s1_outputs VALUES (?,?,?,?)", (card["card_id"], card["revision"], conv_id, json.dumps(s1)))
            self.db.execute("INSERT INTO decisions VALUES (?,?,?,?,?)",
                            (card["card_id"], card["revision"], conv_id, dec["level"], json.dumps(dec)))
            for s in slots:
                self.db.execute("INSERT OR REPLACE INTO slots VALUES (?,?,?)", (conv_id, s["slot_id"], json.dumps(s)))
            self.db.commit()

    def save_feedback(self, conv_id, fb):
        with self.lock:
            self.db.execute("INSERT INTO feedback VALUES (?,?,?)", (conv_id, fb["kind"], json.dumps(fb)))
            self.db.commit()

    def audit(self, raw_values):
        """O6 check: is any raw private value (or its digits) anywhere in the store?"""
        found = []
        with self.lock:
            dump = "\n".join(row[0] for t in TABLES for row in self.db.execute(f"SELECT body FROM {t}"))
        for v in set(raw_values):
            d = "".join(ch for ch in v if ch.isdigit())  # exact value, or its digits as a standalone run
            if v in dump or (len(d) >= 4 and re.search(rf"(?<![\d.]){d}(?![\d.])", dump)):
                found.append(v)
        with self.lock:
            counts = {t: self.db.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0] for t in TABLES}
        return {"values_checked": len(set(raw_values)), "raw_values_found": len(found), "rows": counts}
