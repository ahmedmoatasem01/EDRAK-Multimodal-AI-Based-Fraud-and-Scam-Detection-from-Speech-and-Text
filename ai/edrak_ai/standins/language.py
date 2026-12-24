"""Stand-in for language detection: the script of the letters and a list of common English words.

Design 9.3: a message of fewer than three words is tagged `en`, because it is too short to identify. That holds here
for Latin letters only. Arabic letters are never too short to identify, and "send the code" is two words in Arabic: it
must not look checked (constraints C8 and C9; docs/DECISIONS.md).
"""

from __future__ import annotations

import re

from edrak_ai.interfaces import Language, SlotKind

COMMON_ENGLISH = frozenset(
    """
    a about access account address after again all already am amount an and any anyone app are as ask at away back bank
    be because been before best bill bring but buy by call can card change check click close code come confirm could
    customer day details did do does done don't download email enter every fee find first for forward found free friend
    from get give go good got great had has have he hello help her here hey hi him his home how i i'm id if in install
    is it it's just keep know last later let like link login look lost love make many may me meet message money more
    morning my name need new next nice night no not now number of off office ok on one online only open or order other
    our out over paid password pay payment people phone photo pin please police problem really receive reply right safe
    said same say security see send sent she should sign so some someone soon sorry still stop support sure take team
    tell text than thank thanks that that's the their them then there these they thing think this time to today
    tomorrow too transfer try turn two until up update us use very wait want was way we week well went were what when
    where which who why will with work would year yes yesterday you you're your
    """.split()
)
PLACEHOLDER = re.compile(r"<[A-Z_]+_\d+>")
ARABIC = re.compile(r"[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]")
LATIN = re.compile(r"[A-Za-z]")
LATIN_WORD = re.compile(r"[a-z0-9]*[a-z][a-z0-9]*(?:'[a-z]+)?")
# Arabic written in Latin letters uses digits as letters: m3aya, 3ashan, 7abibi. Not 2nd, 3pm or 5k.
DIGIT_AS_LETTER = re.compile(r"^(?:[a-z]+[23578][a-z]+\w*|[23578][a-z]{3,}\w*)$")
ENOUGH_ENGLISH = 0.3


class ScriptLanguageDetector:
    name = "script-and-word-list"
    kind: SlotKind = "stand-in"

    def detect(self, masked_text: str) -> Language:
        text = PLACEHOLDER.sub(" ", masked_text)
        arabic, latin = len(ARABIC.findall(text)), len(LATIN.findall(text))
        if arabic:
            return Language("arz-Arab", 1.0) if arabic >= latin else Language("mixed", 0.6)
        words = LATIN_WORD.findall(text.lower().replace("\u2019", "'"))
        if len(words) < 3:
            return Language("en", 0.5)
        share = sum(w in COMMON_ENGLISH for w in words) / len(words)
        if any(DIGIT_AS_LETTER.match(w) for w in words):
            return Language("mixed", 0.6) if share else Language("arz-Latn", 0.8)
        if share >= ENOUGH_ENGLISH:
            return Language("en", 0.9)
        return Language("mixed", 0.5) if share else Language("other", 0.5)
