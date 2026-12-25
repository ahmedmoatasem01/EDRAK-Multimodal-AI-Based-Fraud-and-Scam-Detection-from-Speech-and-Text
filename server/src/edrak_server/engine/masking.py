"""Live masking (design 9.2 and task 6.1): private values leave the text before anything is stored, logged or read.

The order is "most specific first": what one rule has taken, no later rule sees. Every doubt ends as PROVISIONAL. That
hides the value too, but it never starts HELP NOW, which any code, PIN, password, card or ID of the protected person
does while a warning is open (rule P21).

The raw values stay in `Masked.values` and `Masked.tail`, in memory only. Neither shows in a `repr`.
"""

import re
import unicodedata
from collections.abc import Iterable, Iterator, Sequence
from dataclasses import dataclass, field
from urllib.parse import unquote

import phonenumbers
from edrak_ai.interfaces import Language, LanguageDetector

VERSION = "en-live@1.0"
TAIL = 12  # letters of a split value that wait in memory (design 9.2)

Span = tuple[int, int]


# --- What the other person asked for ----------------------------------------------------------------------------------
CUES = {
    "OTP": re.compile(
        r"\b(?:codes?|otp|one[- ]time|verification|verify|passcode|digits?|token|2fa|authenticator)\b", re.I
    ),
    "ACCESS_ID": re.compile(r"\b(?:id|anydesk|teamviewer|rustdesk|access|remote)\b", re.I),
    "PIN": re.compile(r"\bpin\b", re.I),
    "PASSWORD": re.compile(r"\b(?:pass ?word|passcode|pass ?phrase|passwd|pwd|pw)\b", re.I),
    "CARD": re.compile(r"\b(?:card|cvv2?|cvc2?|cv2|csc|expiry|visa|master ?card|meeza)\b", re.I),
    "CVV": re.compile(r"\b(?:cvv2?|cvc2?|cv2|csc|security code)\b", re.I),
    "NATIONAL_ID": re.compile(
        r"\b(?:national|personal|civil|your|the|an) id\b|\bid (?:card|number|no)\b|\bpassport\b", re.I
    ),
    "IBAN": re.compile(r"\b(?:iban|account (?:number|no|details)|bank account|bank details)\b", re.I),
}
# Which open requests of the tracker (contract `object_type`) ask for which of the values above.
_ASKED_BY_REQUEST = {kind: kind for kind in CUES} | {"ACCOUNT_LOGIN": "PASSWORD"}


@dataclass(frozen=True)
class Asked:
    """What a bare reply can answer: the other person's last message, and every secret still asked from the sender.

    `unread` is true when that last message was in a language nobody read: then nobody knows what was asked.
    """

    kinds: frozenset[str] = frozenset()
    unread: bool = False

    @classmethod
    def by(cls, last_other: str | None, open_objects: Iterable[str | None] = (), *, unread: bool = False) -> "Asked":
        kinds = {kind for kind, cue in CUES.items() if cue.search(last_other or "")}
        kinds |= {_ASKED_BY_REQUEST[obj] for obj in open_objects if obj in _ASKED_BY_REQUEST}
        return cls(frozenset(kinds), unread)


NOTHING_ASKED = Asked()


# --- The result -------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Tail:
    """The end of a spoken part, when a value may go on in the next part of the same speaker. In memory only."""

    text: str = field(repr=False)
    asked: Asked


@dataclass(frozen=True)
class Masked:
    text: str
    masks: tuple[dict[str, str], ...]
    # The hidden values with their types, for checks. Never stored.
    values: tuple[tuple[str, str], ...] = field(repr=False, default=())
    tail: Tail | None = field(repr=False, default=None)
    # The value began in the part before: this is the type its last PROVISIONAL gets now (`settle`).
    began_before: str | None = None

    def settle(self, kind: str) -> "Masked":
        """The same part, after the next one showed what its last digits were. Its card gets a revision."""
        last = next((m for m in reversed(self.masks) if m["type"] == "PROVISIONAL" and m["field"] != "link"), None)
        if last is None or kind == "PROVISIONAL":
            return self
        new = f"<{kind}_{1 + sum(m['type'] == kind for m in self.masks)}>"
        masks = tuple({**m, "placeholder": new, "type": kind} if m is last else m for m in self.masks)
        return Masked(self.text.replace(last["placeholder"], new), masks, self.values)


# --- 1. One way to write a digit --------------------------------------------------------------------------------------
_INVISIBLE = re.compile("[\u00ad\u200b-\u200f\u202a-\u202e\u2060-\u2064\u2066-\u2069\ufe0e\ufe0f\ufeff\u20e3]")
_DASHES = re.compile("[\u2010-\u2015\u2212\ufe58\ufe63\uff0d]")
_ONES = dict(zip("zero one two three four five six seven eight nine".split(), range(10), strict=True))
_TEENS = dict(
    zip(
        "ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split(),
        range(10, 20),
        strict=True,
    )
)
_TENS = dict(zip("twenty thirty forty fifty sixty seventy eighty ninety".split(), range(20, 100, 10), strict=True))
_TENS["fourty"] = 40
_NUMBER_WORD = "|".join([*_ONES, "oh", "double", "triple", *_TEENS, *_TENS])
_SPOKEN = re.compile(rf"\b(?:{_NUMBER_WORD})(?:(?:\s*-\s*|\s*,\s*|\s+)(?:{_NUMBER_WORD}))+\b", re.I)


