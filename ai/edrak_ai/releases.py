"""A release (I9): everything that makes a decision, in one folder that never changes (task 9.4).

    releases/r-1a2b3c4d5e/
        release.json      what fills each slot, the cut-offs, and the SHA-256 of every other file
        text/ speech/ ... the files of the models

The name of the folder is made from its content. So a file that was changed, or one that is missing, is noticed before
anything is loaded. docs/AI_PLUGIN_GUIDE.md says how to make one.
"""

from __future__ import annotations

import hashlib
import json
import shutil
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from edrak_ai.interfaces import Json, LiveRecogniser, NoteRecogniser, SlotKind
from edrak_ai.models.speech import LoudVoices, Recogniser
from edrak_ai.models.text_onnx import OnnxTextModel
from edrak_ai.registry import Slots
from edrak_ai.standins.learning import EmptyLearning
from edrak_ai.standins.links import NoLinkModel
from edrak_ai.standins.speech import FixedWords, TypedLiveRecogniser, TypedNoteRecogniser
from edrak_ai.standins.text import KeywordTextModel

SCHEMA = "edrak.release_folder/1"
_ABOUT = "release.json"

# What `use` in release.json can say. A new adapter gets a line here. It is given its folder in the release.
Load = Callable[[Path], Any]
TEXT: dict[str, Load] = {"keywords": lambda _: KeywordTextModel(), "onnx": OnnxTextModel}
# For notes and for calls.
SPEECH: dict[str, Load] = {
    "typed-words": lambda _: (TypedNoteRecogniser(), TypedLiveRecogniser()),
    "fixed-words": lambda _: (Recogniser(FixedWords(), LoudVoices()),) * 2,
}
LINKS: dict[str, Load] = {"none": lambda _: NoLinkModel()}
MEMORY: dict[str, Load] = {"none": lambda _: EmptyLearning()}
_KINDS = {"text": TEXT, "speech": SPEECH, "links": LINKS, "memory": MEMORY}


class BadRelease(Exception):
    """This folder is not used. The text is for the member of the team."""


@dataclass(frozen=True)
class Elsewhere:
    """The speech model runs in the listener. The server only knows its name."""

    name: str
    version: str | None
    kind: SlotKind

    def recognise(self, pcm: bytes) -> Any:
        raise RuntimeError("the speech model runs in the listener")

    def start(self, speaker: str) -> Any:
        raise RuntimeError("the speech model runs in the listener")


@dataclass(frozen=True)
class Release:
    folder: Path
    about: Json

    @property
    def release_id(self) -> str:
        return self.about["release_id"]

    @property
    def components(self) -> Json:
        """As the contract `release` has them."""
        return self.about["components"]

    @property
    def speech(self) -> Json:
        """Two releases with the same one hear in the same way."""
        part = self.about["parts"]["speech"]
        folder = f"{part.get('folder', '')}/"
        return {"part": part, "files": {n: h for n, h in self.about["files"].items() if n.startswith(folder)}}

    def slots(self) -> Slots:
        """For the server. The speech model stays where it is."""
        heard = Elsewhere(**self.about["speech_is"])
        return Slots(
            text=self._load("text"),
            speech_notes=heard,
            speech_calls=heard,
            links=self._load("links"),
            learning=self._load("memory"),
        )

    def recognisers(self) -> tuple[NoteRecogniser, LiveRecogniser]:
        """For the listener."""
        return self._load("speech")

    def _load(self, name: str) -> Any:
        return _load(self.folder, self.about["parts"], name)


def named(slot: object) -> str:
    version = getattr(slot, "version", None)
    name: str = slot.name  # type: ignore[attr-defined]
    return f"{name}@{version}" if version else name


def release_id_of(components: Json, cutoffs: Json, files: Json) -> str:
    """The same content always gives the same id."""
    everything = json.dumps([components, cutoffs, files], sort_keys=True)
    return "r-" + hashlib.sha256(everything.encode()).hexdigest()[:10]


