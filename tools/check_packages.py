"""Asks osv.dev whether a package that EDRAK uses has a known security hole: `uv run python tools/check_packages.py`.

It sends the names and versions of the public packages in uv.lock and app/pubspec.lock, and nothing else.
"""

import re
import sys
import tomllib
from pathlib import Path

import httpx

ROOT = Path(__file__).parents[1]
_API = "https://api.osv.dev/v1"


def packages() -> list[tuple[str, str, str]]:
    python = tomllib.loads((ROOT / "uv.lock").read_text("utf-8"))["package"]
    found = [("PyPI", one["name"], one["version"]) for one in python if "registry" in one.get("source", {})]
    dart = (ROOT / "app/pubspec.lock").read_text("utf-8")
    for name, rest in re.findall(r"^  (\w+):\n((?:    .*\n)+)", dart, re.MULTILINE):
        if "source: hosted" in rest:
            found.append(("Pub", name, re.findall(r'version: "(.+?)"', rest)[0]))
    return found


def ask(path: str, body: dict | None = None) -> dict:
    answer = httpx.request("POST" if body else "GET", f"{_API}/{path}", json=body, timeout=30)
    return answer.raise_for_status().json()


def holes(some: list[tuple[str, str, str]]) -> list[str]:
    questions = [{"package": {"ecosystem": where, "name": name}, "version": version} for where, name, version in some]
    lines = []
    for one, answer in zip(some, ask("querybatch", {"queries": questions})["results"], strict=True):
        for hole in answer.get("vulns", []):
            about = ask(f"vulns/{hole['id']}")
            lines.append(" ".join([*one, hole["id"], about.get("summary", "")]))
    return lines


def main() -> int:
    # So that nothing found means nothing there: this old one has many.
    if not holes([("PyPI", "jinja2", "2.4.1")]):
        print("osv.dev does not answer as expected")
        return 1
    every = packages()
    found = holes(every)
    print(*found, f"{len(every)} packages, {len(found)} known holes", sep="\n")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
