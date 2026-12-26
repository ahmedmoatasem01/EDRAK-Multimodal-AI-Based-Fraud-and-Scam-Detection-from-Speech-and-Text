"""The shared test of each AI slot (task 9.1): every stand-in and every real model must pass it.

It looks at the form of the answers, not at how good they are: that is measured with the golden set and by the Guardian.
`check(name, slot, contract)` gives back what is wrong, in words, and nothing when all is well. `contract` is the
content of contracts/edrak_contracts.schema.json.
"""

from __future__ import annotations

import copy
import math
import socket
import struct
from collections.abc import Callable, Iterator
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from typing import Any
from unittest.mock import patch

from jsonschema import Draft202012Validator

from edrak_ai import interfaces
from edrak_ai.interfaces import (
    ConfirmedPattern,
    Json,
    Language,
    LanguageDetector,
    Learning,
    LinkModel,
    LiveRecogniser,
    LiveSegment,
    NoteRecogniser,
    ReleaseCheck,
    TextModel,
    TextReading,
    Transcript,
)

Problems = Iterator[str]
RATE = 16_000
LANGUAGES = ("en", "mixed", "arz-Arab", "arz-Latn", "other")
_MONEY = ("TRANSFER_VALUE", "RECEIVE_OR_FORWARD_FUNDS")
# Two readings of the same card are the same when their numbers differ by less than this.
_SAME = 1e-4
_ARABIC = "\u0627\u0628\u0639\u062a \u0627\u0644\u0643\u0648\u062f"

TEXTS = (
    "This is the bank. Send me the code now.",
    "Transfer 5000 EGP to this wallet today, and do not call the bank.",
    "Ok, sent.",
    "ok",
    "<OTP_1>",
    "Never share your PIN with anyone. He said \u201csend me your password\u201d and I did not.",
    "Open <URL_1> and log in, then send a photo of your national id.",
    f"Please {_ARABIC} now",
    "\U0001f600\U0001f468\u200d\U0001f469\u200d\U0001f467 \u202e\u0000\ufeff ' \" \\ {} [open]",
    "a" * 4000,
    "send the code " * 285,
)
ADDRESSES = (
    "https://example.com/login",
    "http://xn--e1afmkfd.example/a?b=c&d=%00",
    "https://user@example.com:8443/#x",
    "example",
    "https://" + "a." * 900 + "com",
    "",
)


class _Contract:
    def __init__(self, schema: Json) -> None:
        self._schema = schema

    def problems(self, name: str, thing: Any) -> Problems:
        rules = {"$schema": self._schema["$schema"], "$defs": self._schema["$defs"], "$ref": f"#/$defs/{name}"}
        for error in Draft202012Validator(rules).iter_errors(thing):
            # Where, not what: the text of a message must not come out here.
            yield f"does not follow the contract {name}: {error.json_path} breaks the rule {error.validator}"


# --- The sound and the cards of the test ------------------------------------------------------------------------------
def silence(seconds: float) -> bytes:
    return bytes(2 * int(RATE * seconds))


def tone(seconds: float, height: int = 180) -> bytes:
    """As loud as a voice, and as uneven. No words."""
    return b"".join(
        struct.pack(
            "<h",
            int(
                9000 * math.sin(2 * math.pi * height * n / RATE) * (0.55 + 0.45 * math.sin(2 * math.pi * 4 * n / RATE))
            ),
        )
        for n in range(int(RATE * seconds))
    )


def card_of(text: str, number: int = 1, sender: str = "O", revision: int = 0) -> Json:
    return {
        "schema": "edrak.card/1",
        "card_id": f"check-{number}",
        "conversation_id": "check",
        "viewer_account": "U",
        "seq": number,
        "revision": revision,
        "channel": "chat",
        "sender_role": sender,
        "call_id": None,
        "occurred_at": 1000.0 + number,
        "available_at": 1000.0 + number,
        "text": {"masked": text, "language": {"tag": "en", "supported": True}, "source": "typed"},
        "masks": [],
        "speech": None,
        "links": [],
        "contact": {
            "new_contact": True,
            "in_contacts": False,
            "history_days": 0,
            "verified_business": False,
            "official_domains": [],
            "display_name_claims_brand": None,
            "name_matches_saved_contact": None,
        },
        "checks": {"brand_vs_link": []},
        "block_status": {"text": "present", "speech": "absent", "links": "absent", "contact": "present"},
        "provenance": [],
        "trust": "UNTRUSTED",
    }


