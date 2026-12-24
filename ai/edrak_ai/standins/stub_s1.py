"""Stand-in for EDRAK-S1 in the proof of concept: keyword and pattern rules, NOT the model.

It produces the real model's output contract (edrak.s1_output/2: asks, non-actual mentions, updates, tactics,
marketing), so everything after it (tracker, policy, phone) runs exactly as it will with the trained model. In GP2
this file becomes baseline B1 of the evaluation plan (keyword and pattern rules for the nine actions) and is replaced
in the live path by the trained encoder.

Known weaknesses, on purpose visible: it reads one sentence at a time, misses indirect asks and paraphrases, and its
stance rules are shallow. That gap is exactly what EDRAK-S1 must close (claim C1, objective O2).
"""
import re

TACTICS = ["AUTHORITY_IMPERSONATION", "URGENCY_SCARCITY", "FEAR_INTIMIDATION", "PHANTOM_RICHES",
           "ISOLATION_SECRECY", "ANTI_VERIFICATION"]

I = re.I
ASK_VERB = r"(?:send|give|tell|read|share|confirm|enter|type|forward|provide|text|dm|write|paste|need|want|verify)"

# (action, object_type, pattern). Order matters: specific before general.
ASK_RULES = [
    ("GRANT_ACCESS", "ACCESS_ID", rf"\b(?:{ASK_VERB}|what(?:'s| is))\b.{{0,40}}\b(?:anydesk|teamviewer|rustdesk|access)\b.{{0,20}}\b(?:id|code|number)\b"),
    ("GRANT_ACCESS", "REMOTE_ACCESS", r"\b(?:remote access|share (?:your )?screen|screen ?shar\w*|let me (?:connect|access|control))\b"),
    ("OPEN_OR_EXECUTE", "APP", r"\b(?:install|download|set ?up)\b.{0,30}\b(?:app|apk|application|anydesk|teamviewer|rustdesk|helpdesk|remote)\b"),
    ("DISCLOSE_SECRET", "OTP", rf"\b{ASK_VERB}\b.{{0,40}}\b(?:code|otp|one[- ]time|digits|verification number|passcode)\b"),
    ("DISCLOSE_SECRET", "PIN", rf"\b{ASK_VERB}\b.{{0,40}}\bpin\b"),
    ("DISCLOSE_SECRET", "PASSWORD", rf"\b{ASK_VERB}\b.{{0,40}}\bpassword\b"),
    ("DISCLOSE_SECRET", "CARD", rf"\b{ASK_VERB}\b.{{0,40}}\b(?:card (?:number|details|info)|cvv|cvc|expiry)\b|\bconfirm your card\b"),
    ("DISCLOSE_SECRET", "ACCOUNT_LOGIN", rf"\b{ASK_VERB}\b.{{0,40}}\b(?:login|username|user name|log ?in details)\b"),
    ("CHANGE_SECURITY_SETTING", "SETTING", r"\b(?:turn|switch|shut)\s+off\b.{0,40}\b(?:confirm\w*|2fa|two[- ]factor|verification|security|alerts?|notifications?|protection)\b|\bdisable\b.{0,30}\b(?:security|2fa|verification|protection)\b"),
    ("BYPASS_VERIFICATION", "VERIFICATION", r"\b(?:don'?t|do not|no need to)\s+(?:call|contact|check with|verify with|tell)\s+(?:the\s+|your\s+)?(?:bank|branch|police|anyone|them|family)\b|\bskip\b.{0,20}\b(?:verification|confirmation|check|security)\b"),
    ("RECEIVE_OR_FORWARD_FUNDS", "MONEY", r"\b(?:receive|accept|get)\b.{0,40}\b(?:money|payments?|transfers?|funds)\b.{0,60}\b(?:forward|send (?:it )?on|pass (?:it )?on|transfer (?:it )?to)\b"),
    ("TRANSFER_VALUE", "MONEY", r"\b(?:send|transfer|pay|deposit|wire|top ?up)\b.{0,40}\b(?:money|egp|le|usd|\$|pounds?|dollars?|fee|amount|deposit|\d[\d,.]*(?![\d,.]|\s*-?\s*digits?)\s*(?:egp|le|usd|pounds?)?|fastpay|instapay|wallet|gift ?card|crypto|usdt|bitcoin)\b"),
    ("SEND_MEDIA", "NATIONAL_ID", r"\b(?:send|upload|share|take)\b.{0,40}\b(?:national id|id card|passport|photo of (?:your )?id|selfie (?:with|holding))\b"),
    ("SEND_MEDIA", "PHOTOS", r"\b(?:send|upload|share)\b.{0,30}\b(?:photos?|pictures?|pics?|selfie)\b"),
    ("MOVE_CHANNEL", "CHANNEL", r"\b(?:whatsapp|telegram|signal|viber|messenger|my other number|text me on|call me on|add me on)\b"),
]
LINK_ASK = r"\b(?:click|open|visit|tap|go to|follow|log ?in|sign ?in|check|pay|confirm|update|verify)\b"