_SPOKEN_START = re.compile(rf"\W*((?:{_NUMBER_WORD})(?:[\s,-]+(?:{_NUMBER_WORD}))*)\b", re.I)
_SPOKEN_END = re.compile(rf"\b((?:{_NUMBER_WORD})(?:[\s,-]+(?:{_NUMBER_WORD}))*)\W*$", re.I)


def _digits_of(said: str) -> str:
    groups, _ = _spoken_groups(said)
    return " ".join(groups) if groups else said


def _spoken_digits(match: re.Match[str]) -> str:
    groups, singles = _spoken_groups(match.group(0))
    # "one or two", "twenty five minutes" and "three four days" stay words.
    enough = sum(map(len, groups)) >= 4 or (singles == len(groups) and singles >= 3)
    return " ".join(groups) if enough else match.group(0)


def _spoken_groups(said: str) -> tuple[list[str], int]:
    """The digits of number words, and how many words said one digit. Empty when it is no way to say digits."""
    words = re.findall(r"[a-z]+", said.lower())
    groups: list[str] = []
    singles = i = 0
    while i < len(words):
        word, after = words[i], words[i + 1] if i + 1 < len(words) else ""
        i += 1
        if word in ("double", "triple"):
            digit = 0 if after == "oh" else _ONES.get(after)
            if digit is None:
                return [], 0  # "double twenty"
            groups.append(str(digit) * (2 if word == "double" else 3))
            singles, i = singles + 1, i + 1
        elif word in _TENS and _ONES.get(after):
            groups.append(str(_TENS[word] + _ONES[after]))
            i += 1
        elif word in _TENS or word in _TEENS:
            groups.append(str(_TENS.get(word) or _TEENS[word]))
        else:
            groups.append(str(_ONES.get(word, 0)))
            singles += 1
    return groups, singles


def _spoken_at_the_border(plain: str, asked: Asked, tail: Tail | None) -> str:
    """Speech is cut anywhere, so "my code is five" | "five one eight" has too few digits in its first part to be seen
    as a number. Next to a cut, and when a secret is the subject, fewer words are enough."""
    if tail and tail.text[-1:].isdigit() and (m := _SPOKEN_START.match(plain)):
        plain = _digits_of(m.group(1)) + plain[m.end(1) :]
    if m := _SPOKEN_END.search(plain):
        words = len(re.findall(r"[A-Za-z]+", m.group(1)))
        subject = asked.kinds or any(cue.search(plain) for cue in CUES.values())
        if (words >= 2 and subject) or _RIGHT_AFTER_CUE.search(plain[: m.start(1)]):
            plain = plain[: m.start(1)] + _digits_of(m.group(1)) + plain[m.end(1) :]
    return plain


def normalise(text: str) -> str:
    """Spoken digits, digits of other scripts, odd spaces and dashes in one form (design 9.2)."""
    text = _DASHES.sub("-", _INVISIBLE.sub("", text))
    letters = []
    for letter in text:
        if letter > "\x7f":
            digit = unicodedata.digit(letter, None)
            if digit is not None:
                letter = str(digit)
            elif letter.isspace():
                letter = " "
        letters.append(letter)
    return _SPOKEN.sub(_spoken_digits, "".join(letters))


