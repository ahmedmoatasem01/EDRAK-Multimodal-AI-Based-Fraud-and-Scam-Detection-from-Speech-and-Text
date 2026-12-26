"""A decision as the phone gets it (Appendix C): the item of kind `decision`, without its type, kind and id."""

import uuid
from datetime import datetime
from typing import Any

from .session import Outcome

Json = dict[str, Any]

# Copied from the decision contract (I7).
_COPIED = ("level", "reason", "help", "ui", "slots")


def item(outcome: Outcome, event_id: uuid.UUID, now: datetime, *, with_rules: bool = False) -> Json:
    card, decision = outcome.card, outcome.decision
    content = {
        "conversation_id": card["conversation_id"],
        "event_id": str(event_id),
        "card_id": decision["card_id"],
        "revision": decision["revision"],
        "decision_seq": outcome.decision_seq,
        "decided_at": now.timestamp(),
        **{name: decision[name] for name in _COPIED},
        "text": outcome.text,
        "checked": decision["checked"],
        "links": links(card, outcome.places, event_id),
        "marks": [],
    }
    if card["note_id"]:
        content |= {"note_id": card["note_id"], "part": card["part"]}
    if with_rules:
        content["rules"] = decision["rules"]
    return content


def links(card: Json, places: Json, event_id: uuid.UUID) -> list[Json]:
    """The links of the message, with the site that is shown and the risk."""
    return [
        {
            "event_id": str(event_id),
            "start": start,
            "end": end,
            "site": link["registered_domain"],
            "risk": link["risk"],
        }
        for link, (start, end) in zip(card["links"], places["links"], strict=True)
    ]
