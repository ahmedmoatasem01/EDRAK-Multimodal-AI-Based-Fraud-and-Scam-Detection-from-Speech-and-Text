"""Stand-in for the text model: the keyword rules of the proof of concept."""

from __future__ import annotations

from collections.abc import Sequence

from edrak_ai.interfaces import Json, SlotKind, TextReading
from edrak_ai.standins import stub_s1


class KeywordTextModel:
    """Reads one card at a time. It does not use the card before it or the open requests; a real model does."""

    name = "stub-s1-keyword-rules"
    version = "poc-0.1"
    kind: SlotKind = "stand-in"

    def read(self, card: Json, previous: Json | None, open_requests: Sequence[Json]) -> TextReading:
        # Its ids start again at 0 for each version of a card. The engine makes better ones, as for a real model.
        output, _ = stub_s1.read_card(card, card["sender_role"])
        return TextReading(output=output)
