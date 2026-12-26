"""Live links (design A3 and task 6.2): every address in a message, the site behind it, and whether it copies a name.

It only reads the letters of an address. Nothing here opens, fetches or resolves one (P17). The address itself stays in
`Link.address`, in memory only: a card stores the host and the site, never the path.
"""

import json
import re
import unicodedata
from collections.abc import Iterable, Iterator, Mapping
from dataclasses import dataclass, field, replace
from pathlib import Path
from typing import Any, Literal
from urllib.parse import unquote, urlsplit

from edrak_ai.interfaces import LinkModel
from publicsuffixlist import PublicSuffixList

from .reference.edrak_floor import MULTI_TENANT, SHORTENERS

VERSION = "links-live@1.0"
BRANDS_FILE = Path(__file__).parents[3] / "data" / "protected_brands.json"
YOUNG_DAYS = 30  # P2

Lookup = Literal["done", "pending", "failed"]

# "vercel.app" and not "foo.vercel.app": the registry knows only the first one, and the age is asked there.
_SUFFIXES = PublicSuffixList(only_icann=True)

# More places where anybody gets a page or a short address in a minute. The first ones are in the rule pack.
_SHARED = frozenset(MULTI_TENANT) | {
    "canva.site",
    "framer.app",
    "godaddysites.com",
    "herokuapp.com",
    "jotform.com",
    "notion.site",
    "onrender.com",
    "r2.dev",
    "replit.app",
    "square.site",
    "strikingly.com",
    "surge.sh",
    "webflow.io",
    "wordpress.com",
    "workers.dev",
}
_SHORT = frozenset(SHORTENERS) | {"bit.do", "lnkd.in", "s.id", "shorturl.asia", "tny.im", "v.gd", "qr.ae"}


# --- 1. Finding -------------------------------------------------------------------------------------------------------
_INVISIBLE = "\u00ad\u200b-\u200f\u2060-\u2064\ufeff"
_DOT = "[.\u3002\uff0e\uff61]"
_LABEL = rf"[^\W_](?:[\w{_INVISIBLE}-]{{0,62}})"
_WITH_SCHEME = re.compile(rf"https?://[^\s<>\"\u202a-\u202e\u2066-\u2069]+|(?<![\w@])www{_DOT}[^\s<>\"]+", re.I)
_BARE = re.compile(
    rf"(?<![\w@.\u3002/-])((?:{_LABEL}{_DOT}){{1,8}}[^\W\d_](?:[^\W_]|-){{1,23}})(?::\d{{1,5}})?(?![\w@-])"
    rf"([/?#][^\s<>\"]*)?",
    re.I,
)
_END_OF_SENTENCE = ".,;:!?\u060c\u061b\u061f'\u2019\u201d\u00bb*_"
_PAIRS = {")": "(", "]": "[", "}": "{"}
# An address without "https://", "www." and path is one only with these endings. Others are English words, and "call.me"
# or "do it.so" is a missing space.
_CLEAR_ENDINGS = frozenset(
    """
    com net org info biz io eg sa ae kw qa jo uk de fr ru cn tk ml ga cf gq online site website shop store xyz top club
    live app dev link click tech space fun vip bank finance support help services center cloud digital email money pro
    example
    """.split()
)


def _without_end(address: str) -> str:
    """Without the end of the sentence that touches it. A bracket goes only when it was opened outside."""
    while address:
        last = address[-1]
        if last in _END_OF_SENTENCE or (last in _PAIRS and address.count(last) > address.count(_PAIRS[last])):
            address = address[:-1]
        else:
            break
    return address


def spans(text: str) -> list[tuple[int, int]]:
    """Where the addresses stand, in order."""
    found: list[tuple[int, int]] = []
    for m in _WITH_SCHEME.finditer(text):
        address = _without_end(m.group(0))
        if len(re.sub(r"(?i)^https?://", "", address)) > 1:
            found.append((m.start(), m.start() + len(address)))
    for m in _BARE.finditer(text):
        if any(m.start() < b and a < m.end() for a, b in found):
            continue
        host = _clean_host(m.group(1))
        ending = host.rpartition(".")[2]
        known = ending == "example" or _SUFFIXES.publicsuffix(_ascii(host), accept_unknown=False) is not None
        if known and (m.group(2) or ending in _CLEAR_ENDINGS):
            found.append((m.start(), m.start() + len(_without_end(m.group(0)))))
    return sorted(found)


# --- 2. The parts of an address ---------------------------------------------------------------------------------------
def _clean_host(host: str) -> str:
    """Small letters, one kind of dot, nothing invisible, and `xn--` names as they are read."""
    host = unicodedata.normalize("NFKC", re.sub(f"[{_INVISIBLE}]", "", host))
    host = re.sub(_DOT, ".", host).lower().strip(".")
    labels = []
    for label in host.split("."):
        if label.startswith("xn--"):
            try:
                label = label[4:].encode("ascii").decode("punycode")
            except UnicodeError:
                pass
        labels.append(label)
    return ".".join(labels)


