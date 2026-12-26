"""Keyed hashes (rule R1). A plain hash of six digits can be guessed in seconds; without the key this one cannot.

And the encryption of what waits for a phone.
"""

import hashlib
import hmac
import secrets
from typing import Literal

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

Purpose = Literal["code", "invite", "refresh", "next_refresh", "account", "queue", "queue_id"]

# Without 0, O, 1, I, L and U: an invite is read aloud and typed by hand.
_INVITE_LETTERS = "23456789ABCDEFGHJKMNPQRSTVWXYZ"
_INVITE_LENGTH = 12

KEY_ID_LENGTH = 16


def keyed_hash(key: str, purpose: Purpose, *parts: str) -> bytes:
    """The purpose is a part of it, so a hash of one kind never fits another."""
    whole = b"".join(len(part.encode()).to_bytes(4, "big") + part.encode() for part in (purpose, *parts))
    return hmac.digest(key.encode(), whole, hashlib.sha256)


class Box:
    """Encrypts with AES-256-GCM. [bound] is where the content belongs: somewhere else it does not open."""

    _NONCE = 12

    def __init__(self, key: str) -> None:
        # Says which key it was, and nothing about the key.
        self.key_id = keyed_hash(key, "queue_id").hex()[:KEY_ID_LENGTH]
        self._cipher = AESGCM(keyed_hash(key, "queue"))

    def close(self, content: bytes, bound: bytes) -> bytes:
        nonce = secrets.token_bytes(self._NONCE)
        return nonce + self._cipher.encrypt(nonce, content, bound)

    def open(self, closed: bytes, bound: bytes) -> bytes:
        """Raises [cryptography.exceptions.InvalidTag] with another key, another place, or when a byte was changed."""
        return self._cipher.decrypt(closed[: self._NONCE], closed[self._NONCE :], bound)


def same(one: bytes, other: bytes) -> bool:
    """Takes the same time for a near miss and for a wild guess."""
    return hmac.compare_digest(one, other)


def new_code() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def new_invite() -> str:
    letters = "".join(secrets.choice(_INVITE_LETTERS) for _ in range(_INVITE_LENGTH))
    return "-".join(letters[at : at + 4] for at in range(0, _INVITE_LENGTH, 4))


def invite_hash(key: str, typed: str) -> bytes:
    """Small letters, spaces and missing lines do not matter."""
    return keyed_hash(key, "invite", "".join(letter for letter in typed.upper() if letter.isalnum()))
