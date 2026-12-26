"""Makes a release of a folder with models (docs/AI_PLUGIN_GUIDE.md):

    uv run python tools/make_release.py <draft folder> [<folder of the releases>]

It loads every part, runs the shared test of its slot, and copies all of it under an id that is made of its content.
"""

import argparse
import json
import sys
from pathlib import Path

from edrak_ai.checks import SLOTS, check
from edrak_ai.registry import Slots
from edrak_ai.releases import BadRelease, make
from edrak_server.engine import masking, rules
from edrak_server.engine.releases import Releases, cutoffs_of

ROOT = Path(__file__).parents[1]


def look(slots: Slots) -> None:
    contract = json.loads((ROOT / "contracts/edrak_contracts.schema.json").read_text("utf-8"))
    wrong = []
    for name in SLOTS:
        slot = getattr(slots, name)
        found = check(name, slot, contract)
        print(f"{name:13} {slot.name} ({slot.kind}): {'wrong' if found else 'ok'}")
        wrong += [f"{name} {one}" for one in found]
    if wrong:
        raise BadRelease("The shared test failed:\n  " + "\n  ".join(wrong))


def main(arguments: list[str] | None = None) -> int:
    asked = argparse.ArgumentParser()
    asked.add_argument("draft", type=Path)
    asked.add_argument("releases", type=Path, nargs="?", default=ROOT / "releases")
    given = asked.parse_args(arguments)
    try:
        about = json.loads((given.draft / "release.json").read_text("utf-8-sig"))
        cutoffs_of(about.get("cutoffs", {}))
        rules.pack(about.get("rule_pack", rules.DEFAULT))
        given.releases.mkdir(parents=True, exist_ok=True)
        folder = make(given.draft, given.releases, rules.DEFAULT, masking.VERSION, look)
        # As the server will do it.
        Releases(str(given.releases)).find(folder.name)
    except (BadRelease, OSError, ValueError) as problem:
        print(problem, file=sys.stderr)
        return 1
    print(folder.name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
