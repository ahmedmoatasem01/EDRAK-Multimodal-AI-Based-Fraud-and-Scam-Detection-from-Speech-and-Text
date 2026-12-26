"""Task 9.6: the checks on the day a model arrives."""

from functools import partial

import check_release
import golden_set as golden
import pytest
from release_folders import release


def test_a_model_that_reads_everything_right_passes(monkeypatch, capsys):
    perfect = partial(golden.replay)
    monkeypatch.setattr(golden, "replay", lambda conversation, using: perfect(conversation))
    assert check_release.main(["own"]) == 0
    shown = capsys.readouterr().out
    assert "answers as wanted: 113 of 113" in shown
    assert shown.endswith("Passes.\n")


def test_the_stand_in_does_not_pass(capsys):
    """It knows a few words only. That is why a pilot does not start with it by itself."""
    assert check_release.main(["own"]) == 1
    shown = capsys.readouterr().out
    assert "is never right here" in shown
    assert "contract" not in shown and "private value" not in shown
    assert shown.endswith("Does not pass.\n")


def test_a_release_with_an_onnx_model(tmp_path, capsys):
    (tmp_path / "releases").mkdir()
    name = release(tmp_path / "releases", text="random")
    capsys.readouterr()
    assert check_release.main([name, str(tmp_path / "releases")]) == 1
    shown = capsys.readouterr().out
    assert "random@seed-1 (stand-in)" in shown
    # It guesses. But what it says has the right form, holds nothing private, and comes in time.
    assert "contract" not in shown and "private value" not in shown and " took " not in shown


def test_a_slow_model_does_not_pass(monkeypatch, capsys):
    monkeypatch.setattr(check_release, "MOST_S", dict.fromkeys(check_release.MOST_S, 0.0))
    check_release.main(["own"])
    assert "a chat took" in capsys.readouterr().out


@pytest.mark.parametrize("name", ["r-0000000000", "nothing"])
def test_a_release_that_is_not_there(name, capsys, tmp_path):
    assert check_release.main([name, str(tmp_path)]) == 1
    assert "There is no release" in capsys.readouterr().err