def _ascii(host: str) -> str:
    """The way a host is stored and asked for: other letters become `xn--` again."""
    out = []
    for label in host.split("."):
        try:
            label.encode("ascii")
        except UnicodeEncodeError:
            label = "xn--" + label.encode("punycode").decode("ascii")
        out.append(label)
    return ".".join(out)


def site_of(host: str) -> str:
    """The part somebody registered: `bank.com.eg` of `www.bank.com.eg`. An IP address is its own site."""
    host = _ascii(host)
    if re.fullmatch(r"[\d.]+|\[?[0-9a-f:]+\]?", host):
        return host
    return _SUFFIXES.privatesuffix(host) or host


@dataclass(frozen=True)
class _Address:
    host: str
    before_at: str = field(repr=False)
    path: str = field(repr=False)
    tricked: bool
    query: str = field(repr=False)


def _parts(address: str) -> _Address:
    with_scheme = address if re.match(r"(?i)https?://", address) else f"http://{address}"
    # Browsers read "\" as "/", so "https://evil.example\@bank.example" goes to the first one.
    with_scheme = with_scheme.replace("\\", "/")
    try:
        split = urlsplit(with_scheme)
        netloc, path, query = split.netloc, split.path, f"{split.query}&{split.fragment}"
    except ValueError:
        netloc, _, path = with_scheme.split("://", 1)[1].partition("/")
        query = ""
    before, _, host = netloc.rpartition("@")
    host = unquote(host)
    if not host.startswith("["):
        host = re.sub(r":\d*$", "", host)
    return _Address(_clean_host(host), unquote(before), unquote(path), "\\" in address, unquote(query))


_TOKEN_NAME = re.compile(r"(?:^|&)(?:\w*_)?(?:session|token|sid|reset|ref|key|code|auth|otp|sig|signature)\w*=", re.I)


def _has_token(address: _Address) -> bool:
    """Whether the address belongs to one person: a session, a reset, a reference."""
    if _TOKEN_NAME.search(address.query):
        return True
    values = [part.rpartition("=")[2] for part in address.query.split("&")]
    if any(len(v) >= 6 and re.search(r"\d", v) and re.search(r"[A-Za-z]", v) for v in values):
        return True
    parts = address.path.split("/")
    return any(
        len(p) >= 12
        and re.search(r"\d", p)
        and re.fullmatch(r"[A-Za-z0-9_-]*[A-Za-z][\w-]*", p)
        and not re.fullmatch(r"(?:[a-z]+|\d+)(?:[-_](?:[a-z]+|\d+))*", p)
        for p in parts
    )


# --- 3. Look-alikes ---------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Brand:
    name: str
    key: str
    sites: tuple[str, ...]

    @property
    def site(self) -> str:
        return self.sites[0]


def load_brands(path: Path = BRANDS_FILE) -> tuple[Brand, ...]:
    rows = json.loads(path.read_text("utf-8"))["brands"]
    return tuple(Brand(r["name"], r["key"].lower(), tuple(_ascii(_clean_host(s)) for s in r["sites"])) for r in rows)


# Letters of other scripts and digits that look like Latin letters. NFKD has taken the accents off before.
_SAME_LOOK = str.maketrans(
    dict(
        zip(
            "\u0430\u0435\u043e\u0440\u0441\u0443\u0445\u0456\u0458\u0455\u0501\u051b\u04bb\u0432\u043a\u043c\u043d\u0442"
            "\u03b1\u03b5\u03bf\u03c1\u03c5\u03bd\u03b9\u03ba\u03c4\u0131\u0142\u0111\u00f8\u0261",
            "aeopcyxijsdqhbkmhtaeopuviktildog",
            strict=True,
        )
    )
)
_DIGIT_LOOK = str.maketrans("01358", "oiesb")


def plain_letters(text: str) -> str:
    """Accents and other scripts away: what the eye reads."""
    plain = unicodedata.normalize("NFKD", text.lower())
    return "".join(c for c in plain if not unicodedata.combining(c)).translate(_SAME_LOOK)


def look_of(text: str) -> str:
    """One form for everything that looks alike. Only to compare with another `look_of`."""
    return plain_letters(text).translate(_DIGIT_LOOK).replace("l", "i").replace("rn", "m").replace("vv", "w")


def _distance(a: str, b: str, most: int) -> int:
    """Typing mistakes between two words; two letters in the wrong order are one."""
    if abs(len(a) - len(b)) > most:
        return most + 1
    before: list[int] = []
    last = list(range(len(b) + 1))
    for i, one in enumerate(a, 1):
        row = [i]
        for j, two in enumerate(b, 1):
            cost = min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (one != two))
            if i > 1 and j > 1 and one == b[j - 2] and a[i - 2] == two:
                cost = min(cost, before[j - 2] + 1)
            row.append(cost)
        before, last = last, row
    return last[-1]


