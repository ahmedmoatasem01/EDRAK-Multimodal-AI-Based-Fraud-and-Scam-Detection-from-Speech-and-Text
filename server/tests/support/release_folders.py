"""Releases for the tests, made with the tool of the team."""

import json
from pathlib import Path

import make_release
import random_model

CUTOFFS = {"name": "test@1", "asks": 0.5, "mentions": 0.5, "updates": 0.5, "tactics": 0.5, "marketing": 0.5}


def draft(folder: Path, **other) -> Path:
    """`text="random"` adds the model with random numbers."""
    folder.mkdir()
    parts = {"text": {"use": "keywords"}, "speech": {"use": "typed-words"}, "links": {"use": "none"}}
    if other.get("text") == "random":
        random_model.make(folder / "text")
        other["text"] = {"use": "onnx", "folder": "text"}
    about = parts | {"memory": {"use": "none"}, "cutoffs": CUTOFFS} | other
    (folder / "release.json").write_text(json.dumps(about), "utf-8")
    return folder


def release(releases: Path, **other) -> str:
    """Gives back its id."""
    before = {one.name for one in releases.glob("r-*")}
    assert make_release.main([str(draft(releases.parent / f"draft-{len(before)}", **other)), str(releases)]) == 0
    [new] = {one.name for one in releases.glob("r-*")} - before
    return new
