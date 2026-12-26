"""What waits for a phone. The only place where the server keeps the content of a message, and always encrypted."""

import json
import uuid
from datetime import datetime, timedelta
from typing import Literal

from sqlalchemy.ext.asyncio import AsyncSession

from edrak_server.config import Settings
from edrak_server.db import models as m
from edrak_server.services.crypto import Box

Kind = Literal["message", "decision", "call", "contact.gone"]


class Queue:
    def __init__(self, settings: Settings) -> None:
        self._box = Box(settings.queue_key)
        self._time = timedelta(days=settings.queue_days)

    def put(
        self,
        db: AsyncSession,
        recipient: uuid.UUID,
        kind: Kind,
        content: dict,
        now: datetime,
        event_id: uuid.UUID | None = None,
    ) -> uuid.UUID:
        """In the transaction of the caller. [content] is the item of Appendix C, but without its type, kind and id."""
        item_id = uuid.uuid4()
        db.add(
            m.QueueItem(
                item_id=item_id,
                recipient_account_id=recipient,
                event_id=event_id,
                kind=kind,
                payload=self._box.close(json.dumps(content).encode(), _place(item_id, recipient, kind)),
                key_id=self._box.key_id,
                created_at=now,
                expires_at=now + self._time,
            )
        )
        return item_id

    def read(self, item: m.QueueItem) -> dict:
        """As the phone gets it."""
        place = _place(item.item_id, item.recipient_account_id, item.kind)
        content = json.loads(self._box.open(item.payload, place))
        return {"type": "item", "kind": item.kind, "item_id": str(item.item_id)} | content


def _place(item_id: uuid.UUID, recipient: uuid.UUID, kind: str) -> bytes:
    """A row that is copied to another person does not open."""
    return item_id.bytes + recipient.bytes + kind.encode()
