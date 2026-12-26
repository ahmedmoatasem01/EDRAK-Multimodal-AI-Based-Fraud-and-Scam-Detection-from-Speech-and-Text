"""Names that people give themselves and others."""

import re
import unicodedata

LONGEST = 80
# They turn the writing around, so that a name could show other letters than it has. The app removes them too.
_TURNING = re.compile("[\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]")
# Letters in name only: they look like nothing.
_EMPTY = {"\u115f", "\u1160", "\u2800", "\u3164", "\uffa0"}


def plain_name(typed: str) -> str:
    """The name as it is saved. Raises [ValueError] when nobody could see it, or when it is too long."""
    without = _TURNING.sub("", typed)
    spaced = "".join(" " if letter.isspace() or unicodedata.category(letter) == "Cc" else letter for letter in without)
    name = " ".join(spaced.split())
    if not 1 <= len(name) <= LONGEST or not any(_is_seen(letter) for letter in name):
        raise ValueError
    return name


def _is_seen(letter: str) -> bool:
    return unicodedata.category(letter)[0] not in "CZ" and letter not in _EMPTY
