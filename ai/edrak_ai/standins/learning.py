"""Stand-in for pattern memory, the learning loop and the Guardian: an empty memory, and no release is judged."""

from __future__ import annotations

from edrak_ai.interfaces import ConfirmedPattern, Json, ReleaseCheck, SlotKind


class EmptyLearning:
    name = "none"
    kind: SlotKind = "stand-in"

    def matches(self, action: str, masked_text: str) -> list[ConfirmedPattern]:
        return []

    def check_release(self, release: Json) -> ReleaseCheck:
        return ReleaseCheck(verdict="pending")
