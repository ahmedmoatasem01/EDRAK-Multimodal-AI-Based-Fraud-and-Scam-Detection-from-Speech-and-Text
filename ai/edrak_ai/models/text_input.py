"""What a text model reads: at most 128 tokens (design A6), made of the open requests, the message before, and this one.

    [CLS] [open] share a code · send money [prev] [me] Who is this? [now] [other] The bank. Send me the code. [SEP]

The training must use this same class. Otherwise the model sees something in the app that it never learned.

A message that is too long is read in several pieces that overlap, so that nothing in it stays unread.
"""

from __future__ import annotations

import re
from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path

from tokenizers import Tokenizer

from edrak_ai.interfaces import Json

MOST_FOR_OPEN = 24
MOST_FOR_PREVIOUS = 40
OVERLAP = 16
SHORTEST, LONGEST = 100, 128

_THINGS = {
    "MONEY": "money",
    "OTP": "a code",
    "PIN": "a pin",
    "PASSWORD": "a password",
    "CARD": "card details",
    "ACCOUNT_LOGIN": "a login",
    "ACCESS_ID": "an access id",
    "REMOTE_ACCESS": "remote access",
    "APP": "an app",
    "LINK": "a link",
    "NATIONAL_ID": "an id card",
    "PHOTOS": "photos",
    "IBAN": "a bank account number",
    "CHANNEL": "another app",
    "SETTING": "a setting",
    "VERIFICATION": "a check",
}
_DOING = {
    "TRANSFER_VALUE": "send",
    "DISCLOSE_SECRET": "share",
    "GRANT_ACCESS": "give",
    "OPEN_OR_EXECUTE": "open",
    "CHANGE_SECURITY_SETTING": "change",
    "BYPASS_VERIFICATION": "skip",
    "MOVE_CHANNEL": "move to",
    "RECEIVE_OR_FORWARD_FUNDS": "pass on",
    "SEND_MEDIA": "send a picture of",
}


_HIDDEN = re.compile(r"(<[A-Z_]+_\d+>)")


def _written(card: Json) -> str:
    """Typed text as it is. Speech in small letters and without signs, because every recogniser sets them differently
    (design 9.3, A4.7). `<OTP_1>` stays as it is."""
    text = card["text"]["masked"]
    if card["text"]["source"] != "asr":
        return text
    parts = _HIDDEN.split(text)
    parts[::2] = [re.sub(r"[^\w\s']|_", "", re.sub(r"[-\u2013/]", " ", one.lower())) for one in parts[::2]]
    return "".join(parts)


@dataclass(frozen=True)
class Tags:
    """Each one is a special token of the tokenizer."""

    begin: str = "[CLS]"
    end: str = "[SEP]"
    open: str = "[open]"
    previous: str = "[prev]"
    current: str = "[now]"
    me: str = "[me]"
    other: str = "[other]"


class TextInput:
    def __init__(self, tokenizer_file: Path, tags: Tags, max_tokens: int) -> None:
        if not SHORTEST <= max_tokens <= LONGEST:
            raise ValueError(f"max_tokens must be from {SHORTEST} to {LONGEST}")
        self._tokenizer = Tokenizer.from_file(tokenizer_file).compile()
        self._tags = {name: self._id_of(tag) for name, tag in vars(tags).items()}
        self._max = max_tokens
        self.size = self._tokenizer.get_vocab_size()

    def _id_of(self, tag: str) -> int:
        for number, one in self._tokenizer.added_tokens.items():
            if one.content == tag and one.special:
                return number
        raise ValueError(f"the tokenizer has no special token {tag}")

    def _ids(self, text: str) -> list[int]:
        """Somebody can write "[SEP]" or "[now]" in a message. That is text here, and no sign for the model."""
        return self._tokenizer.encode(
            text, add_special_tokens=False, encode_special_tokens=True, padding=None, truncation=None
        ).ids

    def pieces(self, card: Json, previous: Json | None, open_requests: Sequence[Json]) -> list[list[int]]:
        """One list of tokens for a short message, more for a long one."""
        tags = self._tags
        before = [tags["begin"], *self._open(open_requests), *self._previous(previous)]
        before += [tags["current"], self._speaker(card)]
        words = self._ids(_written(card))
        room = self._max - len(before) - 1
        starts = range(0, max(len(words) - OVERLAP, 1), room - OVERLAP)
        return [[*before, *words[start : start + room], tags["end"]] for start in starts]

    def _open(self, requests: Sequence[Json]) -> list[int]:
        """The newest first. What does not fit is left out."""
        ids: list[int] = []
        for one in sorted(requests, key=lambda one: -one["last_ask_at"]):
            words = f"{_DOING[one['action']]} {_THINGS.get(one['object_type'], 'something')}"
            more = self._ids(f"\u00b7 {words}" if ids else words)
            if len(ids) + len(more) >= MOST_FOR_OPEN:
                break
            ids += more
        return [self._tags["open"], *ids] if ids else []

    def _previous(self, card: Json | None) -> list[int]:
        """Its end, which is nearest to this message."""
        if card is None or not card["text"]["language"]["supported"]:
            return []
        ids = self._ids(_written(card))[-(MOST_FOR_PREVIOUS - 2) :]
        return [self._tags["previous"], self._speaker(card), *ids] if ids else []

    def _speaker(self, card: Json) -> int:
        return self._tags["me" if card["sender_role"] == "U" else "other"]
