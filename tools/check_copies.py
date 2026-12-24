"""Checks that every file listed in contracts/SOURCE.md is still the exact copy it was (task 0.3).

Compares the SHA-256 of the bytes. Also fails when design/ui_handoff/ holds a file that SOURCE.md does not list.

Usage, from anywhere:  python tools/check_copies.py
"""

import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ROW = re.compile(r"^\| `[^`]+` \| `([^`]+)` \| `([0-9a-f]{64})` \|$", re.M)
CLOSED_FOLDER = "design/ui_handoff"  # holds copies only
AT_LEAST = 56  # 15 files of Appendix F and 41 of the UI handoff: a damaged table must not pass as "nothing to check"


def problems(root):
    rows = ROW.findall((root / "contracts/SOURCE.md").read_text(encoding="utf-8"))
    found = []
    if len(rows) < AT_LEAST:
        found.append(f"contracts/SOURCE.md lists {len(rows)} files, expected at least {AT_LEAST}")
    for name, expected in rows:
        path = root / name
        if not path.is_file():
            found.append(f"missing: {name}")
        elif hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            found.append(f"changed: {name}")
    listed = {name for name, _ in rows}
    for path in sorted((root / CLOSED_FOLDER).rglob("*")):
        name = path.relative_to(root).as_posix()
        if path.is_file() and name not in listed:
            found.append(f"not listed in SOURCE.md: {name}")
    return len(rows), found


def main():
    count, found = problems(ROOT)
    for line in found:
        print("ERROR", line)
    print(f"copies: {count} files checked, {len(found)} problems")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