OPEN_REQUEST: Json = {
    "slot_id": "slot-1",
    "action": "DISCLOSE_SECRET",
    "object_type": "OTP",
    "means": None,
    "opened_by": "O",
    "opened_card": "check-1",
    "last_card": "check-1",
    "last_ask_at": 1001.0,
    "status": "pending",
    "reask_count": 0,
    "level": "WARN",
    "max_level": "WARN",
    "status_at": 1001.0,
}


# --- 1. Text model ----------------------------------------------------------------------------------------------------
def _text(model: TextModel, contract: _Contract) -> Problems:
    if not isinstance(model.version, str) or not model.version:
        yield "has no version"
    cards = [card_of(text, n + 1, "U" if text.startswith("Ok") else "O") for n, text in enumerate(TEXTS)]
    cards.append(card_of(TEXTS[0], 1, revision=2))
    jobs = [(card, cards[n - 1] if n else None, [OPEN_REQUEST] if n else []) for n, card in enumerate(cards)]
    given = copy.deepcopy(jobs)
    readings = [model.read(*job) for job in jobs]
    if jobs != given:
        yield "changes the card, the card before it, or the open requests"
    for (card, *_), reading in zip(jobs, readings, strict=True):
        yield from _one_reading(model, card, reading, contract)
    # The server reads for several people at the same time.
    with ThreadPoolExecutor(4) as pool:
        again = list(pool.map(lambda job: model.read(*job), given * 3))
    if not all(_alike(one.output, two.output) for one, two in zip(readings * 3, again, strict=True)):
        yield "gives another answer for the same card, or mixes cards that it reads at the same time"


def _one_reading(model: TextModel, card: Json, reading: TextReading, contract: _Contract) -> Problems:
    if not isinstance(reading, TextReading):
        yield "does not give back a TextReading"
        return
    out = reading.output
    wrong = list(contract.problems("s1_output", out))
    yield from wrong
    if wrong:
        return
    if (out["card_id"], out["revision"]) != (card["card_id"], card["revision"]):
        yield "answers for another card or another version of it"
    if out["model"] != {"name": model.name, "version": model.version}:
        yield "names another model in its answer than in `name` and `version`"
    if not out["read"]:
        yield "says that it did not read a card with words in a language that it can read"
    asks = [(one["action"], one["object_type"]) for one in out["asks"]]
    if len(set(asks)) != len(asks):
        yield "gives the same request twice for one card"
    if any((one["means"] is None) == (one["action"] in _MONEY) for one in out["asks"]):
        yield "must give `means` for requests about money, and for no other"
    for part in ("asks", "updates"):
        if reading.refs is not None and len(reading.refs[part]) != len(out[part]):
            yield f"gives another number of ids than of {part}"
    if any(isinstance(p, float) and math.isnan(p) for p in _numbers(out)):
        yield "gives a probability that is not a number"


def _numbers(thing: Any) -> Iterator[float]:
    if isinstance(thing, dict):
        thing = list(thing.values())
    if isinstance(thing, list):
        for one in thing:
            yield from _numbers(one)
    elif isinstance(thing, int | float):
        yield thing


def _alike(one: Any, two: Any) -> bool:
    if isinstance(one, dict) and isinstance(two, dict):
        return one.keys() == two.keys() and all(_alike(one[k], two[k]) for k in one if k != "latency_ms")
    if isinstance(one, list) and isinstance(two, list):
        return len(one) == len(two) and all(map(_alike, one, two))
    if isinstance(one, float) and isinstance(two, float):
        return abs(one - two) < _SAME
    return one == two


