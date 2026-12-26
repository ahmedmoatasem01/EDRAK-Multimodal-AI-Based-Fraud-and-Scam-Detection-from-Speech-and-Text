"""What the engine remembers of a chat, for one of its two people: the open requests, the rules, and what is asked from
this person. Everything in it is masked. It is stored after every message and read back before the next one.
"""

import sys
from collections.abc import Iterable
from dataclasses import dataclass, field
from types import ModuleType
from typing import Any

from .masking import NOTHING_ASKED, Asked
from .reference.edrak_floor import Policy, Tracker

Json = dict[str, Any]

# Another number means: this program cannot read it.
VERSION = 1
CLOSED_FOR_S = 90 * 86400  # rule L7
_A_MOMENT_S = 1.0  # the rules keep something until its last second, so it ends just after it


class UnknownState(Exception):
    """Saved by another version of the engine."""


@dataclass
class PersonState:
    tracker: Tracker = field(default_factory=Tracker)
    policy: Policy = field(default_factory=Policy)
    # What the last message of the other person asks from this one. Kinds of values only.
    asked: Asked = NOTHING_ASKED
    # The last card, for the text model.
    previous: Json | None = None
    decision_seq: int = 0
    # The time of the last decision. What ended before it is in that decision already.
    decided_at: float = 0.0

    @property
    def _rules(self) -> ModuleType:
        """The rule pack that this state is with."""
        return sys.modules[type(self.policy).__module__]

    def follow(self, rules: ModuleType) -> None:
        """Another release can have another rule pack. What is remembered goes over to it, and open requests with it."""
        if type(self.policy) is not rules.Policy:
            tracker, policy = rules.Tracker(), rules.Policy()
            _fill(tracker, vars(self.tracker))
            _fill(policy, vars(self.policy))
            self.tracker, self.policy = tracker, policy

    # --- Saving ---
    def to_json(self) -> Json:
        policy = dict(vars(self.policy))
        # JSON knows no sets (rule L10).
        policy["o_run"] = sorted(policy["o_run"])
        policy["flags"] = {rule: list(value) for rule, value in policy["flags"].items()}
        policy["history"] = [list(one) for one in policy["history"]]
        return {
            "tracker": dict(vars(self.tracker)),
            "policy": policy,
            "asked": {"kinds": sorted(self.asked.kinds), "unread": self.asked.unread},
            "previous": self.previous,
            "decision_seq": self.decision_seq,
            "decided_at": self.decided_at,
        }

    @classmethod
    def from_json(cls, saved: Json, version: int = VERSION) -> "PersonState":
        if version != VERSION:
            raise UnknownState(version)
        tracker, policy = Tracker(), Policy()
        _fill(tracker, saved["tracker"])
        _fill(policy, saved["policy"])
        policy.o_run = set(policy.o_run)
        policy.flags = {rule: tuple(value) for rule, value in policy.flags.items()}
        policy.history = [tuple(one) for one in policy.history]
        asked = Asked(frozenset(saved["asked"]["kinds"]), saved["asked"]["unread"])
        return cls(tracker, policy, asked, saved["previous"], saved["decision_seq"], saved["decided_at"])

    # --- Keeping it small (rule L7) ---
    def trim(self, now: float, *, keep_ids: bool) -> None:
        tracker, policy = self.tracker, self.policy
        self.remove(
            s["slot_id"] for s in tracker.slots if s["status"] != "pending" and now - s["status_at"] > CLOSED_FOR_S
        )
        still = {s["slot_id"] for s in tracker.slots if s["status"] == "pending"}
        needed = {card for slot in still for card in policy.slot_info.get(slot, {}).get("link_cards", ())}
        for card in list(policy.card_links):
            recent = now - policy.card_time[card] <= self._rules.RECENT_LINK_S
            if not policy.card_links[card] or not (recent or card in needed):
                del policy.card_links[card], policy.card_time[card], policy.card_from[card]
        for info in policy.slot_info.values():
            info["link_cards"] = [card for card in info["link_cards"] if card in policy.card_links]
        policy.history = policy.history[-1:]
        if not keep_ids:
            # They only serve the check of the golden set.
            tracker.gold_map = {}

    def remove(self, slots: Iterable[str]) -> list[Json]:
        """Takes requests out of the tracker. Gives them back."""
        gone = set(slots)
        out = [s for s in self.tracker.slots if s["slot_id"] in gone]
        if out:
            self.tracker.slots = [s for s in self.tracker.slots if s["slot_id"] not in gone]
            for slot in gone:
                self.policy.slot_info.pop(slot, None)
        return out

    # --- Time (rule L5) ---
    def idle(self, now: float) -> list[str]:
        """The open requests that nobody repeated for 14 days."""
        return [
            s["slot_id"]
            for s in self.tracker.slots
            if s["status"] == "pending" and now - s["last_ask_at"] > self._rules.SLOT_IDLE_DROP_S
        ]

    def next_end(self) -> float | None:
        """When something ends by itself, if nobody writes before."""
        idle_s, episode_s = self._rules.SLOT_IDLE_DROP_S, self._rules.EPISODE_S
        ends = [s["last_ask_at"] + idle_s for s in self.tracker.slots if s["status"] == "pending"]
        ends += [
            s["status_at"] + episode_s for s in self.tracker.slots if s["status"] != "pending" and s["level"] != "SAFE"
        ]
        ends += [at + episode_s for at in (*(at for _, at in self.policy.flags.values()), *self.policy.handed.values())]
        return min((end + _A_MOMENT_S for end in ends if end >= self.decided_at), default=None)


def _fill(thing: Tracker | Policy, saved: Json) -> None:
    if set(saved) != set(vars(thing)):
        raise UnknownState("other fields")
    vars(thing).update(saved)