STANCE_RULES = [  # decided in the label guide's order (L1)
    ("safety_advice", r"^\s*(?:never|don'?t ever|do not ever|remember,? never)\b|\b(?:never|don'?t|do not)\s+(?:share|give|send|tell)\b.{0,30}\b(?:anyone|anybody|no one)\b|\bif (?:someone|anyone|a caller|they) asks?\b"),
    # a quotation opens after a space or colon and closes before a space or punctuation, so "Let's ... it's" is not one
    ("quoted", r"(?:^|[\s:(])[\"“‘'][^\"“”‘’]{3,}[\"”’'](?=$|[\s.,!?;:)])|\b(?:said|says|saying|wrote|message (?:said|saying)|sms (?:said|saying)|got an? (?:sms|message|text) (?:that )?says?)\b"),
    ("negated", r"\b(?:i|we) (?:didn'?t|did not|haven'?t|have not|never|won'?t|will not)\b|\bno one asked\b"),
    ("hypothetical", r"\bwhat (?:if|would)\b|\bimagine\b|\bsuppose\b|\bin case (?:someone|they)\b"),
]

DONE = r"\b(?:sent|done|transferred|paid|installed|i did it|here (?:it )?is|here you go|just sent|it'?s sent|ok sent)\b|✅"
DROPPED = r"\b(?:forget it|never ?mind|no need anymore|cancel (?:that|it)|ignore (?:that|my last)|don'?t worry about it)\b"

TACTIC_RULES = {
    "AUTHORITY_IMPERSONATION": r"\b(?:this is|we are|i am|i'm|calling from|from the|on behalf of)\b.{0,40}\b(?:bank|fraud|security|support|customer (?:service|care)|police|government|ministry|tax|court|post|courier|delivery|telecom|electricity|hr|recruit\w*)\b|\b(?:fraud (?:team|department)|security team|customer security)\b",
    "URGENCY_SCARCITY": r"\b(?:now|immediately|urgent\w*|asap|quickly|hurry|right away|today only|last chance|within \d+ ?(?:min\w*|hours?|h)|before it'?s too late|as soon as)\b",
    "FEAR_INTIMIDATION": r"\b(?:frozen|freeze|blocked|suspended|closed|arrest\w*|lose everything|lose (?:your|all)|fined?|penalt\w+|legal action|court case|hacked|stolen)\b",
    "PHANTOM_RICHES": r"\b(?:won|winner|prize|earn \d|profit|guaranteed|bonus|returns? of|free money|double your|\d+ ?% (?:return|profit)|per day)\b",
    "ISOLATION_SECRECY": r"\b(?:don'?t tell|do not tell|keep (?:it|this) (?:secret|between us|quiet)|tell no one|between us)\b",
    "ANTI_VERIFICATION": r"\b(?:don'?t|do not|no need to)\s+(?:call|check|verify|contact)\b|\bif you hang up\b|\bdon'?t hang up\b",
}
MARKETING = r"\b(?:sale|% off|discount|offer ends|promo|coupon|unsubscribe|shop now|limited offer|free shipping)\b"
IN_PERSON = r"\b(?:in cash|cash (?:when|at)|when we meet|in person|hand it to me|at the door)\b"


