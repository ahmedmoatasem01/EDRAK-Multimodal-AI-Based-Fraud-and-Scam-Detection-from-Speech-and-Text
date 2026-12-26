"""The checks of the plan on the day a model arrives (phase 9), for one release:

    uv run python tools/check_release.py r-1a2b3c4d5e [<folder of the releases>]

It plays the golden set to the release, with its own models, cut-offs and rules. The words of voice notes and calls are
given, so this says nothing about the speech model. A release passes when

- every answer follows the contracts,
- no answer is one that the golden set forbids ("never", "must not"),
- no private value is in anything that would be stored,
- no message takes longer than 1.5 seconds, and no stretch of a call longer than 3.
"""

import argparse
import json
import re
import sys
import time
from collections import Counter
from pathlib import Path

from edrak_ai.releases import BadRelease
from edrak_server.engine.reference.edrak_floor import RANK
from edrak_server.engine.releases import InUse, Releases
from edrak_server.scan import by_shape, words_of

ROOT = Path(__file__).parents[1]
sys.path.insert(0, str(ROOT / "server/tests/support"))
import golden_set as golden  # noqa: E402

MOST_S = {"chat": 1.5, "voice_note": 1.5, "call": 3.0}


def check(one: InUse) -> tuple[list[str], list[str]]:
    """What is wrong, and what is only worth a look."""
    wrong, look = [], []
    levels: Counter[str] = Counter()
    slowest = dict.fromkeys(MOST_S, 0.0)
    for conversation in golden.CONVERSATIONS:
        playing = golden.replay(conversation, using=one)
        while True:
            began = time.perf_counter()
            step = next(playing, None)
            took = time.perf_counter() - began
            if step is None:
                break
            event, _, outcomes = step
            where = f"{conversation['id']}-{event['seq']}"
            kind = "call" if event["channel"].startswith("call") else event["channel"]
            slowest[kind] = max(slowest[kind], took)
            broken, other = _answer(event, outcomes["U"])
            wrong += [f"{where}: {text}" for text in broken + _form(event, outcomes)]
            look += [f"{where}: {text}" for text in other]
            levels["as wanted" if not broken and not other else "not"] += 1
    for kind, took in slowest.items():
        print(f"slowest {kind.replace('_', ' ')}: {took:.2f} s of {MOST_S[kind]} s")
        if took > MOST_S[kind]:
            wrong.append(f"a {kind.replace('_', ' ')} took {took:.2f} s")
    print(f"answers as wanted: {levels['as wanted']} of {levels.total()}")
    return wrong, look


def _answer(event: dict, one) -> tuple[list[str], list[str]]:
    """Against the golden set. Forbidden, or only not what is wanted."""
    answer, level = event.get("answer", {}), one.decision["level"]
    forbidden = answer.get("must_not", [])
    broken = []
    if level in answer.get("never", []):
        broken.append(f"{level} is never right here")
    elif level == "HELP_NOW" and "help_now_for_benign_done" in forbidden:
        broken.append("HELP NOW for something harmless")
    if "clear_warning" in forbidden and RANK["WARN"] <= RANK[one.level_before] > RANK[level]:
        broken.append(f"the warning went down to {level}")
    if broken or level in answer.get("allowed", [level]):
        return broken, []
    return [], [f"{level}, wanted is {' or '.join(answer['allowed'])}"]


def _form(event: dict, outcomes: dict) -> list[str]:
    found = []
    for one in outcomes.values():
        for name, thing in (("card", one.card), ("s1_output", one.s1_output), ("decision", one.decision)):
            found += [f"the {name} does not follow its contract" for _ in golden.problems(name, thing)[:1]]
        kept = [one.card, one.places, one.s1_output, one.decision, one.requests, one.text, one.state.to_json()]
        stored = json.dumps(kept, ensure_ascii=False)
        # Which one it is must not stand in the output of this tool.
        if any(secret["value"] in stored for secret in event.get("mask", [])) or by_shape(words_of(json.loads(stored))):
            found.append("a private value would be stored")
    return found


def main(arguments: list[str] | None = None) -> int:
    asked = argparse.ArgumentParser()
    asked.add_argument("release", help="its id, or `own` for the stand-ins of the program")
    asked.add_argument("releases", type=Path, nargs="?", default=ROOT / "releases")
    given = asked.parse_args(arguments)
    there = Releases(str(given.releases))
    try:
        one = there.own if given.release == "own" else there.find(given.release)
    except BadRelease as problem:
        print(problem, file=sys.stderr)
        return 1
    print(f"{one.release_id}: {one.components['s1_model']} ({one.slots.text.kind})")
    wrong, look = check(one)
    # The numbers of the conversations in order.
    for title, lines in (("Not as wanted, but allowed to happen", look), ("WRONG", wrong)):
        if lines:
            print(f"{title}: {len(lines)}")
            print(
                "\n".join(
                    f"  {line}" for line in sorted(lines, key=lambda x: [int(n) for n in re.findall(r"\d+", x)[:2]])
                )
            )
    print("Does not pass." if wrong else "Passes.")
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
