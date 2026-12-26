"""The text model at its place in the engine: what it gets, and what the rules get from it (rules L2 and L3)."""

import time
from collections.abc import Sequence
from dataclasses import dataclass
from typing import Any

from edrak_ai.interfaces import TextModel

from .reference.edrak_floor import TACTICS
from .releases import CUTOFFS, Cutoffs

Json = dict[str, Any]


@dataclass(frozen=True)
class Reading:
    # What the model said, with its probabilities. This is stored.
    raw: Json
    # What passed the cut-offs, as certain. This goes to the tracker and the rules, which compare with a fixed 0.5.
    certain: Json
    # One id for each ask and each update of `certain`, in the same order.
    refs: dict[str, list[str]]
    # The reader gave the ids. Only the reader of the golden set does.
    given_ids: bool = False


class Reader:
    def __init__(self, model: TextModel, cutoffs: Cutoffs = CUTOFFS) -> None:
        self._model, self._cutoffs = model, cutoffs

    def read(self, card: Json, previous: Json | None, open_requests: Sequence[Json]) -> Reading:
        """`previous` is the card before this one in the chat, `open_requests` are contract `slot` objects."""
        text = card["text"]
        if text["source"] == "none" or not text["masked"].strip() or not text["language"]["supported"]:
            return nothing_read(card)
        start = time.perf_counter()
        got = self._model.read(card, previous, open_requests)
        raw = got.output | {"latency_ms": round((time.perf_counter() - start) * 1000, 3)}
        if (raw["card_id"], raw["revision"]) != (card["card_id"], card["revision"]):
            raise ValueError("the text model answered for another card")
        return self._certain(raw, got.refs)

    def _certain(self, raw: Json, given: Json | None) -> Reading:
        limits = self._cutoffs
        refs: dict[str, list[str]] = {}
        certain = raw | {
            "mentions": [one | {"p": 1.0} for one in raw["mentions"] if one["p"] >= limits.mentions],
            "tactics": {name: float(p >= limits.tactics) for name, p in raw["tactics"].items()},
            "marketing": float(raw["marketing"] >= limits.marketing),
        }
        for part, limit in (("asks", limits.asks), ("updates", limits.updates)):
            own = [f"{raw['card_id']}.{raw['revision']}-{part[0]}{n}" for n in range(len(raw[part]))]
            ids = list(given[part]) if given else own
            if len(ids) != len(raw[part]):
                # The tracker goes through both lists together and would drop the rest without a word.
                raise ValueError("the text model gave ids for something else")
            kept = [(one, ref) for one, ref in zip(raw[part], ids, strict=True) if one["p"] >= limit]
            certain[part] = [one | {"p": 1.0} for one, _ in kept]
            refs[part] = [ref for _, ref in kept]
        return Reading(raw, certain, refs, given is not None)


def nothing_read(card: Json) -> Reading:
    """The output for a card without words, or in a language that no model reads. The model is not asked."""
    empty = {
        "schema": "edrak.s1_output/2",
        "card_id": card["card_id"],
        "revision": card["revision"],
        "read": False,
        "asks": [],
        "mentions": [],
        "updates": [],
        "tactics": dict.fromkeys(TACTICS, 0.0),
        "marketing": 0.0,
        "model": {"name": "none", "version": "0"},
        "latency_ms": 0.0,
    }
    return Reading(empty, empty, {"asks": [], "updates": []})