# --- 2. Amounts, dates and times --------------------------------------------------------------------------------------
_MONTH = r"(?:jan|feb|mar|apr|may|june?|july?|aug|sept?|oct|nov|dec)(?:[a-z]{2,6})?"
_UNIT = (
    r"(?:egp|e£|usdt?|eur|gbp|sar|aed|kwd|le|l\.e|pounds?|dollars?|euros?|riyals?|dirhams?|gene?h|gineh|k|m|km|kg|gb|mb"
    r"|days?|hours?|hrs?|h|min(?:ute)?s?|sec(?:ond)?s?|weeks?|months?|years?|people|points?|times|am|pm)\b"
    r"|[%$£€]|جنيه|ج\.م|دولار|ريال"
)
_READABLE = [
    re.compile(pattern, re.I)
    for pattern in (
        rf"(?<![\w.,])\d[\d.,]{{0,20}}\s?(?:{_UNIT})",
        r"(?:\b(?:egp|usdt?|eur|gbp|sar|aed|le)\s?|[$£€]\s?)\d[\d.,]{0,20}",
        r"(?<![\d.,])\d{1,3}(?:,\d{3}){1,5}(?:\.\d{1,2})?(?![\d,])",
        r"(?<![\d.,])\d{1,9}\.\d{1,2}(?![\d.])",
        r"(?<!\d)(?:[01]?\d|2[0-3]):[0-5]\d(?::[0-5]\d)?(?!\d)",
        r"\b(?:at|by|till|until|before|after|around|from)\s(?:[01]\d|2[0-3])[0-5]\d(?![\d-]|\s\d)",
        r"(?<![\d./-])(?:0?[1-9]|[12]\d|3[01])([-/.])(?:0?[1-9]|1[0-2])\1(?:(?:19|20)\d\d|\d\d)(?![\d/-])",
        r"(?<![\d./-])(?:19|20)\d\d([-/.])(?:0?[1-9]|1[0-2])\1(?:0?[1-9]|[12]\d|3[01])(?![\d/-])",
        rf"\b{_MONTH}\.?,?\s(?:\d{{1,2}}(?:st|nd|rd|th)?,?\s)?(?:19|20)\d\d(?!\d)",
        rf"(?<!\d)\d{{1,2}}(?:st|nd|rd|th)?\s(?:of\s)?{_MONTH}\b(?:,?\s(?:19|20)\d\d(?!\d))?",
        r"\b(?:in|since|year|of|until|by)\s(?:19|20)\d\d(?![\d-]|\s\d)",
    )
]
# A secret word right in front takes the protection away: "the code is 5000".
_RIGHT_AFTER_CUE = re.compile(
    r"\b(?:code|otp|passcode|digits|token|pin|password|pass|pwd|pw|cvv2?|cvc2?)(?:\s?(?:is|was|are)\b)?[\s:=#-]{0,3}$",
    re.I,
)


