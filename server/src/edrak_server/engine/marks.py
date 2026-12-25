"""The words of a message that name what was asked for: "the code", "3,000 EGP". The phone marks them under a warning.

They are looked up in the original text, before anything is hidden. Only numbers leave this file: places, never words.
A request without a clear word gets no mark, and a link has its own pill.
"""

import re
from collections.abc import Iterable, Mapping, Sequence
from typing import Any

from edrak_ai.interfaces import Word

_AMOUNT = r"\d[\d.,]{0,14}\d|\d"
_COIN = r"egp|usdt|usd|eur|gbp|sar|aed|le|l\.e\.|pounds?|dollars?|euros?|riyals?|dirhams?"
_CODE = (
    r"(?:(?:the|your|that|this) )?(?:(?:\d{1,2}|four|five|six|eight)[- ]digit |verification |security |one[- ]time "
    r"|login |activation |sms |otp ){0,3}(?:codes?|pass ?codes?|otp|digits)"
)
_APPS = r"any ?desk|team ?viewer|rust ?desk|quick ?support"
_CHATS = r"whats ?app|telegram|signal|viber|messenger|instagram"


def _words(*rules: str) -> tuple[re.Pattern[str], ...]:
    return tuple(re.compile(rf"(?<!\w)(?:{rule})(?!\w)", re.I) for rule in rules)


# By the object of the request, the best words first.
_RULES: Mapping[str, tuple[re.Pattern[str], ...]] = {
    "OTP": _words(_CODE),
    "VERIFICATION": _words(_CODE, r"pop[- ]?up|verification|security check|two[- ]step|2fa|press approve"),
    "PIN": _words(r"(?:(?:the|your) )?(?:(?:card|wallet|bank|atm|sim) )?pin(?: code| number)?"),
    "PASSWORD": _words(r"(?:(?:the|your) )?pass ?(?:word|code|phrase)s?"),
    "ACCOUNT_LOGIN": _words(
        r"(?:(?:the|your) )?(?:login|log[- ]in|sign[- ]in)(?: details| data)?",
        r"(?:(?:the|your) )?(?:pass ?word|user ?name)",
    ),
    "CARD": _words(
        r"(?:confirm )?(?:(?:the|your) )?(?:(?:debit|credit|bank) )?card(?: number| details| data)?",
        r"(?:(?:the|your) )?(?:cvv2?|cvc2?|expiry date|visa|meeza)",
    ),
    "NATIONAL_ID": _words(r"(?:national|personal|civil) id(?: card)?|passport|id card", r"id"),
    "IBAN": _words(r"(?:(?:the|your) )?(?:iban|bank account(?: number)?|account (?:number|details)|bank details)"),
    "MONEY": _words(
        rf"(?:{_COIN}|[$\u20ac\u00a3]) ?(?:{_AMOUNT})|(?:{_AMOUNT}) ?(?:{_COIN}|[$\u20ac\u00a3])",
        rf"(?<=send )(?:{_AMOUNT})|(?<=send me )(?:{_AMOUNT})|(?<=transfer )(?:{_AMOUNT})|(?<=pay )(?:{_AMOUNT})",
        r"money|deposit|fees?|funds|cash",
    ),
    "APP": _words(
        rf"(?:the )?app(?:lication)? ['\"\u2018\u201c][^'\"\u2019\u201d\n]{{1,40}}['\"\u2019\u201d]|{_APPS}|apk", "app"
    ),
    "ACCESS_ID": _words(
        r"(?:the )?(?:\d{1,2}|nine|ten)[- ]digit (?:id|code|number)"
        r"|(?:(?:the|your) )?(?:access |any ?desk )?id(?: number)?",
        _CODE,
    ),
    "REMOTE_ACCESS": _words(
        rf"remote access|control of your \w+|access to your \w+|share your screen|screen ?sharing|{_APPS}"
    ),
    "PHOTOS": _words(r"photos?|pictures?|selfies?|videos?"),
    "SETTING": _words(
        r"(?:turn|switch) off(?: ['\"\u2018\u201c][^'\"\u2019\u201d\n]{1,60}['\"\u2019\u201d])?|disable|deactivate"
    ),
    "CHANNEL": _words(_CHATS),
}
# "Never share your code" is no request.
_WARNED = re.compile(r"\b(?:never|do not|don't|don\u2019t|will not|won't|won\u2019t)\b[^.!?\n]{0,60}$", re.I)


def place(text: str, object_type: str | None, without: Sequence[tuple[int, int]] = ()) -> tuple[int, int] | None:
    """Where the asked object is named. `without` are the places of the links."""
    for rule in _RULES.get(object_type or "", ()):
        for found in rule.finditer(text):
            start, end = found.span()
            if any(start < b and a < end for a, b in without) or _WARNED.search(text, max(0, start - 80), start):
                continue
            return start, end
    return None


def time_of(words: Sequence[Word], object_type: str | None) -> tuple[float, float] | None:
    """The same in speech: from the first to the last of these words, in seconds."""
    found = place(" ".join(word.w for word in words), object_type)
    if found is None:
        return None
    named, at = [], 0
    for word in words:
        if at < found[1] and at + len(word.w) > found[0]:
            named.append(word)
        at += len(word.w) + 1
    return named[0].start_s, named[-1].end_s


def shown(places: Mapping[str, Any], decision: Mapping[str, Any]) -> list[tuple[float, float]]:
    """The marks whose request is part of this warning, without two over the same words."""
    open_ones = {slot["slot_id"] for slot in decision["slots"]}
    out: list[tuple[float, float]] = []
    for _, start, end in sorted(_known(places, open_ones), key=lambda one: (one[1], -one[2])):
        if not out or start >= out[-1][1]:
            out.append((start, end))
    return out


def _known(places: Mapping[str, Any], open_ones: set[str]) -> Iterable[Sequence[Any]]:
    # Cards from before this version have none.
    return (one for one in places.get("marks", ()) if one[0] in open_ones)