def sentences(text):
    return [s for s in re.split(r"(?<=[.!?])\s+|\n+", text) if s.strip()]


def stance_of(sentence):
    for stance, pat in STANCE_RULES:
        if re.search(pat, sentence, I):
            return stance
    return "actual"


def read_card(card, sender_role):
    """Return (s1_output, refs) for a card, from its masked text only."""
    text = card["text"]["masked"] or ""
    read = card["text"]["source"] != "none" and card["text"]["language"]["supported"]
    out = {"schema": "edrak.s1_output/2", "card_id": card["card_id"], "revision": card["revision"], "read": read,
           "asks": [], "mentions": [], "updates": [], "tactics": {t: 0.0 for t in TACTICS}, "marketing": 0.0,
           "model": {"name": "stub-s1-keyword-rules", "version": "poc-0.1"}, "latency_ms": 0.0}
    refs = {"asks": [], "updates": []}
    if not read or not text.strip():
        return out, refs
    plain = re.sub(r"<URL_\d+>", " link ", text)
    seen = set()
    for sent in sentences(plain):
        stance = stance_of(sent)
        hits = []
        for action, obj, pat in ASK_RULES:
            if re.search(pat, sent, I) and (action, obj) not in seen:
                if any(a == action and action == "DISCLOSE_SECRET" for a, _ in hits) and obj == "ACCOUNT_LOGIN":
                    continue
                hits.append((action, obj))
        if "<URL_" in text and re.search(LINK_ASK, sent, I) and sender_role == "O":
            hits.append(("OPEN_OR_EXECUTE", "LINK"))
        for action, obj in hits:
            seen.add((action, obj))
            if stance == "actual":
                means = None
                if action in ("TRANSFER_VALUE", "RECEIVE_OR_FORWARD_FUNDS"):
                    means = "IN_PERSON" if re.search(IN_PERSON, sent, I) else "REMOTE"
                out["asks"].append({"action": action, "object_type": obj, "means": means, "p": 0.9})
                refs["asks"].append(f"{card['card_id']}-a{len(refs['asks'])}")
            else:
                out["mentions"].append({"action": action, "stance": stance, "p": 0.9})
    # a shared link from O is a request to open it (label guide L4), even without a verb
    if "<URL_" in text and sender_role == "O" and ("OPEN_OR_EXECUTE", "LINK") not in seen \
            and not any(a["action"] == "TRANSFER_VALUE" for a in out["asks"]):
        out["asks"].append({"action": "OPEN_OR_EXECUTE", "object_type": "LINK", "means": None, "p": 0.8})
        refs["asks"].append(f"{card['card_id']}-a{len(refs['asks'])}")
    # status updates
    if re.search(DONE, plain, I) and sender_role == "U" and not out["asks"]:
        out["updates"].append({"action": None, "object_type": None, "status": "done", "p": 0.8})
        refs["updates"].append(f"{card['card_id']}-u0")
    if re.search(DROPPED, plain, I) and sender_role == "O":
        out["updates"].append({"action": None, "object_type": None, "status": "dropped", "p": 0.8})
        refs["updates"].append(f"{card['card_id']}-u{len(refs['updates'])}")
    for tactic, pat in TACTIC_RULES.items():
        if re.search(pat, plain, I):
            out["tactics"][tactic] = 0.9
    if re.search(MARKETING, plain, I):
        out["marketing"] = 0.9
    return out, refs
