"""Live link facts for the proof of concept (URL module floor, design A3), without any network access.

What runs: parsing, registered domain, token detection, shared hosts and shorteners (from the reference code), and a
lookalike check against the protected brand list (edit distance and brand-plus-words). What does not run yet: the
PhiUSIIL lexical model and the RDAP / Safe Browsing lookups; they are marked `failed`, which is the design's own
fall-back (lexical and lookalike facts only). The link is never fetched (P17).
"""
import re
from urllib.parse import urlparse

URL_RE = re.compile(r"\b(?:https?://|www\.)[^\s<>\"']+|\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:example|com|net|org|eg|io|app|ly|me|info|xyz|top|co)(?:/[^\s<>\"']*)?", re.I)
TOKEN_RE = re.compile(r"[?&](?:session|token|sid|reset|ref|key|code|auth)\w*=", re.I)


def edit_distance(a, b):
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


HOMOGLYPHS = str.maketrans({"0": "o", "1": "l", "3": "e", "5": "s"})


def lookalike(host, brands, registered_domain):
    """Protected brand domain this host imitates, or None (an exact official domain is not a lookalike)."""
    reg = registered_domain(host)
    label = reg.split(".")[0].translate(HOMOGLYPHS).replace("rn", "m")
    for b in brands.values():
        dom = b["domain"]
        if reg == dom:
            return None
        brand_label = dom.split(".")[0]
        if label != brand_label and (brand_label in label or edit_distance(label, brand_label) <= 2):
            return dom
    return None


def first_link(text):
    m = URL_RE.search(text or "")
    return m.group(0).rstrip(".,);!") if m else None


def world_for(url, brands, registered_domain, on_shared_host):
    """The `world` block the reference card builder expects (what the URL module reports)."""
    u = url if "://" in url else "http://" + url
    p = urlparse(u)
    host = (p.hostname or "").lower()
    target = lookalike(host, brands, registered_domain)
    if target is None and on_shared_host(host):  # a protected brand on a shared host: check the first path part
        first = (p.path.strip("/").split("/") or [""])[0].lower()
        for b in brands.values():
            if b["domain"].split(".")[0] in first.replace("-", ""):
                target = b["domain"]
    return {"url": url, "has_token": bool(TOKEN_RE.search(url)), "lookalike_of": target, "domain_age_days": None,
            "reputation": "unknown", "lookups": {"domain_age": "failed", "reputation": "failed"}}