# --- 3. The rules -----------------------------------------------------------------------------------------------------
_EMAIL = re.compile(r"(?<![\w.+-])[\w.+-]{1,250}@[\w-]{1,63}(?:\.[\w-]{1,63}){1,8}")
_EMAIL_SAID = re.compile(
    r"\b\w[\w.+-]{0,40}(?:\s(?:dot|underscore|dash)\s\w{1,40}){0,4}\sat\s[\w-]{2,40}(?:\sdot\s(?!and\b|but\b)\w{2,20}){1,3}\b",
    re.I,
)
_ADDRESS = re.compile(r"(?:\bhttps?://|\bwww\.)\S+|(?<![\w@.-])(?:[\w-]{1,63}\.){1,6}[a-z]{2,24}/\S+", re.I)
_IBAN = re.compile(r"\b[a-z]{2}\d{2}(?:[ -]?(?:[a-z0-9]*\d[a-z0-9]*|[a-z]{4}(?=[ -]?\d))){1,30}\b", re.I)
_ACCOUNT = re.compile(
    r"\b(?:account|acct|acc|a/c|iban)\b\W{0,3}(?:[a-z']{1,12}\W{1,3}){0,4}?(\d(?:[ -]?\d){7,27})(?!\d)", re.I
)
_PHONE = re.compile(r"(?<![\d+])(?:\+?20[ -]?)?0?1[0125](?:[ -]?\d){8}(?!\d)")
_PHONE_PLUS = re.compile(r"(?<![\d+])\+\d(?:[ -]?\d){7,14}(?!\d)")
_CARD_16 = re.compile(r"(?<!\d)[2-6]\d{3}([ -]?)\d{4}\1\d{4}\1\d{4}(?!\d)")
_NATIONAL_14 = re.compile(r"(?<!\d)[23]\d{13}(?!\d)")
_ID_VALUE = r"(?=[a-z0-9-]{0,19}\d)[a-z0-9](?:-?[a-z0-9]){5,19}"
_NATIONAL_AFTER = re.compile(
    rf"\b(?:(?:(\w{{1,20}})\s)?id|passport)\b\W{{1,3}}(?:[a-z']{{1,12}}\W{{1,3}}){{0,3}}?({_ID_VALUE})(?![\w-])", re.I
)
_CVV = re.compile(
    r"\b(?:cvv2?|cvc2?|cv2|csc|security (?:code|number)|card code)\b\W{1,3}(?:[a-z']{1,12}\W{1,3}){0,4}?"
    r"(\d(?:[ -]?\d){2,3})(?![ -]?\d)",
    re.I,
)
_CVV_BEFORE = re.compile(
    r"(?<!\d)(\d{3,4})\s(?:is|as)\s(?:my |the |your )?(?:cvv2?|cvc2?|cv2|csc|security code)\b", re.I
)
_MONTH_YEAR = r"(?:0?[1-9]|1[0-2])\s?[-/. ]\s?(?:20)?[2-4]\d(?!\d)"
_EXPIRY = re.compile(
    rf"\b(?:exp(?:iry|ires?|iration)?(?: date)?|valid (?:thru|until|till|to)|good thru)\b\W{{1,3}}"
    rf"(?:(?:is|on|date|of)\W{{1,3}}){{0,2}}({_MONTH_YEAR}|(?:0[1-9]|1[0-2])[2-4]\d(?!\d)"
    rf"|{_MONTH}\.?,?\s(?:20)?[2-4]\d(?!\d))",
    re.I,
)
_BARE_EXPIRY = re.compile(r"(?<![\d/.-])(?:0?[1-9]|1[0-2])\s?/\s?(?:20)?[2-4]\d(?![\d/])")
_PIN_AFTER = re.compile(r"\bpin\b\W{1,3}(?:[a-z']{1,12}\W{1,3}){0,5}?(\d(?:[ -]?\d){3,7})(?![ -]?\d)", re.I)
_PIN_BEFORE = re.compile(
    r"(?<![\d.,:/-])(\d(?:[ -]?\d){3,7})\s(?:(?:is|was)\s)?(?:(?:my|the|your|his|her|our)\s)?(?:\w{2,10}\s)?pin\b", re.I
)
_PASSWORD_AFTER = re.compile(
    r"\b(?:pass ?word|passcode|pass ?phrase|passwd|pass|pwd|pw)\b(?:\s(?:for|of|to)\s(?:\w+\s){1,3}?(?=is\b|:|=))?"
    r"\s*(is\b|was\b|are\b|:|=|-)?[\s:=]*",
    re.I,
)
_PASSWORD_BEFORE = re.compile(
    r"(\S{3,40})\s(?:is|was)\s(?:my|the|your|his|her|our)\s(?:\w{2,12}\s)?(?:pass ?word|passcode|passwd|pwd|pw)\b", re.I
)
_QUOTED = re.compile(r"[\"\u201c\u2018']([^\"\u201d\u2019'\n]{2,60})[\"\u201d\u2019']")
_CODE_AFTER = re.compile(
    r"(\b\w{1,20}\s)?\b(?:code|otp|passcode|token)\b(?:\s?(?:is|was)\b\s?|\s?[:=#]\s?|\s)[\"'\u201c\u2018]?"
    r"([a-z0-9](?:-?[a-z0-9]){3,11})(?![\w-])",
    re.I,
)
_CODE_BEFORE = re.compile(
    r"(?<![\w-])([a-z0-9](?:-?[a-z0-9]){3,11})\sis\s(?:my|the|your)\s(?:\w{2,15}\s)?(?:code|otp|passcode)\b", re.I
)
_CODE_ALONE = re.compile(r"(?<![\w-])[A-Z0-9](?:-?[A-Z0-9]){3,11}(?![\w-])")
_MIXED_TOKEN = re.compile(r"(?<![\w-])(?=[A-Z0-9-]*\d)(?=[A-Z0-9-]*[A-Z])[A-Z0-9](?:-?[A-Z0-9]){4,19}(?![\w-])")
_DIGITS = re.compile(r"\d(?:[ -]?\d)*")
_ANY_DIGITS = re.compile(r"\d(?:[\s.,:/_*-]{0,3}\d){3,}")
_AT_THE_END = re.compile(r"\d(?:[ -]?\d)+\W*$")
_ONLY_A_NUMBER = re.compile(r"\W*(\d(?:[\s.,:/-]{0,3}\d){1,40})\W*")
_OPEN_END = re.compile(
    r"\b(?:code|otp|passcode|pin|password|pass|pwd|pw|cvv|cvc|id|account|number)(?:\s(?:is|was))?\W*$", re.I
)
_PROMOTION = re.compile(r"^(?:promo|promotion|discount|coupon|voucher|gift|referral|offer|sale|use)\s$", re.I)
_OWN_ID = frozenset("national personal civil my your his her the".split())
# Words for a code, a PIN and a password in Arabic letters. A message with one of them is masked as if nobody could read
# it: the Arabic rules are still to be made (design A4).
_ARABIC_SECRET = re.compile("كود|رمز|رقم|باسورد|باسوورد|بين كود|البين|الرقم السري|كلمة السر|كلمة المرور|بطاق|فيزا")

# After "the password is": words that say something about it instead of giving it.
_ABOUT_IT = frozenset(
    """
    a about again all already always an and any are as ask at back be because been before being but by call can cannot
    can't change changed click correct did do does doesn't don't enter expired first for from get give go good had has
    have he help her here him his how i i'm if important in incorrect invalid is isn't it it's its just keep last let
    long lost me missing more must my needed never new no not now of ok okay on one only or our out please protected
    ready required reset right safe same saved say see send set share she short should so something sorry still strong
    tell than thanks that that's the their them then there they this to too two unknown up updated us very wait want was
    we weak what what's when where which who why will with won't working write wrong yes you you're your
    """.split()
)
# One-word answers to "what is your password?" that are no password.
_ANSWERS = _ABOUT_IT | frozenset(
    """
    absolutely alright anything bye done exactly fine forgot great hello hey hi hmm later maybe nah nope nothing really
    sent seriously stop sure thank today tomorrow whatever yeah yep hahaha haha lol
    """.split()
)


