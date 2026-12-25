"""Task 7.8, the server's side: the listener goes into a call after both have accepted, and the phones show whether it
hears them (rules R3 and R10)."""

import uuid

import jwt
import pytest
from call_world import World, restart
from edrak_server.api import listener as door
from edrak_server.config import Settings
from listener_end import listener


@pytest.fixture
def world(server) -> World:
    return World(server)


def beat(ears, *calls: str) -> None:
    ears.send({"type": "heartbeat", "calls": list(calls), "clock": 1796407371.0})


def test_it_is_asked_in_only_after_both_accepted(server, world):
    with listener(server, live=True) as ears:
        call_id = world.call()["call_id"]
        world.ask(world.omar, call_id, "answer")
        # What the listener gets next is the way in. If something came before the yes, it would stand here.
        assert world.ask(world.omar, call_id, "notice", {"accept": True}) == "connecting"
        join = ears.next()
        assert (join["type"], join["call_id"]) == ("call.join", call_id)
        people = {world.sara["account_id"], world.omar["account_id"]}
        assert join["speakers"] == {one: one for one in people}
        may = jwt.decode(join["token"], Settings().livekit_key, algorithms=["HS256"], issuer=Settings().livekit_key_id)
        video = may["video"]
        assert (video["room"], video["hidden"], video["canPublish"]) == (call_id, True, False)
        assert "roomRecord" not in video and "roomAdmin" not in video

        assert world.ask(world.sara, call_id, "end") == "ended"
        assert ears.next() == {"type": "call.leave", "call_id": call_id}


def test_the_phones_show_whether_it_hears_them(server, world):
    call_id = world.talking()
    with server.live(world.sara) as sara, server.live(world.omar) as omar:

        def both(checked: bool) -> None:
            for phone in (sara, omar):
                news = phone.next()
                assert (news["type"], news["state"], news["checked"]) == ("call", "connected", checked)

        both(False)
        server.later(seconds=20)
        with listener(server, live=True) as ears:
            assert ears.next()["type"] == "call.join"
            beat(ears)
            beat(ears, call_id)
            both(True)
            beat(ears, call_id)
            server.later(seconds=60)
            beat(ears)
            both(False)
            server.later(seconds=5)
            beat(ears, call_id)
            both(True)
        # It is gone. The call goes on.
        both(False)
        assert world.state(call_id) == ("connected", None)
        server.later(seconds=7)
        assert world.ask(world.sara, call_id, "end") == "ended"
    [row] = world.rows()
    assert row.unchecked_s == 20 + 5 + 7


def test_a_listener_that_says_nothing_any_more(server, world, monkeypatch):
    """The computer stands still, and the connection is still open."""
    assert door._SILENCE_S == 10
    monkeypatch.setattr(door, "_SILENCE_S", 0.5)
    call_id = world.talking()
    with server.live(world.sara) as sara, listener(server, live=True) as ears:
        assert sara.next()["checked"] is False
        beat(ears, call_id)
        assert sara.next()["checked"] is True
        assert sara.next()["checked"] is False
    assert world.state(call_id) == ("connected", None)


def test_it_is_asked_again_while_it_does_not_hear_the_call(server, world):
    call_id = world.talking()
    with listener(server, live=True) as ears:
        assert ears.next()["type"] == "call.join"
        server.later(seconds=5)
        world.look(call_id)
        assert ears.next()["type"] == "call.join"
        beat(ears, call_id)
        assert world.state(call_id) == ("connected", None)
        world.look(call_id)
        world.ask(world.sara, call_id, "end")
        assert ears.next()["type"] == "call.leave"


@pytest.mark.parametrize("other", [{"live": False}, {"live": True, "recogniser": None}])
def test_without_a_speech_model_it_hears_no_call(server, world, other):
    with listener(server, **other) as ears:
        call_id = world.talking()
        beat(ears, call_id)
        assert not server.tools.listeners.hears_call(uuid.UUID(call_id))
        with server.live(world.sara) as sara:
            assert sara.next()["checked"] is False


def test_after_a_restart_of_the_server(server, world):
    call_id = world.talking()
    restart(world)
    server.later(seconds=30)
    with listener(server, live=True) as ears:
        assert ears.next()["call_id"] == call_id
        beat(ears, call_id)
        with server.live(world.sara) as sara:
            assert sara.next()["checked"] is True
    world.ask(world.sara, call_id, "end")
    assert world.rows()[0].unchecked_s == 30
