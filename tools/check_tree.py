"""Checks the skeleton of the repository: the first two levels of Appendix A in docs/PLAN.md (task 0.2).

It reads what git tracks, not the disk, because git does not keep empty folders: a folder that exists only on one
laptop would be missing in a fresh clone.

Usage, from anywhere:  python tools/check_tree.py
"""

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

FOLDERS = [
    ".github/workflows",
    "docs/reference",
    "design/ui_handoff",
    "contracts/fixtures",
    "contracts/golden",
    "app/config",
    "app/lib",
    "app/lib/design",
    "app/packages",
    "app/packages/edrak_calls",
    "app/assets",
    "app/test",
    "app/integration_test",
    "app/android",
    "app/ios",
    "ai/edrak_ai",
    "ai/tests",
    "server/src",
    "server/data",
    "server/migrations",
    "server/tests",
    "listener/src",
    "listener/tests",
    "infra/caddy",
    "infra/livekit",
    "infra/backup",
    "tools",
]
FILES = [".gitignore", ".gitattributes", ".editorconfig", ".env.example"]
# Everything that may stand at the top level. A new name here needs a change of Appendix A first.
TOP_LEVEL = {
    ".github",
    "docs",
    "design",
    "contracts",
    "app",
    "ai",
    "server",
    "listener",
    "infra",
    "tools",
    "CLAUDE.md",
    "README.md",
    ".env.example",
    ".gitignore",
    ".gitattributes",
    ".editorconfig",
    "pyproject.toml",
    "uv.lock",
}
LINE_ENDS = "* text=auto eol=lf"


def tracked_files():
    out = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True).stdout
    return [p for p in out.decode("utf-8").split("\0") if p]


def problems(files, gitattributes):
    found = []
    for folder in FOLDERS:
        if not any(f.startswith(folder + "/") for f in files):
            found.append(f"missing folder (git tracks nothing in it): {folder}/")
    for name in FILES:
        if name not in files:
            found.append(f"missing file: {name}")
    for top in sorted({f.split("/")[0] for f in files} - TOP_LEVEL):
        found.append(f"not in Appendix A: {top}")
    for keep in (f for f in files if f.endswith("/.gitkeep")):
        folder = keep.removesuffix(".gitkeep")
        if any(f.startswith(folder) and f != keep for f in files):
            found.append(f"no longer needed, the folder has files: {keep}")
    if LINE_ENDS not in gitattributes.splitlines():
        found.append(f".gitattributes has no line '{LINE_ENDS}'")
    return found


def main():
    attributes = ROOT / ".gitattributes"
    found = problems(tracked_files(), attributes.read_text(encoding="utf-8") if attributes.exists() else "")
    for line in found:
        print("ERROR", line)
    print(f"tree: {len(FOLDERS)} folders and {len(FILES)} files checked, {len(found)} problems")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