def _luhn(digits: str) -> bool:
    total = 0
    for place, letter in enumerate(reversed(digits)):
        d = int(letter) * (2 if place % 2 else 1)
        total += d - 9 if d > 9 else d
    return total % 10 == 0


def _iban_ok(value: str) -> bool:
    moved = value[4:] + value[:4]
    return int("".join(str(int(letter, 36)) for letter in moved)) % 97 == 1


def _birth_date(digits: str) -> bool:
    """An Egyptian national ID: century, year, month, day, and then a governorate."""
    return digits[0] in "23" and 1 <= int(digits[3:5]) <= 12 and 1 <= int(digits[5:7]) <= 31


class _Finder:
    """The values of one text. `spans` never overlap."""

    def __init__(self, text: str, asked: Asked, *, strict: bool, speech: bool) -> None:
        self.text, self.asked, self.strict, self.speech = text, asked, strict, speech
        self.spans: list[tuple[int, int, str]] = []
        # One entry for each letter, so that a hostile text of 4,000 letters is no slower than another.
        self.taken = bytearray(len(text))
        self.readable = bytearray(len(text))
        for m in re.finditer(r"<URL_\d+>", text):
            self.add("", *m.span())
        for rule in _READABLE:
            for m in rule.finditer(text):
                if not _RIGHT_AFTER_CUE.search(text[max(0, m.start() - 30) : m.start()]):
                    self.readable[m.start() : m.end()] = b"\1" * (m.end() - m.start())

    def run(self) -> list[tuple[int, int, str]]:
        self._emails()
        self._ibans()
        self._long_numbers("NATIONAL_ID")
        for m in _CARD_16.finditer(self.text):  # 5177-2010-4259-9118 has a phone number inside
            if _luhn(re.sub(r"\D", "", m.group(0))):
                self.add("CARD", *m.span())
        self._phones()
        self._long_numbers("CARD")
        self._passwords()
        self._cards_small_parts()
        self._national_ids()
        self._accounts()
        self._addresses()
        self._access_and_pins()
        self._codes()
        self._bare_reply()
        self._leftovers()
        found = [self._whole(a, b, kind) for a, b, kind in self.spans if kind]
        return sorted(found)

    # Helpers
    def free(self, a: int, b: int) -> bool:
        return not any(self.taken[a:b])

    def add(self, kind: str, a: int, b: int) -> None:
        if a < b and self.free(a, b):
            self.spans.append((a, b, kind))
            self.taken[a:b] = b"\1" * (b - a)

    def _whole(self, a: int, b: int, kind: str) -> tuple[int, int, str]:
        """No digit that touches a hidden value stays behind."""
        while a and self.text[a - 1].isdecimal() and not self.taken[a - 1]:
            a -= 1
        while b < len(self.text) and self.text[b].isdecimal() and not self.taken[b]:
            b += 1
        return a, b, kind

    def has(self, kind: str) -> bool:
        return kind in self.asked.kinds or CUES[kind].search(self.text) is not None

    def runs(self, least: int, most: int | None = None) -> Iterator[Span]:
        """Groups of digits that nothing else took, and that are no amount, date or time."""
        for m in _DIGITS.finditer(self.text):
            groups = [(m.start() + g.start(), m.start() + g.end()) for g in re.finditer(r"\d+", m.group(0))]
            rest: list[Span] = []
            for group in [*groups, None]:
                if group and self.free(*group) and self._not_readable(*group):
                    rest.append(group)
                    continue
                if rest:
                    a, b = rest[0][0], rest[-1][1]
                    count = sum(e - s for s, e in rest)
                    if count >= least and (most is None or count <= most):
                        yield a, b
                rest = []

    # The rules
    def _emails(self) -> None:
        for rule in (_EMAIL, _EMAIL_SAID):
            for m in rule.finditer(self.text):
                self.add("EMAIL", *m.span())

    def _ibans(self) -> None:
        for m in _IBAN.finditer(self.text):
            value = m.group(0)
            ends = [g.end() for g in re.finditer(r"[a-z0-9]+", value, re.I)]
            good = None
            for end in ends:
                plain = re.sub(r"[ -]", "", value[:end])
                if 15 <= len(plain) <= 34 and _iban_ok(plain):
                    good = end
            plain = re.sub(r"[ -]", "", value)
            if good:
                self.add("IBAN", m.start(), m.start() + good)
            elif len(plain) >= 15 and sum(c.isdigit() for c in plain) >= 10:  # a typing mistake is still private
                self.add("IBAN", *m.span())

    def _phones(self) -> None:
        if sum(c.isdigit() for c in self.text) < 8:
            return
        for match in phonenumbers.PhoneNumberMatcher(self.text, "EG"):
            # Without 0, 00 or + in front it can be anything, for example an AnyDesk ID.
            if re.match(r"\(?(?:\+|0)", match.raw_string):
                self.add("PHONE", match.start, match.end)
        for rule in (_PHONE, _PHONE_PLUS):
            for m in rule.finditer(self.text):
                self.add("PHONE", *m.span())

    def _long_numbers(self, kind: str) -> None:
        """Cards and national IDs: whole groups of digits whose sum has the right length and the right check."""
        groups = [m.span() for m in re.finditer(r"\d+", self.text)]
        i = 0
        while i < len(groups):
            i = self._long_number_at(groups, i, kind) or i + 1

    def _long_number_at(self, groups: Sequence[Span], i: int, kind: str) -> int | None:
        digits, choices = "", []
        for j in range(i, len(groups)):
            if j > i and not re.fullmatch(r"[\s.-]{1,3}", self.text[groups[j - 1][1] : groups[j][0]]):
                break
            digits += self.text[slice(*groups[j])]
            if len(digits) > (14 if kind == "NATIONAL_ID" else 19) or (kind == "NATIONAL_ID" and digits[0] not in "23"):
                break
            if not self.free(groups[i][0], groups[j][1]):
                break
            if kind == "NATIONAL_ID" and len(digits) == 14 and _birth_date(digits):
                choices.append((0, j))
            if kind == "CARD" and len(digits) >= 13 and _luhn(digits):
                choices.append((1 if len(digits) == 16 else 2 if len(digits) == 15 else 3, j))
        if not choices:
            return None
        _, last = min(choices, key=lambda c: (c[0], -c[1]))
        self.add(kind, groups[i][0], groups[last][1])
        return last + 1

    def _passwords(self) -> None:
        for m in _PASSWORD_AFTER.finditer(self.text):
            self._password_from(m.end(), sure=bool(m.group(1)))
        for m in _PASSWORD_BEFORE.finditer(self.text):
            if m.group(1).lower().strip("\"'\u201c\u201d\u2018\u2019.,") not in _ABOUT_IT:
                self.add("PASSWORD", *m.span(1))

    def _password_from(self, start: int, *, sure: bool) -> None:
        """The password after its word: up to four words, as long as they are not ordinary ones."""
        if quoted := _QUOTED.match(self.text, start):
            self.add("PASSWORD", *quoted.span(1))
            return
        end, first = None, True
        for m in list(re.compile(r"\S+").finditer(self.text, start, start + 200))[:4]:
            token = m.group(0)
            plain = token.rstrip(".,;:!?)\"'\u201d\u2019")
            word = plain.lower().replace("\u2019", "'")
            if token.startswith("<") or "\n" in self.text[start if first else end : m.start()].strip(" "):
                break
            has_digit = any(c.isdigit() for c in plain)
            if (word in _ABOUT_IT and (first or word not in _ONES)) or not plain:
                if first:
                    # "the password is not 7731x": what comes later still counts when it cannot be a word.
                    sure = False
                    if token != plain:
                        break
                    continue
                break
            if not sure and not (has_digit and len(plain) >= 4):
                break
            if first:
                start, first, sure = m.start(), False, True
            end = m.start() + len(plain)
            if token != plain:
                break
        if end is not None:
            self.add("PASSWORD", start, end)

    def _cards_small_parts(self) -> None:
        for m in _CVV.finditer(self.text):
            value = re.sub(r"\D", "", m.group(1))
            # "Security code 4829" can be a code as well; three digits cannot.
            if len(value) == 3 or not m.group(0).lower().startswith("security") or self.has("CARD"):
                self.add("CARD", *m.span(1))
        for m in _CVV_BEFORE.finditer(self.text):
            self.add("CARD", *m.span(1))
        card = self.has("CARD") or any(kind == "CARD" for _, _, kind in self.spans)
        for m in _EXPIRY.finditer(self.text):
            if card or re.match(r"(?i)exp(?:iry)?\b|valid thru|good thru", m.group(0)):
                self.add("CARD", *m.span(1))
        if card:
            for m in _BARE_EXPIRY.finditer(self.text):
                self.add("CARD", *m.span())

    def _national_ids(self) -> None:
        for m in _NATIONAL_14.finditer(self.text):
            self.add("NATIONAL_ID", *m.span())
        for m in _NATIONAL_AFTER.finditer(self.text):
            value, before = m.group(2), (m.group(1) or "").lower()
            passport = "passport" in m.group(0).lower()
            if value.isdigit() and 9 <= len(value) <= 10 and not passport and before not in ("national", "personal"):
                continue  # the length of an access ID
            if not self._not_readable(*m.span(2)):
                continue
            # "Order ID 12345678" is not the person's own, and "id" can be a hasty "I'd".
            sure = passport or before in _OWN_ID or re.search(r"(?i)\bid (?:card|number|no)\b", m.group(0))
            self.add("NATIONAL_ID" if sure else "PROVISIONAL", *m.span(2))
        if "NATIONAL_ID" in self.asked.kinds:
            for m in _MIXED_TOKEN.finditer(self.text.upper()):
                if len(self.text.upper()) == len(self.text) and sum(c.isdigit() for c in m.group(0)) >= 5:
                    self.add("NATIONAL_ID", *m.span())

    def _accounts(self) -> None:
        for m in _ACCOUNT.finditer(self.text):
            self.add("IBAN", *m.span(1))
        if "IBAN" in self.asked.kinds:
            for a, b in list(self.runs(8)):
                self.add("IBAN", a, b)

    def _addresses(self) -> None:
        """Web addresses that the link finder left in the text."""
        for m in _ADDRESS.finditer(self.text):
            for digits in re.finditer(r"\d(?:-?\d){3,}", m.group(0)):
                before = m.group(0)[: digits.start()]
                kind = "OTP" if re.search(r"(?i)(?:code|otp|token)[=/]$", before) else "PROVISIONAL"
                self.add(kind, m.start() + digits.start(), m.start() + digits.end())

    def _access_and_pins(self) -> None:
        if self.has("ACCESS_ID"):
            for a, b in list(self.runs(9, 10)):
                if not re.search(r"[.,]$", self.text[:a]) or not re.search(r"\d.$", self.text[:a]):
                    self.add("ACCESS_ID", a, b)
        for rule in (_PIN_AFTER, _PIN_BEFORE):
            for m in rule.finditer(self.text):
                if self._not_readable(*m.span(1)):
                    self.add("PIN", *m.span(1))
        if "PIN" in self.asked.kinds:
            for a, b in list(self.runs(4, 6)):
                self.add("PIN", a, b)

    def _codes(self) -> None:
        for m in _CODE_AFTER.finditer(self.text):
            value, sale = m.group(2), _PROMOTION.match(m.group(1) or "")
            digit, letter = any(c.isdigit() for c in value), any(c.isalpha() for c in value)
            if letter and (digit or (value.isupper() and len(value) >= 5)) and self._not_readable(*m.span(2)):
                self.add("PROVISIONAL" if sale else "OTP", *m.span(2))
        for m in _CODE_BEFORE.finditer(self.text):
            if any(c.isdigit() for c in m.group(1)) or m.group(1).isupper():
                self.add("OTP", *m.span(1))
        if "OTP" in self.asked.kinds:
            for m in _CODE_ALONE.finditer(self.text):
                value = m.group(0)
                if any(c.isdigit() for c in value) and any(c.isalpha() for c in value):
                    self.add("OTP", *m.span())
        if self.has("OTP"):
            for a, b in list(self.runs(4)):
                self.add("OTP", a, b)

    def _not_readable(self, a: int, b: int) -> bool:
        return not any(self.readable[a:b])

    def _bare_reply(self) -> None:
        """A message that is only a number, or one word after "what is your password?"."""
        kinds = self.asked.kinds
        if m := _ONLY_A_NUMBER.fullmatch(self.text):
            count = sum(c.isdigit() for c in m.group(1))
            readable = not self._not_readable(*m.span(1))
            if "CVV" in kinds and count in (3, 4) and m.group(1).isdigit():
                self.add("CARD", *m.span(1))
            elif re.search(r":\d\d$", m.group(1)) and readable:
                return  # a time
            elif kinds or (count >= 6 and not readable):
                # "551,802" and "12-10-24" can be a code or not.
                if not readable or count >= 6:
                    self.add("PROVISIONAL", *m.span(1))
        elif "PASSWORD" in kinds:
            words = self.text.split()
            for word in words if len(words) <= 3 else ():
                plain = word.strip(".,;:!?()\"'\u201c\u201d\u2018\u2019")
                at = self.text.index(plain) if plain else 0
                if len(plain) >= 4 and re.search(r"[^\W\d_]", plain) and re.search(r"[\d_@#$%&*!]", plain):
                    self.add("PASSWORD", at, at + len(plain))
                elif len(words) == 1 and len(plain) >= 4 and plain.isalpha() and plain.lower() not in _ANSWERS:
                    self.add("PROVISIONAL", at, at + len(plain))

    def _leftovers(self) -> None:
        if self.strict:
            for m in _ANY_DIGITS.finditer(self.text):
                self._gaps("PROVISIONAL", *m.span())
            for m in _MIXED_TOKEN.finditer(self.text):
                self.add("PROVISIONAL", *m.span())
        for a, b in list(self.runs(11)):  # no amount, date or time is that long
            self.add("PROVISIONAL", a, b)
        if self.speech and (m := _AT_THE_END.search(self.text)):
            self._gaps("PROVISIONAL", *m.span())
        if self.speech and (m := re.search(r"(?<!\d)(\d)\W*$", self.text)):
            if _RIGHT_AFTER_CUE.search(self.text[: m.start()]):
                self.add("PROVISIONAL", *m.span(1))

    def _gaps(self, kind: str, a: int, b: int) -> None:
        """What is left of a stretch of digits after the other rules."""
        left = a
        for s, e, _ in sorted([*self.spans, (b, b, "")]):
            if e <= left or s > b:
                continue
            piece = re.search(r"\d(?:.*\d)?", self.text[left : max(left, s)], re.S)
            if piece:
                self.add(kind, left + piece.start(), left + piece.end())
            left = max(left, e)