def components_of(slots: Slots, cutoffs: Json, rule_pack: str, masking_rules: str) -> Json:
    notes, calls = named(slots.speech_notes), named(slots.speech_calls)
    return {
        "s1_model": named(slots.text),
        "tokenizer": getattr(slots.text, "tokenizer", None) or "none",
        "thresholds": cutoffs["name"],
        "rule_pack": rule_pack,
        "memory_snapshot": None if slots.learning.name == "none" else named(slots.learning),
        "recogniser": notes if notes == calls else f"{notes} + {calls}",
        "masking_rules": masking_rules,
        "url_model": named(slots.links),
    }


def read(folder: Path) -> Release:
    """Compares every file with what release.json says. Raises [BadRelease]."""
    try:
        about = json.loads((folder / _ABOUT).read_text("utf-8"))
        same = about["schema"] == SCHEMA
        expected = release_id_of(about["components"], about["cutoffs"], about["files"])
    except (OSError, ValueError, KeyError, TypeError) as error:
        raise BadRelease(f"{folder} holds no release that this program knows.") from error
    if not same or about["release_id"] != expected or folder.name != expected:
        raise BadRelease(f"{folder.name}: release.json was changed, or the folder has another name.")
    found = _hashes(folder)
    if wrong := sorted(
        name for name in found.keys() | about["files"].keys() if found.get(name) != about["files"].get(name)
    ):
        raise BadRelease(f"{folder.name}: changed, missing or too many: {', '.join(wrong)}")
    return Release(folder, about)


def make(draft: Path, releases: Path, rule_pack: str, masking_rules: str, look: Callable[[Slots], None]) -> Path:
    """Copies the folder `draft` into `releases` under its id, with a complete release.json. `look` gets the slots with
    the real speech model, and raises when something is wrong with them."""
    try:
        given = json.loads((draft / _ABOUT).read_text("utf-8-sig"))
        parts, cutoffs = {name: given[name] for name in _KINDS}, given["cutoffs"]
        slots = Slots(
            text=_load(draft, parts, "text"),
            speech_notes=_load(draft, parts, "speech")[0],
            speech_calls=_load(draft, parts, "speech")[1],
            links=_load(draft, parts, "links"),
            learning=_load(draft, parts, "memory"),
        )
        components = components_of(slots, cutoffs, given.get("rule_pack", rule_pack), masking_rules)
    except (OSError, ValueError, KeyError, TypeError) as error:
        raise BadRelease(f"{draft / _ABOUT}: {type(error).__name__}: {error}") from error
    look(slots)
    files = _hashes(draft)
    heard = slots.speech_notes
    about = {
        "schema": SCHEMA,
        "release_id": release_id_of(components, cutoffs, files),
        "components": components,
        "parts": parts,
        "speech_is": {"name": heard.name, "version": getattr(heard, "version", None), "kind": heard.kind},
        "cutoffs": cutoffs,
        "files": files,
    }
    folder = releases / about["release_id"]
    if folder.exists():
        read(folder)
        return folder
    unfinished = releases / f".{folder.name}"
    shutil.rmtree(unfinished, ignore_errors=True)
    shutil.copytree(draft, unfinished)
    (unfinished / _ABOUT).write_text(json.dumps(about, indent=2) + "\n", "utf-8")
    unfinished.rename(folder)
    return folder


def _load(folder: Path, parts: Json, name: str) -> Any:
    part, kinds = parts[name], _KINDS[name]
    if part["use"] not in kinds:
        raise BadRelease(f"{name}: this program does not know {part['use']!r}. It knows: {', '.join(kinds)}")
    inside = (folder / part.get("folder", ".")).resolve()
    if not inside.is_relative_to(folder.resolve()):
        raise BadRelease(f"{name}: its folder must lie in the release.")
    return kinds[part["use"]](inside)


def _hashes(folder: Path) -> Json:
    found = {}
    for file in sorted(folder.rglob("*")):
        if file.is_symlink():
            raise BadRelease(f"{file.name}: a link to another place cannot be a part of a release.")
        name = file.relative_to(folder).as_posix()
        if file.is_file() and name != _ABOUT:
            with file.open("rb") as content:
                found[name] = hashlib.file_digest(content, "sha256").hexdigest()
    return found
