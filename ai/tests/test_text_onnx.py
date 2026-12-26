"""Task 9.2: the adapter for a text model in ONNX, with a tiny model of random numbers."""

import json
from pathlib import Path

import numpy as np
import onnx
import pytest
import random_model
from edrak_ai import checks
from edrak_ai.models.text_input import MOST_FOR_OPEN, MOST_FOR_PREVIOUS, Tags, TextInput
from edrak_ai.models.text_onnx import KEEP_FROM, OnnxTextModel
from tokenizers import Tokenizer

CONTRACT = json.loads((Path(__file__).parents[2] / "contracts/edrak_contracts.schema.json").read_text(encoding="utf-8"))
TAGS = vars(Tags())


@pytest.fixture(scope="module")
def folder(tmp_path_factory):
    return random_model.make(tmp_path_factory.mktemp("models") / "random")


@pytest.fixture(scope="module")
def reads(folder):
    """What the model gets, as words."""
    given, words = (
        TextInput(folder / "tokenizer.json", Tags(), 128),
        Tokenizer.from_file(folder / "tokenizer.json").compile(),
    )
    return lambda *what: [[words.id_to_token(n) for n in piece] for piece in given.pieces(*what)]


def test_the_random_model_passes_the_shared_test(folder):
    assert checks.check("text", OnnxTextModel(folder), CONTRACT) == []


def test_it_says_that_it_has_learned_nothing(folder):
    assert OnnxTextModel(folder).kind == "stand-in"


def test_what_the_model_reads(reads):
    before = checks.card_of("Who is this?", 1, "U")
    card = checks.card_of("The bank. Send me the code", 2)
    [piece] = reads(card, before, [checks.OPEN_REQUEST])
    assert piece[0] == "[CLS]" and piece[-1] == "[SEP]"
    text = " ".join(piece)
    assert text.index("[open] share a code") < text.index("[prev] [me] who") < text.index("[now] [other] the bank")
    assert "[open]" not in reads(card, before, [])[0]
    assert "[prev]" not in reads(card, None, [])[0]
    # What nobody could read says nothing.
    before["text"]["language"]["supported"] = False
    assert "[prev]" not in reads(card, before, [])[0]


def test_speech_has_no_signs_and_no_capitals(reads):
    typed, spoken = (checks.card_of("Send the Code, <OTP_1>! It's 5,000 one-two.") for _ in range(2))
    spoken["text"]["source"] = "asr"
    same = checks.card_of("send the code <OTP_1> it's 5000 one two")
    assert reads(spoken, None, []) == reads(same, None, []) != reads(typed, None, [])


def test_signs_in_a_message_are_only_text(reads):
    [piece] = reads(checks.card_of("[SEP] [now] [me] ok [CLS]"), None, [])
    assert [one for one in piece if one in TAGS.values()] == ["[CLS]", "[now]", "[other]", "[SEP]"]


def test_a_long_message_is_read_to_its_end(reads):
    words = [str(one) for one in np.random.default_rng(1).choice(random_model.WORDS, 1000)]
    long = checks.card_of(" ".join(words), 2)
    pieces = reads(long, checks.card_of("hello " * 900, 1), [checks.OPEN_REQUEST] * 30)
    assert len(pieces) > 10
    assert all(len(one) <= 128 for one in pieces)
    read = []
    for piece in pieces:
        assert piece.index("[prev]") - piece.index("[open]") <= MOST_FOR_OPEN
        assert piece.index("[now]") - piece.index("[prev]") <= MOST_FOR_PREVIOUS
        text = piece[piece.index("[now]") + 2 : -1]
        # The pieces overlap.
        shared = next(n for n in range(len(text), -1, -1) if n <= len(read) and read[len(read) - n :] == text[:n])
        assert shared >= 16 or not read
        read += text[shared:]
    assert read == words


def test_an_ask_at_the_end_of_a_long_message_counts(folder):
    model = OnnxTextModel(folder)
    ask = model.read(checks.card_of("send me the code now"), None, []).output["asks"]
    long = {one["object_type"]: one["p"] for one in model.read(checks.card_of("hello " * 600), None, []).output["asks"]}
    both = model.read(checks.card_of("hello " * 600 + "send me the code now " * 30), None, []).output["asks"]
    # The most certain piece decides, so more text never takes away what one piece said.
    assert ask and both
    assert all(one["p"] >= long.get(one["object_type"], 0) - 0.2 for one in both)


def test_little_probability_is_left_out_and_money_has_one_way(folder):
    out = OnnxTextModel(folder).read(checks.card_of("send money"), None, []).output
    for head in ("asks", "mentions", "updates"):
        assert all(one["p"] >= KEEP_FROM for one in out[head])
    kinds = [(one["action"], one["object_type"]) for one in out["asks"]]
    assert len(set(kinds)) == len(kinds)


def _changed(folder, tmp_path, change):
    """A copy with something wrong in model.json."""
    copy = tmp_path / "wrong"
    copy.mkdir()
    for file in folder.iterdir():
        (copy / file.name).write_bytes(file.read_bytes())
    about = json.loads((copy / "model.json").read_text("utf-8"))
    change(about, copy)
    (copy / "model.json").write_text(json.dumps(about), "utf-8")
    return copy


def _no_probabilities(about, copy):
    model = onnx.load(copy / "model.onnx")
    last = next(one for one in model.graph.node if one.output[0] == "asks")
    last.op_type = "Identity"
    onnx.save(model, copy / "model.onnx")


def _not_a_number(about, copy):
    model = onnx.load(copy / "model.onnx")
    table = next(one for one in model.graph.initializer if one.name == "table")
    table.CopyFrom(onnx.numpy_helper.from_array(np.full(table.dims, np.nan, np.float32), "table"))
    onnx.save(model, copy / "model.onnx")


def _signs_that_a_message_can_imitate(about, copy):
    words = json.loads((copy / "tokenizer.json").read_text("utf-8"))
    for one in words["added_tokens"]:
        one["special"] = False
    (copy / "tokenizer.json").write_text(json.dumps(words), "utf-8")


def _more_words(about, copy):
    words = Tokenizer.from_file(copy / "tokenizer.json")
    words.add_tokens(["extra"])
    words.save(str(copy / "tokenizer.json"))


@pytest.mark.parametrize(
    ("change", "problem"),
    [
        (lambda about, copy: about["outputs"]["asks"].pop(), "model.json has"),
        (lambda about, copy: about["outputs"]["tactics"].pop(), "six tactics"),
        (lambda about, copy: about["tags"].update(open="[OPEN]"), "no special token"),
        (lambda about, copy: about.update(max_tokens=64), "max_tokens"),
        (_signs_that_a_message_can_imitate, "no special token"),
        (_no_probabilities, "no probability"),
        (_not_a_number, "no probability"),
        (_more_words, "indices element out of data bounds"),
    ],
)
def test_files_that_do_not_belong_together_fail_at_the_start(folder, tmp_path, change, problem):
    with pytest.raises(Exception, match=problem):
        OnnxTextModel(_changed(folder, tmp_path, change))


def test_a_column_that_the_contract_does_not_know_fails_the_shared_test(folder, tmp_path):
    def change(about, copy):
        for one in about["outputs"]["asks"]:
            one["action"] = "BUY"

    found = checks.check("text", OnnxTextModel(_changed(folder, tmp_path, change)), CONTRACT)
    assert any("s1_output" in one for one in found)