def _copies(label: str, brand: str) -> bool:
    """Whether one part of an address, such as `horizonbank-verify`, shows the name of a brand."""
    words = [w for w in re.split(r"[^\w]|_", label) if w]
    if len(brand) <= 4:
        # `cnn.com` is not `cib.com`: a short name counts only when it stands there exactly, as a word.
        return plain_letters(label) == brand or (len(brand) >= 3 and brand in map(plain_letters, words))
    whole, name = look_of("".join(words)), look_of(brand)
    if name in whole:
        return True
    mistakes = 1 if len(brand) < 8 else 2
    return any(_distance(part, name, mistakes) <= mistakes for part in {whole, *map(look_of, words)})


def _copied(address: _Address, site: str, brands: Iterable[Brand]) -> str | None:
    """The official site whose name this address shows without being it."""
    brands = tuple(brands)
    if any(site in brand.sites for brand in brands):
        return None
    ending = _SUFFIXES.publicsuffix(site) or ""
    first = site.removesuffix(f".{ending}") if ending != site else site
    front = _ascii(address.host).removesuffix(site).strip(".")
    labels = [first, *(label for label in reversed(front.split(".")) if label and label != "www")]
    labels = [_clean_host(label) for label in labels]
    # A name in front of "@" is no site at all, but people read it as one.
    labels += [part for part in re.split(r"[.:@/]", address.before_at) if part]
    if on_shared_host(address.host) or address.tricked:
        labels += [part for part in address.path.split("/") if part][:3]
    for label in labels:
        for brand in brands:
            for own in brand.sites:
                name = own.split(".")[0].replace("-", "")
                if _copies(label, name):
                    return brand.site
    return None


def on_shared_host(host: str) -> bool:
    return any(host == shared or host.endswith(f".{shared}") for shared in _SHARED)


# --- 4. One link ------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Link:
    start: int
    end: int
    address: str = field(repr=False)
    host: str
    site: str
    has_token: bool
    lookalike_of: str | None
    lexical_risk: float | None = None
    age_days: int | None = None
    reputation: Literal["listed", "not_listed", "unknown"] = "unknown"
    age_lookup: Lookup = "pending"
    reputation_lookup: Lookup = "pending"

    @property
    def risk(self) -> Literal["low", "medium", "high"]:
        """P2, as the rule pack has it, with the longer lists above."""
        young = self.age_days is not None and self.age_days < YOUNG_DAYS
        shared = on_shared_host(self.host)
        if self.reputation == "listed" or (self.lookalike_of and (young or shared)):
            return "high"
        if self.lookalike_of or young or shared or self.site in _SHORT:
            return "medium"
        return "low"

    def later(self, **facts: Any) -> "Link":
        """The same link with facts that came in later (task 6.8)."""
        return replace(self, **facts)

    def on_card(self, number: int) -> dict[str, Any]:
        """The `links` entry of a card: no address, only its host."""
        return {
            "ref": f"URL_{number}",
            "host": self.host,
            "registered_domain": self.site,
            "has_token": self.has_token,
            "lookalike_of": self.lookalike_of,
            "domain_age_days": self.age_days,
            "reputation": self.reputation,
            "lexical_risk": self.lexical_risk,
            "risk": self.risk,
            "fetched": False,
            "redirects_followed": False,
            "lookups": {"domain_age": self.age_lookup, "reputation": self.reputation_lookup},
        }


def path_of(address: str) -> str:
    """The part of an address behind the site, without what follows "?"."""
    return _parts(address).path


def later_on_card(entry: Mapping[str, Any], facts: Mapping[str, Any]) -> dict[str, Any]:
    """The `links` entry of a stored card with facts that came in later. What was known already stays."""
    now = entry["lookups"]
    link = Link(
        start=0,
        end=0,
        address="",
        host=entry["host"],
        site=entry["registered_domain"],
        has_token=entry["has_token"],
        lookalike_of=entry["lookalike_of"],
        lexical_risk=entry["lexical_risk"],
        age_days=entry["domain_age_days"],
        reputation=entry["reputation"],
        age_lookup=now["domain_age"],
        reputation_lookup=now["reputation"],
    )
    known = {one for one, name in (("age", "domain_age"), ("reputation", "reputation")) if now[name] == "done"}
    link = link.later(**{name: value for name, value in facts.items() if name.split("_")[0] not in known})
    return link.on_card(1) | {"ref": entry["ref"]}


def find(text: str, brands: Iterable[Brand], model: LinkModel | None = None) -> Iterator[Link]:
    """Every link of a message, in order."""
    brands = tuple(brands)
    for start, end in spans(text):
        address = _parts(text[start:end])
        site = site_of(address.host)
        yield Link(
            start,
            end,
            text[start:end],
            _ascii(address.host),
            site,
            _has_token(address),
            _copied(address, site, brands),
            model.lexical_risk(text[start:end]) if model else None,
        )
