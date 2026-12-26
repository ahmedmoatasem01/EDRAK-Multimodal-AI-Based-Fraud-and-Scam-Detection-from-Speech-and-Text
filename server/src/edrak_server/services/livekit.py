"""The rooms in which calls happen. LiveKit carries the sound, and the server says who may come in.

Each call has one room, and its name is the id of the call. The server opens it when both people accepted the notice,
and closes it when the call ends. LiveKit opens none by itself, so an old token leads nowhere.
Nothing is recorded: no token allows it. The sound is encrypted on the way, but not from end to end, because the
listener must hear it.
"""

import logging
import uuid
from datetime import timedelta

import aiohttp
from livekit import api
from livekit.api.room_service import RoomService

from edrak_server.config import Settings
from edrak_server.logging import log

# The two people and the listener.
_MOST_PEOPLE = 3
# So long a token opens the door. Whoever is inside stays inside, and LiveKit itself brings back somebody who was lost.
_TOKEN_TIME = timedelta(minutes=5)
# A room in which nobody is goes away, also when the server forgot it.
_EMPTY_S = 60
_ANSWER_S = 5

LISTENER = "listener"


class NoRooms(Exception):
    """LiveKit does not answer."""


class NotFromLiveKit(Exception):
    """A message that LiveKit did not sign."""


class Rooms:
    def __init__(self, settings: Settings) -> None:
        self._id, self._key = settings.livekit_key_id, settings.livekit_key
        self._url = settings.livekit_url
        self._api_url = settings.livekit_api_url
        self._api: api.LiveKitAPI | None = None

    def url(self, host: str) -> str:
        """Where the phones find LiveKit. On a laptop it is the same machine as the server, under the name [host] that
        the phone uses: a real phone and an emulator use different ones."""
        return self._url or f"ws://{host}:7880"

    def phone_token(self, call_id: uuid.UUID, account_id: uuid.UUID) -> str:
        """For one person and one call: speak into the microphone and hear the other one. No picture, no messages."""
        return self._token(
            str(account_id),
            api.VideoGrants(
                room_join=True,
                room=str(call_id),
                can_publish_sources=["microphone"],
                can_publish_data=False,
                can_update_own_metadata=False,
            ),
        )

    def listener_token(self, call_id: uuid.UUID) -> str:
        """Hears and says nothing. LiveKit does not show it to the phones. The notice of rule R3 tells the people."""
        return self._token(
            LISTENER,
            api.VideoGrants(room_join=True, room=str(call_id), can_publish=False, can_publish_data=False, hidden=True),
        )

    def _token(self, who: str, may: api.VideoGrants) -> str:
        return api.AccessToken(self._id, self._key).with_identity(who).with_grants(may).with_ttl(_TOKEN_TIME).to_jwt()

    async def open(self, call_id: uuid.UUID) -> None:
        """A second time changes nothing. Raises [NoRooms]."""
        room = api.CreateRoomRequest(
            name=str(call_id), max_participants=_MOST_PEOPLE, empty_timeout=_EMPTY_S, departure_timeout=_EMPTY_S
        )
        try:
            await self._rooms().create_room(room)
        except (api.TwirpError, aiohttp.ClientError, TimeoutError) as error:
            raise NoRooms from error

    async def close(self, call_id: uuid.UUID) -> None:
        """Whoever is still inside is out."""
        try:
            await self._rooms().delete_room(api.DeleteRoomRequest(room=str(call_id)))
        except (api.TwirpError, aiohttp.ClientError, TimeoutError) as error:
            # It was never opened, or it is closed already. If LiveKit is away, the room ends when both have left.
            if not _is_unknown(error):
                log("room_not_closed", level=logging.WARNING, error=error, call_id=call_id)

    async def answers(self) -> bool:
        try:
            await self._rooms().list_rooms(api.ListRoomsRequest(names=["nobody"]))
        except (api.TwirpError, aiohttp.ClientError, TimeoutError):
            return False
        return True

    async def inside(self, call_id: uuid.UUID) -> set[uuid.UUID]:
        """Whose phones are connected in the room now. Raises [NoRooms]."""
        try:
            found = await self._rooms().list_participants(api.ListParticipantsRequest(room=str(call_id)))
        except (api.TwirpError, aiohttp.ClientError, TimeoutError) as error:
            if _is_unknown(error):
                return set()
            raise NoRooms from error
        # Before that its sound does not flow yet.
        here = [one.identity for one in found.participants if one.state == api.ParticipantInfo.ACTIVE]
        return {uuid.UUID(one) for one in here if one != LISTENER}

    def read(self, body: str, token: str) -> uuid.UUID | None:
        """A message of LiveKit: in which call something happened. None when it is about no call.
        Raises [NotFromLiveKit]."""
        try:
            event = api.WebhookReceiver(api.TokenVerifier(self._id, self._key)).receive(body, token)
        except Exception as error:
            # The package raises many kinds, and the text of some holds the message.
            raise NotFromLiveKit from error
        try:
            return uuid.UUID(event.room.name)
        except ValueError:
            return None

    def _rooms(self) -> RoomService:
        if self._api is None:
            # Only now, because it belongs to the loop in which it is made.
            timeout = aiohttp.ClientTimeout(total=_ANSWER_S)
            self._api = api.LiveKitAPI(self._api_url, self._id, self._key, timeout=timeout)
        return self._api.room

    async def aclose(self) -> None:
        if self._api is not None:
            await self._api.aclose()


def _is_unknown(error: Exception) -> bool:
    return isinstance(error, api.TwirpError) and error.code == api.TwirpErrorCode.NOT_FOUND
