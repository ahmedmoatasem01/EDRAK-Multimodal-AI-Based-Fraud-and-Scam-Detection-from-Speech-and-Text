"""Stand-in for the link model: no score. The look-alike, age and reputation rules still work without it."""

from __future__ import annotations

from edrak_ai.interfaces import SlotKind


class NoLinkModel:
    name = "none"
    kind: SlotKind = "stand-in"

    def lexical_risk(self, address: str) -> float | None:
        return None
