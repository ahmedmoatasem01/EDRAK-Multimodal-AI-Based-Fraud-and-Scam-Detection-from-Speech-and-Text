"""Task 9.3: the way of a speech model into EDRAK."""

import json
from pathlib import Path

import numpy as np
import onnx
import pytest
from edrak_ai import checks
from edrak_ai.checks import silence, tone
from edrak_ai.interfaces import Word
from edrak_ai.models.speech import Heard, LoudVoices, Recogniser, SileroVoices
from edrak_ai.standins.speech import FixedWords
from onnx import TensorProto, helper

CONTRACT = json.loads((Path(__file__).parents[2] / "contracts/edrak_contracts.schema.json").read_text(encoding="utf-8"))


class Script:
    """Hears one word in each second. The words are given for each reading, or are always the same."""

    name, version, kind = "script", "1", "real"

    def __init__(self, *readings: str, no_speech: float = 0) -> None:
        self.readings, self.no_speech, self.lengths = list(readings), no_speech, []

    def transcribe(self, sound):
        assert sound.dtype == np.float32 and np.abs(sound).max() <= 1
        self.lengths.append(len(sound) / 16_000)
        words = (self.readings.pop(0) if len(self.readings) > 1 else self.readings[0]).split()
        return Heard([Word(w, n, n + 1, 0.8) for n, w in enumerate(words)], self.no_speech)


def fed(stream, sound: bytes, piece_s: float = 0.2):
    size, found = int(piece_s * 32_000) // 2 * 2, []
    for at in range(0, len(sound), size):
        found += stream.feed(sound[at : at + size])
    return found


def said(found):
    return [(one.segment_id, one.final, " ".join(w.w for w in one.transcript.words)) for one in found]


@pytest.mark.parametrize("name", ["speech_notes", "speech_calls"])
def test_fixed_words_pass_the_shared_test(name):
    assert checks.check(name, Recogniser(FixedWords(), LoudVoices()), CONTRACT) == []


def test_a_pause_ends_a_stretch():
    ears = Recogniser(Script("a b"), LoudVoices())
    stream = ears.start("x")
    found = fed(stream, silence(5) + tone(1.5) + silence(1) + tone(1) + silence(0.3) + tone(0.2) + silence(0.6))
    assert said(found) == [("0", True, "a b"), ("1", True, "a b")]
    assert stream.finish() == []
    # The times count from the first sound of the stream. A little from before the voice is read too.
    assert found[0].transcript.words[0].start_s == pytest.approx(4.7, abs=0.05)
    assert found[1].transcript.words[0].start_s == pytest.approx(7.2, abs=0.05)
    assert found[1].transcript.words[-1].end_s <= 5 + 1.5 + 1 + 1 + 0.3 + 0.2 + 0.6


def test_only_words_on_which_two_readings_agree_are_provisional():
    model = Script("send me", "send my code", "Send me, the coat", "send me the code now", "send me the code now")
    stream = Recogniser(model, LoudVoices()).start("x")
    found = fed(stream, tone(8.5))
    assert said(found) == [("0", False, "send"), ("0", False, "send me the")]
    assert said(fed(stream, silence(1))) == [("0", True, "send me the code now")]
    assert [round(one) for one in model.lengths] == [2, 4, 6, 8, 9]


def test_nobody_waits_longer_than_thirty_seconds():
    model = Script("a")
    stream = Recogniser(model, LoudVoices()).start("x")
    finals = [one for one in fed(stream, tone(65)) + stream.finish() if one.final]
    assert [one.segment_id for one in finals] == ["0", "1", "2"]
    assert max(model.lengths) <= 30
    assert [round(one.transcript.words[0].start_s) for one in finals] == [0, 30, 60]


def test_behind_it_reads_only_what_is_new():
    """Ten seconds that waited are read once, not five times."""
    model = Script("a")
    Recogniser(model, LoudVoices()).start("x").feed(tone(10))
    assert len(model.lengths) == 1