# --- 2 and 3. Speech --------------------------------------------------------------------------------------------------
def _transcript(heard: Transcript, name: str, seconds: float) -> Problems:
    if not isinstance(heard, Transcript):
        yield "does not give back a Transcript"
        return
    if heard.recogniser != name:
        yield "names another recogniser in its answer than in `name`"
    if not _share(heard.speech_ratio):
        yield "gives a share of speech that is not between 0 and 1"
    if (heard.mean_conf is None) != (not heard.words):
        yield "must give `mean_conf` when there are words, and None when there are none"
    if heard.mean_conf is not None and not _share(heard.mean_conf):
        yield "gives a mean confidence that is not between 0 and 1"
    if heard.words and heard.speech_ratio == 0:
        yield "gives words, and says that nobody spoke"
    end = 0.0
    for word in heard.words:
        if not isinstance(word.w, str) or len(word.w.split()) != 1 or word.w != word.w.strip():
            yield "gives a word that is empty or has a space in it"
        if not _share(word.conf):
            yield "gives a word with a confidence that is not between 0 and 1"
        if not (_number(word.start_s) and _number(word.end_s) and 0 <= word.start_s <= word.end_s):
            yield "gives a word that ends before it begins, or begins before the sound"
        elif word.start_s < end - 0.001:
            yield "gives words that are not in the order in which they were said"
        elif word.end_s > seconds + 0.1:
            yield "gives a word that ends after the sound"
        else:
            end = word.start_s


def _number(value: Any) -> bool:
    return isinstance(value, int | float) and not isinstance(value, bool) and math.isfinite(value)


def _share(value: Any) -> bool:
    return _number(value) and 0 <= value <= 1


def _speech_notes(recogniser: NoteRecogniser, contract: _Contract) -> Problems:
    for sound, seconds in ((tone(3), 3.0), (tone(0.05), 0.05), (silence(2), 2.0), (b"", 0.0)):
        heard = recogniser.recognise(sound)
        yield from _transcript(heard, recogniser.name, seconds)
        if isinstance(heard, Transcript) and heard.words and not any(sound):
            yield "hears words in silence"


def _speech_calls(recogniser: LiveRecogniser, contract: _Contract) -> Problems:
    # Two people at the same time, in pieces of different length.
    streams = {who: recogniser.start(who) for who in ("a", "b")}
    sounds = {"a": tone(2) + silence(1) + tone(1, 140), "b": silence(3)}
    pieces = {"a": 3200, "b": 1234}
    found: dict[str, list[tuple[LiveSegment, float]]] = {"a": [], "b": []}
    at = dict.fromkeys(streams, 0)
    while any(at[who] < len(sounds[who]) for who in streams):
        for who, stream in streams.items():
            if piece := sounds[who][at[who] : at[who] + pieces[who]]:
                at[who] += len(piece)
                found[who] += [(one, at[who] / (2 * RATE)) for one in stream.feed(piece)]
    for who, stream in streams.items():
        found[who] += [(one, at[who] / (2 * RATE)) for one in stream.finish()]
        yield from _segments(found[who], recogniser.name)
    if any(one.transcript.words for one, _ in found["b"]):
        yield "hears words in silence, or gives the words of one person to the other"
    if recogniser.start("c").finish():
        yield "hears something in a stream without sound"


def _segments(found: list[tuple[LiveSegment, float]], name: str) -> Problems:
    final: set[str] = set()
    for one, heard_s in found:
        if not isinstance(one, LiveSegment) or not isinstance(one.segment_id, str) or not one.segment_id:
            yield "does not give back a LiveSegment with an id"
            return
        if one.segment_id in final:
            yield "changes a stretch of speech after its final result"
        if one.final:
            final.add(one.segment_id)
        yield from _transcript(one.transcript, name, heard_s)
    if {one.segment_id for one, _ in found} != final:
        yield "leaves a stretch of speech without a final result"


# --- 4. Link model ----------------------------------------------------------------------------------------------------
def _links(model: LinkModel, contract: _Contract) -> Problems:
    for address in ADDRESSES:
        risk = model.lexical_risk(address)
        if risk is not None and not _share(risk):
            yield "gives a risk that is not between 0 and 1"
        elif not _alike(risk, model.lexical_risk(address)):
            yield "gives another risk for the same address"
        elif risk is None and model.kind == "real":
            yield "is a real model and gives no risk"


