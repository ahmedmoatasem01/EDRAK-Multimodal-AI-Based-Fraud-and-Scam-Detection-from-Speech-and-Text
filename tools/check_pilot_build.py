"""Looks into a built pilot app: nothing of the fake back end or of the dev pages may be in it (task 5.9).

python tools/check_pilot_build.py app/build/app/outputs/flutter-apk/app-release.apk
python tools/check_pilot_build.py app/build/ios/iphoneos/Runner.app

It takes the texts and the class names of the code that is not for the pilot, and searches for them in the compiled
app.
"""

import argparse
import json
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "app/lib"
NOT_FOR_THE_PILOT = [LIB / "data/fake", LIB / "features/gallery"]
# A text that every build holds. Without finding it, finding nothing else would prove nothing.
ALWAYS_THERE = "We catch the scams."

STRING = re.compile(r"'((?:[^'\\\n$]|\\.)*)'")
CLASS = re.compile(r"^(?:abstract |final |sealed |base )*(?:class|enum|mixin) (\w+)", re.MULTILINE)


def marks(code: str) -> set[str]:
    """What would show that this code is there: phrases and class names. A single word could stand anywhere."""
    code = re.sub(r"^(?:import|export|part) .*$|^\s*///?.*$", "", code, flags=re.MULTILINE)
    texts = {text for text in STRING.findall(code) if len(text) >= 8 and " " in text and "\\" not in text}
    return texts | {name for name in CLASS.findall(code) if len(name) >= 8}


def forbidden() -> set[str]:
    theirs, ours = set(), []
    for file in LIB.rglob("*.dart"):
        code = file.read_text("utf-8")
        if any(folder in file.parents for folder in NOT_FOR_THE_PILOT):
            theirs |= marks(code)
        else:
            ours.append(code)
    # What the pilot itself says is allowed.
    allowed = set().union(*(marks(code) for code in ours))
    return theirs - allowed


def holds(program: bytes, text: str) -> bool:
    """Dart keeps a text in one byte for each letter, or in two when a letter needs it."""
    try:
        if text.encode("latin-1") in program:
            return True
    except UnicodeEncodeError:
        pass
    return text.encode("utf-16-le") in program


def compiled(app: Path) -> dict[str, bytes]:
    """The Dart code of an Android app (one file) or of an iPhone app (a folder)."""
    if app.is_dir():
        name = "Frameworks/App.framework/App"
        return {name: (app / name).read_bytes()} if (app / name).exists() else {}
    with zipfile.ZipFile(app) as parts:
        return {name: parts.read(name) for name in parts.namelist() if name.endswith("/libapp.so")}


def look(app: Path, server: str) -> list[str]:
    programs = compiled(app)
    if not programs:
        return ["no compiled Dart code in it. Is it a release build?"]
    found = []
    if app.is_dir() and not (app / "PrivacyInfo.xcprivacy").exists():
        found.append("Apple's privacy file is not in it")
    for name, program in programs.items():
        if not holds(program, ALWAYS_THERE):
            found.append(f"{name}: the search does not work, even '{ALWAYS_THERE}' is not found")
        found += [f"{name}: {mark[:70]}" for mark in sorted(forbidden()) if holds(program, mark)]
        if not server.startswith("https://"):
            found.append("no address of the server: EDRAK_SERVER_URL in app/config/pilot.json")
        elif not holds(program, server):
            found.append(f"{name}: not built for {server}")
    return found


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("app", type=Path)
    pilot = json.loads((ROOT / "app/config/pilot.json").read_text("utf-8"))
    parser.add_argument("--server", default=pilot["EDRAK_SERVER_URL"], help="another address than in pilot.json")
    given = parser.parse_args()
    # The texts of the scripts are Arabic, and a Windows terminal cannot write them.
    sys.stdout.reconfigure(errors="replace")
    found = look(given.app, given.server)
    for one in found:
        print("ERROR", one)
    print(f"pilot build: {len(forbidden())} marks searched, {len(found)} problems")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