def test_words_from_nothing_are_dropped():
    knock = silence(1) + tone(0.05) + silence(1)
    thin = b"".join(tone(0.1) + silence(0.4) for _ in range(6)) + silence(1)
    for sound, no_speech in ((silence(20), 0), (knock, 0), (thin, 0), (tone(2) + silence(1), 0.7)):
        ears = Recogniser(Script("thank you for watching", no_speech=no_speech), LoudVoices())
        assert fed(ears.start("x"), sound) == []
        assert ears.recognise(sound).words == ()


def test_provisional_words_are_taken_back():
    stream = Recogniser(Script("send it", "send it", ""), LoudVoices()).start("x")
    assert said(fed(stream, tone(5) + silence(1))) == [("0", False, "send it"), ("0", True, "")]


def test_a_note_keeps_its_times_and_says_when_a_voice_gave_no_words():
    heard = Recogniser(Script("a b"), LoudVoices()).recognise(tone(2) + silence(6) + tone(2))
    assert [(one.w, round(one.start_s)) for one in heard.words] == [("a", 0), ("b", 1), ("a", 8), ("b", 9)]
    assert heard.mean_conf == pytest.approx(0.8)
    assert heard.speech_ratio == pytest.approx(0.4, abs=0.02)
    empty = Recogniser(Script(""), LoudVoices()).recognise(tone(2))
    assert empty.words == () and empty.mean_conf is None and empty.speech_ratio > 0.9


def test_two_words_in_one_and_times_outside_are_put_right():
    class Loose(Script):
        def transcribe(self, sound):
            return Heard([Word(" the code", -0.1, 1, 0.8), Word("", 1, 1, 0.8), Word("now", 1, 99, 0.8)])

    words = Recogniser(Loose(""), LoudVoices()).recognise(tone(2)).words
    assert [(one.w, one.start_s, one.end_s) for one in words] == [
        ("the", 0, 0.5),
        ("code", 0.5, 1),
        ("now", 1, pytest.approx(2, abs=0.05)),
    ]


@pytest.mark.parametrize("wrong", ["words", "voices"])
def test_what_is_no_number_is_an_error_and_not_silence(wrong):
    class Broken(Script):
        def transcribe(self, sound):
            return Heard([Word("a", 0, float("nan"), 0.8)])

    class Deaf:
        def start(self):
            return lambda window: float("nan")

    ears = Recogniser(Broken("") if wrong == "words" else Script("a"), LoudVoices() if wrong == "words" else Deaf())
    with pytest.raises(ValueError):
        ears.recognise(tone(1))


def test_the_file_of_silero(tmp_path):
    """A network with the same doors as the real file: it says how loud it is, and counts in its state."""
    f, i = TensorProto.FLOAT, TensorProto.INT64
    nodes = [
        helper.make_node("Abs", ["input"], ["loud"]),
        helper.make_node("ReduceMax", ["loud"], ["most"], axes=[1], keepdims=1),
        helper.make_node("Min", ["most", "one"], ["output"]),
        helper.make_node("Add", ["state", "one"], ["stateN"]),
    ]
    graph = helper.make_graph(
        nodes,
        "silero",
        [
            helper.make_tensor_value_info("input", f, [None, 576]),
            helper.make_tensor_value_info("state", f, [2, None, 128]),
            helper.make_tensor_value_info("sr", i, []),
        ],
        [helper.make_tensor_value_info("output", f, [None, 1]), helper.make_tensor_value_info("stateN", f, None)],
        [helper.make_tensor("one", f, [1], [1.0])],
    )
    model = helper.make_model(graph, opset_imports=[helper.make_opsetid("", 17)])
    model.ir_version = 10
    onnx.save(model, tmp_path / "silero_vad.onnx")
    voice = SileroVoices(tmp_path / "silero_vad.onnx").start()
    loud, quiet = np.full(512, 0.75, np.float32), np.zeros(512, np.float32)
    # After the loud one its last 64 samples are given again.
    assert [voice(quiet), voice(loud), voice(quiet), voice(quiet)] == [0, 0.75, 0.75, 0]
