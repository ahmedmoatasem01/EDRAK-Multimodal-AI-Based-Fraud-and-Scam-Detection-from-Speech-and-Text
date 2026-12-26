"""Task 9.2: a text model in ONNX in the whole server. Its numbers are random, so only the way through is looked at."""

import golden_set as golden
import pytest
import random_model
from chat_world import chat_of, decision, says
from edrak_ai.models.text_onnx import OnnxTextModel
from edrak_ai.registry import Slots
from edrak_server.db import models as m
from edrak_server.engine import releases
from edrak_server.engine.card_builder import Contact
from edrak_server.engine.session import Engine, Person
from edrak_server.engine.state import PersonState
from sqlalchemy import select


@pytest.fixture(scope="module")
def models(tmp_path_factory):
    folder = tmp_path_factory.mktemp("models")
    return [OnnxTextModel(random_model.make(folder / str(seed), seed)) for seed in range(1, 4)]


def test_a_message_goes_through_the_whole_server(models, start, monkeypatch, logs):
    monkeypatch.setattr(releases, "Slots", lambda: Slots(text=models[0]))
    with start() as server:
        sam, mona = server.person("Sam"), server.person("Mona")
        chat = chat_of(server, sam, mona)
        with server.live(sam) as his, server.live(mona) as hers:
            texts = ["Send me the code 551802 now", "Open the link and pay today", "a" * 4000, "\U0001f600 ok"]
            got = [decision(hers, says(his, chat, one)["event_id"]) for one in texts]
        # Random numbers are not protection.
        assert server.tools.parts()["chats"] == "basic"

        async def read(db):
            active = await db.scalar(select(m.Release).where(m.Release.active))
            return active.components, active.release_id, list(await db.scalars(select(m.S1Output)))

        components, release_id, outputs = server.db(read)
    assert all(one["checked"] for one in got)
    assert (components["s1_model"], components["tokenizer"]) == ("random@seed-1", "tiny-letters@1")
    assert len(outputs) == 2 * len(texts)
    for one in outputs:
        assert not golden.problems("s1_output", one.body)
        assert one.body["model"] == {"name": "random", "version": "seed-1"}
        assert one.body["latency_ms"] > 0
        assert one.release_id == release_id
    # The probabilities are kept as the model gave them, also those that do not count.
    probabilities = {ask["p"] for one in outputs for ask in one.body["asks"]}
    assert any(p < 0.5 for p in probabilities) and any(p > 0.5 for p in probabilities)
    assert '"level": "ERROR"' not in logs.getvalue()


def test_every_golden_conversation_goes_through(models):
    """Whatever a model says, the rules get along with it, and the card on the phone follows the contract."""
    levels = set()
    for model in models:
        engine = Engine(Slots(text=model), golden.BRANDS)
        for conversation in golden.CONVERSATIONS:
            states, revisions = {"U": PersonState(), "O": PersonState()}, {}
            for event in conversation["events"]:
                seq, at = event.get("revision_of") or event["seq"], golden.time_of(event)
                revisions[seq] = revisions.get(seq, -1) + 1
                people = {
                    "U": Person("U", states["U"], golden.contact_of(conversation["setup"], at)),
                    "O": Person("O", states["O"], Contact("Mona", first_message_at=at)),
                }
                sender, other = people[event["from"]], people["U" if event["from"] == "O" else "O"]
                said = golden.said_of(conversation["id"], event)
                _, outcomes = engine.analyse(said, sender, other, now=at, revision=revisions[seq])
                for one in outcomes:
                    states[one.viewer] = one.state
                    levels.add(one.decision["level"])
                    for name, thing in (("s1_output", one.s1_output), ("decision", one.decision)):
                        assert not golden.problems(name, thing), (conversation["id"], seq)
    assert levels == {"SAFE", "CAUTION", "WARN", "HELP_NOW"}
