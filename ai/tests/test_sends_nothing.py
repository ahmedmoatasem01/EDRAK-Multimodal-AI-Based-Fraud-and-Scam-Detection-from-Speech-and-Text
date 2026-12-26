"""ONNX Runtime sends events about its use, unless it is told not to before it is loaded (found in task 9.5)."""

import os
import subprocess
import sys

import pytest

LOOK = """
import builtins, importlib, os, sys
before = builtins.__import__
def watched(name, *more, **others):
    if name.split(".")[0] == "onnxruntime" and "onnxruntime" not in sys.modules:
        print("told" if os.environ.get("ORT_DISABLE_TELEMETRY") == "1" else "not told")
    return before(name, *more, **others)
builtins.__import__ = watched
importlib.import_module(sys.argv[1])
print("loaded" if "onnxruntime" in sys.modules else "not loaded")
"""


@pytest.mark.parametrize("module", ["edrak_ai.models.text_onnx", "edrak_ai.models.speech", "edrak_ai.releases"])
@pytest.mark.parametrize("given", [None, "0"])
def test_it_is_told_before_it_is_loaded(module, given):
    env = {name: value for name, value in os.environ.items() if name != "ORT_DISABLE_TELEMETRY"}
    if given is not None:
        env["ORT_DISABLE_TELEMETRY"] = given
    command = [sys.executable, "-c", LOOK, module]
    done = subprocess.run(command, env=env, capture_output=True, text=True, check=True)  # noqa: S603
    assert done.stdout.split("\n")[:2] == ["told", "loaded"]