# --- 4. One message, or one part of speech ----------------------------------------------------------------------------
def _place_links(text: str, links: Sequence[Span]) -> str:
    """`<URL_1>` for each address. What a person typed in this form themself is taken apart first."""
    out, last = [], 0
    for n, (a, b) in enumerate(links, 1):
        out += [_no_placeholder(text[last:a]), f"<URL_{n}>"]
        last = b
    return "".join([*out, _no_placeholder(text[last:])])


def _no_placeholder(text: str) -> str:
    return re.sub(r"<(?=[A-Z_]+_\d+>)", "\u2039", text)


def _in_link(address: str, asked: Asked) -> list[tuple[str, str]]:
    """Private values inside an address. The address itself is never stored, so only their types matter."""
    path = re.sub(r"^(?:https?://)?[^/?#]*", "", address, count=1, flags=re.I)
    words = re.sub(r"[/?&#;_+]", " ", unquote(path)).replace("=", ": ")
    words = normalise(re.sub(r"\s+", " ", words))
    return [(kind, words[a:b]) for a, b, kind in _Finder(words, asked, strict=True, speech=False).run()]


def mask(
    text: str,
    *,
    asked: Asked = NOTHING_ASKED,
    links: Sequence[Span] = (),
    strict: bool = False,
    speech: bool = False,
    tail: Tail | None = None,
) -> Masked:
    """Hides the private values of one text. `links` are the places of its addresses, in order.

    `strict` hides every group of 4 or more digits: for a language nobody reads. `tail` is the end of the part before,
    by the same speaker.
    """
    where = "words" if speech else "text"
    plain = normalise(_place_links(text, links))
    if speech:
        plain = _spoken_at_the_border(plain, asked, tail)
    begun = began_before = None
    if tail:
        asked = Asked(asked.kinds | tail.asked.kinds, asked.unread or tail.asked.unread)
        joined = f"{tail.text} "
        for a, b, kind in _Finder(joined + plain, asked, strict=strict, speech=speech).run():
            # It goes over the border, or starts right behind it because the word for it came before ("my PIN is").
            if a <= len(joined) < b:
                begun = (0 if a < len(joined) else a - len(joined), b - len(joined), kind)
                began_before = kind if a < len(joined) else None
    finder = _Finder(plain, asked, strict=strict, speech=speech)
    found = finder.run()
    if begun:
        a, b, kind = begun
        a += len(plain[a:b]) - len(plain[a:b].lstrip())
        found = sorted([(a, b, kind), *(f for f in found if f[0] >= b)])
    elif tail and tail.text[-1:].isdigit() and (m := re.match(r"\W*(\d(?:[ -]?\d)*)", plain)):
        # Not a value yet, but no half of one may stay readable.
        if all(m.end(1) <= a or m.start(1) >= b for a, b, _ in found):
            found = sorted([(*m.span(1), "PROVISIONAL"), *found])
    out, masks, values, last = [], [], [], 0
    counts: dict[str, int] = {}

    def hide(kind: str, value: str, place: str) -> str:
        counts[kind] = counts.get(kind, 0) + 1
        placeholder = f"<{kind}_{counts[kind]}>"
        masks.append({"placeholder": placeholder, "type": kind, "field": place})
        values.append((kind, value))
        return placeholder

    for a, b, kind in found:
        out += [plain[last:a], hide(kind, plain[a:b], where)]
        last = b
    out.append(plain[last:])
    for a, b in links:
        for kind, value in _in_link(text[a:b], asked):
            hide(kind, value, "link")
    return Masked(
        "".join(out), tuple(masks), tuple(values), _tail(plain, asked, tail) if speech else None, began_before
    )


