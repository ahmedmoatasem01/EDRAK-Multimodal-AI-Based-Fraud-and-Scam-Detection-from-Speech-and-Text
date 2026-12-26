"""The rule packs. A release names one of them.

A new pack is a new file next to this one, with the names of the reference. The copied reference is never edited.
`server/tests/golden` runs the golden set and the mutations for every pack in this list.
"""

from collections.abc import Mapping
from importlib import import_module
from types import ModuleType

from edrak_ai.releases import BadRelease

from .reference import edrak_floor

DEFAULT = "universal@1.2"
PACKS: Mapping[str, str] = {DEFAULT: "edrak_server.engine.reference.edrak_floor"}
_NEEDED = ("Policy", "Tracker", "render", "EPISODE_S", "RECENT_LINK_S", "SLOT_IDLE_DROP_S")


def pack(name: str) -> ModuleType:
    """Raises [BadRelease]."""
    if name not in PACKS:
        raise BadRelease(f"This program has no rule pack {name}. It has: {', '.join(PACKS)}")
    module = import_module(PACKS[name])
    if missing := [one for one in _NEEDED if not hasattr(module, one)]:
        raise BadRelease(f"The rule pack {name} has no {', '.join(missing)}")
    # What was saved with one pack is read by the next one, so that open requests stay open.
    for one in ("Policy", "Tracker"):
        if vars(getattr(module, one)()).keys() != vars(getattr(edrak_floor, one)()).keys():
            raise BadRelease(
                f"The {one} of the rule pack {name} remembers other things. The saved chats need a way over"
            )
    return module
