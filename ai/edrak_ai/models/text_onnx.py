"""The text model EDRAK-S1 as ONNX on the processor (task 9.2). The folder of a model holds three files:

- `model.onnx`: inputs `input_ids` and `attention_mask` (int64, one row), outputs `asks`, `mentions`, `updates`,
  `tactics` and `marketing` (float32, one row). The outputs are probabilities: sigmoid and softmax belong into the file.
- `tokenizer.json`: the tokenizer, as the package `tokenizers` writes it.
- `model.json`: name, version, and what each column of each output means. docs/AI_PLUGIN_GUIDE.md shows one.
"""

from __future__ import annotations

import json
from collections.abc import Sequence
from pathlib import Path

import numpy as np
import onnxruntime

from edrak_ai.interfaces import Json, SlotKind, TextReading
from edrak_ai.models.text_input import Tags, TextInput

# Below this nothing is written down. A cut-off below it would have no effect.
KEEP_FROM = 0.05
_HEADS = ("asks", "mentions", "updates")
_TACTICS = {
    "AUTHORITY_IMPERSONATION",
    "URGENCY_SCARCITY",
    "FEAR_INTIMIDATION",
    "PHANTOM_RICHES",
    "ISOLATION_SECRECY",
    "ANTI_VERIFICATION",
}


class OnnxTextModel:
    def __init__(self, folder: Path, threads: int = 2) -> None:
        about = json.loads((folder / "model.json").read_text("utf-8-sig"))
        self.name: str = about["name"]
        self.version: str = about["version"]
        self.tokenizer: str = about["tokenizer"]
        # A model that has learned nothing says "stand-in", and the app then never shows "Protected".
        self.kind: SlotKind = about["kind"]
        self._columns: dict[str, list] = about["outputs"]
        if set(self._columns["tactics"]) != _TACTICS or len(self._columns["tactics"]) != len(_TACTICS):
            raise ValueError("model.json must name each of the six tactics once")
        self._input = TextInput(folder / "tokenizer.json", Tags(**about["tags"]), about["max_tokens"])
        options = onnxruntime.SessionOptions()
        options.intra_op_num_threads, options.inter_op_num_threads = threads, 1
        self._session = onnxruntime.InferenceSession(
            str(folder / "model.onnx"), options, providers=["CPUExecutionProvider"]
        )
        self._outputs = [*_HEADS, "tactics", "marketing"]
        self._widths = {name: len(self._columns[name]) for name in self._outputs[:-1]} | {"marketing": 1}
        # The highest token too: a tokenizer of another model would only fail at a rare word.
        self._run([0, self._input.size - 1])

    def read(self, card: Json, previous: Json | None, open_requests: Sequence[Json]) -> TextReading:
        found = [self._run(piece) for piece in self._input.pieces(card, previous, open_requests)]
        sure = {name: np.max([one[name] for one in found], axis=0) for name in self._outputs}
        output: Json = {
            "schema": "edrak.s1_output/2",
            "card_id": card["card_id"],
            "revision": card["revision"],
            "read": True,
            "tactics": dict(zip(self._columns["tactics"], map(float, sure["tactics"]), strict=True)),
            "marketing": float(sure["marketing"][0]),
            "model": {"name": self.name, "version": self.version},
            # The engine measures it.
            "latency_ms": 0.0,
        }
        for head in _HEADS:
            output[head] = [
                column | {"p": float(p)}
                for column, p in zip(self._columns[head], sure[head], strict=True)
                if p >= KEEP_FROM
            ]
        output["asks"] = _one_of_each(output["asks"])
        return TextReading(output)

    def _run(self, ids: list[int]) -> dict[str, np.ndarray]:
        row = np.array([ids], dtype=np.int64)
        got = self._session.run(self._outputs, {"input_ids": row, "attention_mask": np.ones_like(row)})
        found = {}
        for name, values in zip(self._outputs, got, strict=True):
            if values.shape != (1, self._widths[name]):
                raise ValueError(f"the output {name} has {values.shape} numbers, model.json has {self._widths[name]}")
            # Also catches what is not a number.
            if not ((values >= 0) & (values <= 1)).all():
                raise ValueError(f"the output {name} is no probability")
            found[name] = values[0]
        return found


def _one_of_each(asks: list[Json]) -> list[Json]:
    """Money has a column for remote and one for in person. The more probable one stays."""
    best: dict[tuple, Json] = {}
    for one in asks:
        key = one["action"], one["object_type"]
        if key not in best or one["p"] > best[key]["p"]:
            best[key] = one
    return list(best.values())
