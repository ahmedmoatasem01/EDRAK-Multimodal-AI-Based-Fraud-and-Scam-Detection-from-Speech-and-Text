"""Every rule pack passes the golden set, and the golden set notices every mutation of it. The first pack is the copied
rule file: it still does what it did in the research repository.

`run` and `MUTATIONS` come from the copied floor_mutations.py. Its own `main` is not used, because it looks for a fixed
path. Each mutation bends one rule in memory; the golden set must notice every one of them.
"""

import sys
from importlib.util import find_spec
from pathlib import Path

import pytest
from edrak_server.engine import rules
from edrak_server.engine.reference import floor_mutations

CONTRACTS = Path(__file__).parents[3] / "contracts"
SOURCES = {name: Path(find_spec(module).origin).read_text(encoding="utf-8") for name, module in rules.PACKS.items()}
ARGV = [
    "edrak_floor.py",
    str(CONTRACTS / "golden/EDRAK_golden_v0.json"),
    "--schema",
    str(CONTRACTS / "edrak_contracts.schema.json"),
]


@pytest.fixture(autouse=True)
def _keep_argv(monkeypatch):
    monkeypatch.setattr(sys, "argv", sys.argv)  # `run` replaces it


@pytest.mark.parametrize("pack", SOURCES)
def test_golden_set(pack):
    code, summary, first_error = floor_mutations.run(SOURCES[pack], ARGV)
    assert code == 0, first_error
    assert "expectations met 113/113" in summary


def test_there_are_34_mutations():
    assert len(floor_mutations.MUTATIONS) == 34
    assert not floor_mutations.KNOWN_SURVIVORS


@pytest.mark.parametrize("pack", SOURCES)
@pytest.mark.parametrize(
    ("old", "new"), [pytest.param(old, new, id=name) for name, old, new in floor_mutations.MUTATIONS]
)
def test_mutation_is_caught(pack, old, new):
    source = SOURCES[pack]
    assert source.count(old) == 1, "the mutation no longer applies"
    code, _, _ = floor_mutations.run(source.replace(old, new), ARGV)
    assert code != 0, "survived: no golden conversation depends on this rule"