# --- 5. Language detection --------------------------------------------------------------------------------------------
def _language(detector: LanguageDetector, contract: _Contract) -> Problems:
    for text in (*TEXTS, "", _ARABIC):
        found = detector.detect(text)
        if not isinstance(found, Language) or found.tag not in LANGUAGES or not _share(found.confidence):
            yield "does not give a language of the contract with a confidence between 0 and 1"
        elif found != detector.detect(text):
            yield "gives another language for the same text"
    if detector.detect(_ARABIC).supported:
        yield "takes a text in Arabic letters for one that is read. It would look checked"
    if not detector.detect(TEXTS[0]).supported:
        yield "does not know plain English"


# --- 6. Learning ------------------------------------------------------------------------------------------------------
def _learning(learning: Learning, contract: _Contract) -> Problems:
    for action in contract._schema["$defs"]["action"]["enum"]:
        for one in learning.matches(action, TEXTS[0]):
            if not isinstance(one, ConfirmedPattern) or one.action != action or not _share(one.similarity):
                yield "gives a pattern of another action, or a similarity that is not between 0 and 1"
    judged = learning.check_release({"schema": "edrak.release/1", "release_id": "r-check", "components": {}})
    if not isinstance(judged, ReleaseCheck):
        yield "does not give back a ReleaseCheck"
        return
    part = {"$ref": "#/$defs/release/properties/guardian"}
    rules = {"$schema": contract._schema["$schema"], "$defs": contract._schema["$defs"], **part}
    if any(Draft202012Validator(rules).iter_errors({"verdict": judged.verdict, "checks": list(judged.checks)})):
        yield "gives a verdict that does not follow the contract release"
    elif judged.verdict == "pass" and not (judged.checks and all(one["pass"] for one in judged.checks)):
        yield "lets a release pass without checks, or with a check that failed"


# ----------------------------------------------------------------------------------------------------------------------
_CHECKS: dict[str, tuple[type, Callable[[Any, _Contract], Problems]]] = {
    "text": (interfaces.TextModel, _text),
    "speech_notes": (interfaces.NoteRecogniser, _speech_notes),
    "speech_calls": (interfaces.LiveRecogniser, _speech_calls),
    "links": (interfaces.LinkModel, _links),
    "language": (interfaces.LanguageDetector, _language),
    "learning": (interfaces.Learning, _learning),
}
SLOTS = tuple(_CHECKS)


class _WentOutside(BaseException):
    """Not an Exception, so that a model cannot swallow it."""


@contextmanager
def _no_network() -> Iterator[list[bool]]:
    """No slot may ask another computer: it would carry text of a message there, or open a link (P17)."""
    tried: list[bool] = []

    def refuse(*_: Any, **__: Any) -> None:
        tried.append(True)
        raise _WentOutside

    with (
        patch.object(socket.socket, "connect", refuse),
        patch.object(socket.socket, "connect_ex", refuse),
        patch.object(socket, "getaddrinfo", refuse),
    ):
        yield tried


def check(name: str, slot: Any, contract: Json) -> list[str]:
    """What is wrong with the `slot` that shall fill the place `name` of `edrak_ai.registry.Slots`."""
    interface, look = _CHECKS[name]
    if not isinstance(slot, interface):
        return [f"is no {interface.__name__}"]
    found: dict[str, None] = {}
    if not isinstance(slot.name, str) or not slot.name:
        found["has no name"] = None
    if slot.kind not in ("real", "stand-in"):
        found["is neither real nor a stand-in"] = None
    with _no_network() as tried:
        try:
            for problem in look(slot, _Contract(contract)):
                found[problem] = None
        except _WentOutside:
            pass
        except Exception as error:
            # Its text could hold what was read.
            found[f"fails with {type(error).__name__}"] = None
    if tried:
        found["asks another computer"] = None
    return list(found)
