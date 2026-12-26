"""Pushes for Android, through Google Firebase."""

import asyncio
import uuid

import firebase_admin
from firebase_admin import credentials, exceptions, messaging

from edrak_server.services.push import RING_S, AddressGone, Busy, Push

# The app makes this channel (app/lib/platform/pushes.dart).
_CHANNEL = "messages"


class Firebase:
    def __init__(self, key_file: str) -> None:
        self._app = firebase_admin.initialize_app(credentials.Certificate(key_file), name=uuid.uuid4().hex)

    async def send(self, address: str, push: Push) -> None:
        # High: otherwise a phone that sleeps hears it much later.
        if push.kind == "call":
            # Without a line: the app itself shows the call (CallPush.kt). Google throws it away when nobody rings any
            # more.
            shown = None
            android = messaging.AndroidConfig(priority="high", ttl=RING_S)
        else:
            shown = messaging.Notification(title=push.line)
            line = messaging.AndroidNotification(tag=push.place(), channel_id=_CHANNEL)
            android = messaging.AndroidConfig(priority="high", notification=line)
        # An installation id. Google calls the older tokens outdated.
        message = messaging.Message(fid=address, data=push.ids(), notification=shown, android=android)
        try:
            await asyncio.to_thread(messaging.send, message, app=self._app)
        except (messaging.UnregisteredError, messaging.SenderIdMismatchError) as error:
            raise AddressGone from error
        except (
            messaging.QuotaExceededError,
            exceptions.UnavailableError,
            exceptions.InternalError,
            exceptions.DeadlineExceededError,
        ) as error:
            raise Busy from error

    async def close(self) -> None:
        # It starts a loop of its own, which only works in another thread.
        await asyncio.to_thread(firebase_admin.delete_app, self._app)
