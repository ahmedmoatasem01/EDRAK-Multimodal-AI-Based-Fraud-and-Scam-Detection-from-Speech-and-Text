"""Makes a tiny text model with random numbers, in the form that a real one has (task 9.2).

It has learned nothing and says so (`"kind": "stand-in"`): it is only for trying how a model is plugged in.

Usage:  uv run python tools/random_model.py <new folder> [--seed 1]
"""

import argparse
import json
from pathlib import Path

import numpy as np
import onnx
from edrak_ai.models.text_input import Tags
from onnx import TensorProto, helper, numpy_helper
from tokenizers import Tokenizer, models, normalizers, pre_tokenizers

LETTERS = "abcdefghijklmnopqrstuvwxyz0123456789"
WORDS = """
the a is this you your me my we it to of and do not send share give tell code pin password card bank money pay transfer
open click link install app call now today please ok sent done yes no hello who can help account number login photo id
""".split()
ASKS = [
    ("TRANSFER_VALUE", "MONEY", "REMOTE"),
    ("TRANSFER_VALUE", "MONEY", "IN_PERSON"),
    ("RECEIVE_OR_FORWARD_FUNDS", "MONEY", "REMOTE"),
    ("RECEIVE_OR_FORWARD_FUNDS", "MONEY", "IN_PERSON"),
    *(("DISCLOSE_SECRET", one, None) for one in ("OTP", "PIN", "PASSWORD", "CARD", "ACCOUNT_LOGIN")),
    ("GRANT_ACCESS", "ACCESS_ID", None),
    ("GRANT_ACCESS", "REMOTE_ACCESS", None),
    ("OPEN_OR_EXECUTE", "APP", None),
    ("OPEN_OR_EXECUTE", "LINK", None),
    ("CHANGE_SECURITY_SETTING", "SETTING", None),
    ("BYPASS_VERIFICATION", "VERIFICATION", None),
    ("MOVE_CHANNEL", "CHANNEL", None),
    ("SEND_MEDIA", "NATIONAL_ID", None),
    ("SEND_MEDIA", "PHOTOS", None),
]
ACTIONS = list(dict.fromkeys(action for action, *_ in ASKS))
OUTPUTS = {
    "asks": [{"action": a, "object_type": o, "means": m} for a, o, m in ASKS],
    "mentions": [
        {"action": a, "stance": s} for a in ACTIONS for s in ("quoted", "negated", "hypothetical", "safety_advice")
    ],
    "updates": [{"action": a, "object_type": None, "status": s} for a in ACTIONS for s in ("done", "dropped")],
    "tactics": [
        "AUTHORITY_IMPERSONATION",
        "URGENCY_SCARCITY",
        "FEAR_INTIMIDATION",
        "PHANTOM_RICHES",
        "ISOLATION_SECRECY",
        "ANTI_VERIFICATION",
    ],
}


def tokenizer() -> Tokenizer:
    tags = list(vars(Tags()).values())
    pieces = ["[UNK]", *tags, *WORDS, *LETTERS, *(f"##{one}" for one in LETTERS)]
    vocabulary = {one: n for n, one in enumerate(dict.fromkeys(pieces))}
    made = Tokenizer(models.WordPiece(vocabulary, unk_token="[UNK]"))  # noqa: S106
    made.normalizer = normalizers.BertNormalizer(lowercase=True)
    made.pre_tokenizer = pre_tokenizers.BertPreTokenizer()
    made.add_special_tokens(["[UNK]", *tags])
    return made


def network(words: int, seed: int, width: int = 16) -> onnx.ModelProto:
    """The mean of one random row per token, then one random layer for each output."""
    numbers = np.random.default_rng(seed)
    first = [numpy_helper.from_array(numbers.normal(0, 2, (words, width)).astype(np.float32), "table")]
    nodes = [
        helper.make_node("Gather", ["table", "input_ids"], ["rows"]),
        helper.make_node("Cast", ["attention_mask"], ["mask"], to=TensorProto.FLOAT),
        helper.make_node("Unsqueeze", ["mask", "last"], ["wide_mask"]),
        helper.make_node("Mul", ["rows", "wide_mask"], ["kept"]),
        helper.make_node("ReduceMean", ["kept", "middle"], ["mean"], keepdims=0),
    ]
    first += [numpy_helper.from_array(np.array([n], np.int64), name) for name, n in (("last", 2), ("middle", 1))]
    outputs = []
    for name, count in [*((name, len(columns)) for name, columns in OUTPUTS.items()), ("marketing", 1)]:
        first.append(numpy_helper.from_array(numbers.normal(0, 2, (width, count)).astype(np.float32), f"{name}_layer"))
        nodes.append(helper.make_node("MatMul", ["mean", f"{name}_layer"], [f"{name}_raw"]))
        nodes.append(helper.make_node("Sigmoid", [f"{name}_raw"], [name]))
        outputs.append(helper.make_tensor_value_info(name, TensorProto.FLOAT, ["batch", count]))
    inputs = [
        helper.make_tensor_value_info(name, TensorProto.INT64, ["batch", "tokens"])
        for name in ("input_ids", "attention_mask")
    ]
    model = helper.make_model(
        helper.make_graph(nodes, "random", inputs, outputs, first), opset_imports=[helper.make_opsetid("", 18)]
    )
    model.ir_version = 10
    onnx.checker.check_model(model)
    return model


def make(folder: Path, seed: int = 1) -> Path:
    folder.mkdir(parents=True)
    words = tokenizer()
    words.save(str(folder / "tokenizer.json"))
    onnx.save(network(words.compile().get_vocab_size(), seed), str(folder / "model.onnx"))
    about = {
        "name": "random",
        "version": f"seed-{seed}",
        "kind": "stand-in",
        "tokenizer": "tiny-letters@1",
        "max_tokens": 128,
        "tags": vars(Tags()),
        "outputs": OUTPUTS,
    }
    (folder / "model.json").write_text(json.dumps(about, indent=2) + "\n", "utf-8")
    return folder


if __name__ == "__main__":
    asked = argparse.ArgumentParser()
    asked.add_argument("folder", type=Path)
    asked.add_argument("--seed", type=int, default=1)
    given = asked.parse_args()
    print(make(given.folder, given.seed))
