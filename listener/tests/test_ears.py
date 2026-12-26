"""Task 9.4: the listener hears with the speech model of the release that the server uses."""

import json

import pytest
from edrak_ai import releases
from edrak_ai.models.speech import LoudVoices, Recogniser
from edrak_ai.standins.speech import FixedWords
from edrak_listener.main import Ears


class Real(FixedWords):
    name, kind = "real-words", "real"


@pytest.fixture
def make(tmp_path, monkeypatch):
    monkeypatch.setitem(releases.SPEECH, "real", lambda folder: (Recogniser(Real(), LoudVoices()),) * 2)
    (tmp_path / "releases").mkdir()

    def run(name: str, speech: dict, words: str = "") -> str:
        draft = tmp_path / name
        (draft / "speech").mkdir(parents=True)
        (draft / "speech/model.bin").write_text(words)
        none = {"use": "none"}
        about = {"text": {"use": "keywords"}, "speech": speech, "links": none, "memory": none}
        (draft / "release.json").write_text(json.dumps(about | {"cutoffs": {"name": name}}), "utf-8")
        return releases.make(draft, tmp_path / "releases", "rules", "masks", lambda slots: None).name

    return run


def test_it_follows_the_server(make, tmp_path):
    speech = {"use": "real", "folder": "speech"}
    first, same = make("first", speech, "a"), make("same", speech, "a")
    other, typed = make("other", speech, "b"), make("typed", {"use": "typed-words"})
    ears = Ears(releases=tmp_path / "releases")
    assert not ears.follow(None)
    assert ears.follow(first)
    heard = ears.live
    assert heard.name == "real-words" and ears.notes is heard
    assert not ears.follow(first)
    # Only the text model changed. A call goes on.
    assert not ears.follow(same)
    assert ears.live is heard
    assert ears.follow(other)
    assert ears.live is not heard
    # A stand-in hears nothing by itself, and so the phones show "Not checked".
    assert ears.follow(typed)
    assert (ears.live, ears.notes) == (None, None)
    assert ears.follow(first)
    assert ears.follow(None)
    assert ears.live is None


def test_a_release_that_is_not_right_hears_nothing(make, tmp_path, capfd):
    name = make("first", {"use": "real", "folder": "speech"}, "a")
    ears = Ears(releases=tmp_path / "releases")
    assert ears.follow(name)
    second = make("second", {"use": "real", "folder": "speech"}, "b")
    (tmp_path / "releases" / second / "speech/model.bin").write_text("c")
    assert ears.follow(second)
    assert ears.live is None
    assert "speech/model.bin" in capfd.readouterr().err


def test_without_a_folder_nothing_changes():
    ears = Ears("live", "notes")
    assert not ears.follow("r-0123456789")
    assert (ears.live, ears.notes) == ("live", "notes")
