"""Checks the proof of Google that a person signs in. Google is asked only for its public keys, never about a person."""

import asyncio
from dataclasses import dataclass
from datetime import datetime
from typing import Protocol

import jwt

from edrak_server.config import Settings
from edrak_server.errors import ApiError
from edrak_server.logging import log

_KEYS = "https://www.googleapis.com/oauth2/v3/certs"
_ISSUERS = ("accounts.google.com", "https://accounts.google.com")
# The clocks of two servers are never exactly the same.
_LEEWAY_S = 60


@dataclass(frozen=True)
class GooglePerson:
    subject: str
    email: str


class KeySource(Protocol):
    def get_signing_key_from_jwt(self, token: str) -> jwt.PyJWK: ...


class Google:
    def __init__(self, settings: Settings, keys: KeySource | None = None) -> None:
        self._client_id = settings.google_client_id
        # Keeps the keys for an hour.
        self._keys = keys or jwt.PyJWKClient(_KEYS, lifespan=3600, timeout=10)

    async def check(self, id_token: str, now: datetime) -> GooglePerson:
        if not self._client_id:
            raise ApiError(403, "google_off")
        try:
            key = await asyncio.to_thread(self._keys.get_signing_key_from_jwt, id_token)
            claims = jwt.decode(
                id_token,
                key,
                algorithms=["RS256"],
                # Only a proof that was made for EDRAK. One for another app would let that app sign in here.
                audience=self._client_id,
                issuer=_ISSUERS,
                options={"require": ["aud", "iss", "exp", "iat", "sub"], "verify_exp": False, "verify_iat": False},
            )
            if not int(claims["iat"]) - _LEEWAY_S <= now.timestamp() < int(claims["exp"]) + _LEEWAY_S:
                raise ApiError(401, "google_wrong")
        except jwt.PyJWKClientConnectionError as error:
            log("google_keys_failed", error=error)
            raise ApiError(503, "server_error") from error
        except (jwt.PyJWTError, ValueError, TypeError) as error:
            raise ApiError(401, "google_wrong") from error
        # Without this somebody could write another person's address into a Google account.
        if claims.get("email_verified") is not True or not isinstance(claims.get("email"), str):
            raise ApiError(403, "google_wrong")
        return GooglePerson(str(claims["sub"]), claims["email"])
