"""Pushes for the iPhone, straight to Apple, so Firebase never runs on an iPhone."""

import time
from pathlib import Path

import httpx
import jwt

from edrak_server.config import Settings
from edrak_server.services.push import AddressGone, Busy, Push

# Apple takes a token for an hour, and does not want a new one more often than every 20 minutes.
_TOKEN_TIME_S = 40 * 60
_GONE = {"BadDeviceToken", "DeviceTokenNotForTopic", "Unregistered", "ExpiredToken"}


class AppleRefused(Exception):
    """A mistake in the settings or in the request."""


class Apple:
    def __init__(self, settings: Settings, transport: httpx.AsyncBaseTransport | None = None) -> None:
        self._key = Path(settings.apns_key_file).read_text("ascii")
        self._key_id = settings.apns_key_id
        self._team_id = settings.apns_team_id
        self._app_id = settings.app_id
        # Apple only speaks HTTP/2.
        self._http = httpx.AsyncClient(base_url=settings.apns_url, http2=True, timeout=10, transport=transport)
        self._token = ""
        self._token_at = 0.0

    async def send(self, address: str, push: Push) -> None:
        headers = {"authorization": f"bearer {self._proof()}", "apns-priority": "10"}
        if push.kind == "call":
            # Wakes the app itself, which shows Apple's own call page. A call is now or never: Apple keeps nothing.
            body = {"aps": {}} | push.ids()
            headers |= {"apns-topic": f"{self._app_id}.voip", "apns-push-type": "voip", "apns-expiration": "0"}
        else:
            body = {"aps": {"alert": {"title": push.line}, "sound": "default"}} | push.ids()
            headers |= {
                "apns-topic": self._app_id,
                "apns-push-type": "alert",
                "apns-collapse-id": push.place(),
            }
        try:
            answer = await self._http.post(f"/3/device/{address}", json=body, headers=headers)
        except httpx.TransportError as error:
            # Its text holds the address.
            raise Busy from error
        if answer.status_code == 200:
            return
        try:
            reason = str(answer.json()["reason"])
        except (ValueError, KeyError, TypeError):
            reason = ""
        if reason in _GONE or answer.status_code == 410:
            raise AddressGone
        if reason == "ExpiredProviderToken":
            self._token = ""
            raise Busy
        if answer.status_code == 429 or answer.status_code >= 500:
            raise Busy
        raise AppleRefused

    def _proof(self) -> str:
        now = time.time()
        if not self._token or now - self._token_at > _TOKEN_TIME_S:
            claims = {"iss": self._team_id, "iat": int(now)}
            self._token = jwt.encode(claims, self._key, algorithm="ES256", headers={"kid": self._key_id})
            self._token_at = now
        return self._token

    async def close(self) -> None:
        await self._http.aclose()