def _tail(plain: str, asked: Asked, before: Tail | None) -> Tail | None:
    """The last 12 letters, when the next part can go on with them: digits, or "my password is"."""
    here = Asked(asked.kinds | {kind for kind, cue in CUES.items() if cue.search(plain)}, asked.unread)
    if m := _AT_THE_END.search(plain) or re.search(r"(?<!\d)\d\W*$", plain):
        digits = re.sub(r"\D", "", m.group(0))
        if before and m.start() == 0:
            digits = re.sub(r"\D", "", before.text) + digits
        return Tail(digits[-TAIL:], here)
    if m := _OPEN_END.search(plain):
        return Tail(m.group(0).strip()[-TAIL:], here)
    return None


def read(
    text: str,
    detector: LanguageDetector,
    *,
    asked: Asked = NOTHING_ASKED,
    links: Sequence[Span] = (),
    speech: bool = False,
    tail: Tail | None = None,
) -> tuple[Masked, Language]:
    """Masks a text and names its language. The detector sees only masked text, so the strict way comes second."""
    first = mask(text, asked=asked, links=links, speech=speech, tail=tail)
    language = detector.detect(first.text)
    if language.supported and not asked.unread and not _ARABIC_SECRET.search(text):
        return first, language
    return mask(text, asked=asked, links=links, speech=speech, tail=tail, strict=True), language
