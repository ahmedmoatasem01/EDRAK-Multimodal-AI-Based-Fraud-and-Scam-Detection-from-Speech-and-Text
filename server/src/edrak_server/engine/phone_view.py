"""A decision as the phone gets it (Appendix C): the item of kind `decision`, without its type, kind and id."""

import uuid
from datetime import datetime
from typing import Any

from . import marks
from .reference.edrak_floor import render

Json = dict[str, Any]

# Copied from the decision contract (I7).
_COPIED = ("level", "reason", "help", "ui", "slots")


def item(
    card: Json,
    places: Json,
    decision: Json,
    decision_seq: int,
    event_id: uuid.UUID,
    decided_at: datetime,
    *,
    by_itself: bool,
    with_rules: bool,
) -> Json:
    """[by_itself]: made by time or by the person. Then it says nothing about the message."""
    content = {
        "conversation_id": card["conversation_id"],
        "event_id": str(event_id),
        "card_id": decision["card_id"],
        "revision": decision["revision"],
        "decision_seq": decision_seq,
        "decided_at": decided_at.timestamp(),
        **{name: decision[name] for name in _COPIED},
        "text": render(decision),
    }
    if not by_itself:
        content |= {
            "checked": decision["checked"],
            "links": links(card, places, event_id),
            # A call leaves no words on the phone that could be marked.
            "marks": [] if card["call_id"] else marked(card, places, decision, event_id),
        }
    if card["note_id"]:
        content |= {"note_id": card["note_id"], "part": card["part"]}
    if with_rules:
        content["rules"] = decision["rules"]
    return content


def marked(card: Json, places: Json, decision: Json, event_id: uuid.UUID) -> list[Json]:
    """The words that name what was asked for: places in a text, times in a voice note."""
    start, end = ("start", "end") if card["speech"] is None else ("from_s", "to_s")
    return [{"event_id": str(event_id), start: a, end: b} for a, b in marks.shown(places, decision)]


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
