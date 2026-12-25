"""Task 7.2: every way in which a call can go (rule R2). LiveKit is played by a class of this file."""

import uuid
from types import SimpleNamespace

import pytest
from edrak_server.db import models as m
from edrak_server.services.livekit import NoRooms
from edrak_server.services.push import Busy, Push
from sqlalchemy import select, update


class Rooms:
    """Who is in which room, as the test says."""

    def __init__(self) -> None:
        self.people: dict[uuid.UUID, int] = {}
        self.away = False

    def _answer(self) -> None:
        if self.away:
            raise NoRooms

    async def open(self, call_id: uuid.UUID) -> None:
        self._answer()
        self.people.setdefault(call_id, 0)

    async def close(self, call_id: uuid.UUID) -> None:
        self.people.pop(call_id, None)

    async def inside(self, call_id: uuid.UUID) -> set[uuid.UUID]:
        self._answer()
        return {uuid.uuid4() for _ in range(self.people.get(call_id, 0))}


class Post:
    def __init__(self) -> None:
        self.sent: list[tuple[str, Push]] = []
        self.problems: list[Exception] = []

    async def send(self, address: str, push: Push) -> None:
        if self.problems:
            raise self.problems.pop(0)
        self.sent.append((address, push))

    async def close(self) -> None:
        pass


class World:
    """Sara calls Omar. Mona is somebody else."""

    def __init__(self, server) -> None:
        self.server = server
        self.rooms = server.tools.calls._rooms = Rooms()
        self.post = server.tools.pushes.senders["android"] = Post()
        self.sara, self.omar, self.mona = (server.person(name) for name in ("Sara", "Omar", "Mona"))
        for name in ("sara", "omar", "mona"):
            body = {"push_token": f"phone-of-{name}", "voip_token": None, "full_screen_ok": True}
            assert server.ask(getattr(self, name), "PUT", "/v1/me/device", body).status_code == 204
        self._chats: dict[frozenset[str], str] = {}
        for one, other in ((self.sara, self.omar), (self.omar, self.mona), (self.mona, self.sara)):
            self.meet(one, other)

    def meet(self, one: dict, other: dict) -> None:
        answer = self.server.ask(one, "POST", "/v1/conversations", {"account_id": other["account_id"]})
        self._chats[frozenset((one["account_id"], other["account_id"]))] = answer.json()["conversation_id"]

    def chat(self, one: dict, other: dict) -> str:
        return self._chats[frozenset((one["account_id"], other["account_id"]))]

    def ask(self, me: dict, call_id: str, what: str, body=None) -> str:
        answer = self.server.ask(me, "POST", f"/v1/calls/{call_id}/{what}", body)
        assert answer.status_code == 200, answer.text
        return answer.json()["state"]

    def call(self, one: dict | None = None, other: dict | None = None, client_id: str | None = None) -> dict:
        one, other = one or self.sara, other or self.omar
        body = {"client_id": client_id or str(uuid.uuid4()), "conversation_id": self.chat(one, other)}
        answer = self.server.ask(one, "POST", "/v1/calls", body | {"notice_ok": True})
        assert answer.status_code == 200, answer.text
        return answer.json()

    def talking(self) -> str:
        """A call in which both can hear each other."""
        call_id = self.call()["call_id"]
        assert self.ask(self.omar, call_id, "answer") == "answered"
        assert self.ask(self.omar, call_id, "notice", {"accept": True}) == "connecting"
        self.rooms.people[uuid.UUID(call_id)] = 2
        self.look(call_id)
        assert self.state(call_id) == ("connected", None)
        return call_id

    def look(self, call_id: str) -> None:
        """What a message of LiveKit does."""
        self.server.client.portal.call(self.server.tools.calls.look, uuid.UUID(call_id))

    def later(self, seconds: float) -> None:
        self.server.later(seconds=seconds)
        self.server.client.portal.call(self.server.tools.calls.look_at_all)

    def state(self, call_id: str, me: dict | None = None) -> tuple[str, str | None]:
        answer = self.server.ask(me or self.sara, "GET", f"/v1/calls/{call_id}").json()
        return answer["state"], answer["end_reason"]

    def rows(self) -> list[m.Call]:
        async def read(db):
            return list(await db.scalars(select(m.Call).order_by(m.Call.created_at)))

        return self.server.db(read)

    def items(self, me: dict) -> list[dict]:
        """The calls that wait for this phone."""

        async def read(db):
            of_me = m.QueueItem.recipient_account_id == uuid.UUID(me["account_id"])
            return list(await db.scalars(select(m.QueueItem).where(of_me).order_by(m.QueueItem.position)))

        return [self.server.tools.queue.read(one) for one in self.server.db(read) if one.kind == "call"]

    def pushes(self) -> list[tuple[str, str]]:
        for task in list(self.server.tools.pushes._running):
            self.server.client.portal.call(self._wait, task)
        return [(address, push.line) for address, push in self.post.sent if push.kind != "call"]

    def rings(self) -> list[tuple[str, dict[str, str]]]:
        """The pushes that let a phone ring."""
        self.pushes()
        return [(address, push.ids()) for address, push in self.post.sent if push.kind == "call"]

    async def _wait(self, task) -> None:
        await task

    def ended(self, call_id: str, why: str, missed: bool) -> None:
        """In the database, on both phones, and with a push only for a call that was missed."""
        row = next(one for one in self.rows() if str(one.call_id) == call_id)
        assert (row.state, row.end_reason, row.ended_at is not None) == ("ended", why, True)
        for me in (self.sara, self.omar):
            assert self.state(call_id, me) == ("ended", why)
            [item] = [one for one in self.items(me) if one["call_id"] == call_id]
            assert (item["end_reason"], item["from"]) == (why, self.sara["account_id"])
        assert self.pushes() == ([("phone-of-omar", "Missed call")] if missed else [])
        assert uuid.UUID(call_id) not in self.server.tools.calls._running
        assert uuid.UUID(call_id) not in self.rooms.people


@pytest.fixture
def world(server) -> World:
    return World(server)


def test_a_call_from_the_first_ring_to_the_end(server, world):
    with server.live(world.sara) as sara, server.live(world.omar) as omar:

        def both(state: str, **more) -> None:
            for phone in (sara, omar):
                news = phone.next()
                assert {"type": "call", "call_id": call_id, "state": state, "checked": False} | more == {
                    key: value for key, value in news.items() if key != "conversation_id"
                }

        started = world.call()
        call_id = started["call_id"]
        assert started["state"] == "ringing"
        both("ringing")
        server.later(seconds=5)
        assert world.ask(world.omar, call_id, "answer") == "answered"
        both("answered")
        # Before Omar has read the notice, nobody gets into the room (rule R3).
        assert server.ask(world.sara, "POST", f"/v1/calls/{call_id}/join").status_code == 409
        assert world.rooms.people == {}
        assert world.ask(world.omar, call_id, "notice", {"accept": True}) == "connecting"
        both("connecting")
        room = uuid.UUID(call_id)
        assert world.rooms.people == {room: 0}
        world.rooms.people[room] = 1
        world.look(call_id)
        assert world.state(call_id) == ("connecting", None)
        world.rooms.people[room] = 2
        world.look(call_id)
        both("connected")
        world.look(call_id)
        started_at = server.time.timestamp() - 5
        server.later(seconds=90)
        assert world.ask(world.omar, call_id, "end") == "ended"
        both("ended", end_reason="hung_up")
        for phone in (sara, omar):
            item = phone.next()
            assert (item["kind"], item["duration_s"], item["started_at"]) == ("call", 90, started_at)
            assert (item["from"], item["warned"]) == (world.sara["account_id"], False)
    world.ended(call_id, "hung_up", missed=False)
    [row] = world.rows()
    assert (row.notice_caller_at < row.notice_callee_at <= row.connected_at < row.ended_at) is True


def test_declined(world):
    call_id = world.call()["call_id"]
    assert world.ask(world.omar, call_id, "decline") == "ended"
    world.ended(call_id, "declined", missed=False)


def test_the_notice_was_declined(world):
    call_id = world.call()["call_id"]
    world.ask(world.omar, call_id, "answer")
    assert world.ask(world.omar, call_id, "notice", {"accept": False}) == "ended"
    world.ended(call_id, "notice_declined", missed=False)


def test_missed_after_45_seconds(world):
    call_id = world.call()["call_id"]
    world.later(44)
    assert world.state(call_id) == ("ringing", None)
    world.later(1)
    world.ended(call_id, "missed", missed=True)
    # Too late.
    assert world.ask(world.omar, call_id, "answer") == "ended"


@pytest.mark.parametrize("what", ["cancel", "end"])
@pytest.mark.parametrize("answered", [False, True])
def test_cancelled(world, what, answered):
    call_id = world.call()["call_id"]
    if answered:
        world.ask(world.omar, call_id, "answer")
    assert world.ask(world.sara, call_id, what) == "ended"
    world.ended(call_id, "cancelled", missed=True)


def test_busy(world):
    call_id = world.call(world.omar, world.mona)["call_id"]
    second = world.call()
    assert second["state"] == "ended"
    world.ended(second["call_id"], "busy", missed=True)
    # The first one goes on.
    assert world.state(call_id, world.mona) == ("ringing", None)


def test_two_who_call_each_other_at_the_same_moment(world):
    first = world.call(world.sara, world.omar)
    second = world.call(world.omar, world.sara)
    assert (first["state"], second["state"]) == ("ringing", "ended")
    assert world.state(second["call_id"]) == ("ended", "busy")
    assert world.ask(world.omar, first["call_id"], "answer") == "answered"


def test_a_push_lets_the_phone_ring(server, world):
    call_id = world.call()["call_id"]
    [(address, ids)] = world.rings()
    assert address == "phone-of-omar"
    ring = {"access": ids.pop("ring_token")}
    assert ids == {"type": "call", "call_id": call_id, "conversation_id": world.chat(world.sara, world.omar)}
    # A closed phone can ask with it whether it still rings, and say no.
    assert server.ask(ring, "GET", f"/v1/calls/{call_id}").json()["state"] == "ringing"
    assert server.ask(ring, "POST", f"/v1/calls/{call_id}/decline").json() == {"state": "ended"}
    assert world.state(call_id) == ("ended", "declined")
    # Nobody rings twice for one call, and nobody who talks hears a second one ring.
    world.talking()
    assert world.call(world.mona, world.omar)["state"] == "ended"
    assert len(world.rings()) == 2


def test_a_push_is_not_tried_again_for_a_call_that_is_over(server, world, monkeypatch):
    monkeypatch.setattr("edrak_server.services.push._AGAIN_AFTER_S", (0.3,))
    world.post.problems = [Busy()]
    call_id = world.call()["call_id"]
    world.ask(world.sara, call_id, "cancel")
    assert world.rings() == []
    world.post.problems = [Busy()]
    world.call()
    assert len(world.rings()) == 1


def test_an_iphone_rings_at_its_address_for_calls(server, world):
    phone = server.person("Lina")

    async def is_an_iphone(db):
        await db.execute(
            update(m.Device).where(m.Device.account_id == uuid.UUID(phone["account_id"])).values(platform="ios")
        )

    server.db(is_an_iphone)
    world.meet(world.sara, phone)
    server.tools.pushes.senders["ios"] = world.post
    where = {"push_token": "lina", "voip_token": None, "full_screen_ok": True}
    server.ask(phone, "PUT", "/v1/me/device", where)
    world.ask(world.sara, world.call(world.sara, phone)["call_id"], "cancel")
    assert world.rings() == []
    server.ask(phone, "PUT", "/v1/me/device", where | {"voip_token": "lina-calls"})
    world.call(world.sara, phone)
    assert [address for address, _ in world.rings()] == ["lina-calls"]


def test_somebody_who_is_blocked_hears_it_ring_and_nobody_else_hears_anything(server, world):
    server.ask(world.omar, "PUT", f"/v1/blocks/{world.sara['account_id']}", {})
    with server.live(world.sara) as sara, server.live(world.omar) as omar:
        assert world.call()["state"] == "ringing"
        assert sara.next()["state"] == "ringing"
        # Omar is not busy because of it.
        other = world.call(world.mona, world.omar)
        assert other["state"] == "ringing"
        assert omar.next()["call_id"] == other["call_id"]
        world.ask(world.mona, other["call_id"], "cancel")
        assert omar.next()["state"] == "ended"
        world.later(45)
        news = sara.next()
        assert (news["state"], news["end_reason"]) == ("ended", "missed")
        assert omar.next()["call_id"] == other["call_id"]
        assert omar.ping() == {"type": "pong"}
    with server.live(world.omar) as omar:
        assert omar.next()["call_id"] == other["call_id"]
        assert omar.ping() == {"type": "pong"}
    assert [one["end_reason"] for one in world.items(world.sara)] == ["missed"]
    assert [one["call_id"] for one in world.items(world.omar)] == [other["call_id"]]
    assert world.pushes() == [("phone-of-omar", "Missed call")]


def test_the_network_is_lost_and_comes_back(world):
    call_id = world.talking()
    room = uuid.UUID(call_id)
    world.rooms.people[room] = 1
    world.look(call_id)
    world.later(15)
    assert world.state(call_id) == ("connected", None)
    world.rooms.people[room] = 2
    world.later(5)
    world.rooms.people[room] = 1
    world.later(5)
    world.later(19)
    assert world.state(call_id) == ("connected", None)


def test_the_network_is_lost_and_stays_away(server, world):
    call_id = world.talking()
    server.later(seconds=60)
    world.rooms.people[uuid.UUID(call_id)] = 1
    world.look(call_id)
    world.later(19)
    assert world.state(call_id) == ("connected", None)
    world.later(1)
    world.ended(call_id, "failed", missed=False)
    # Without the time in which nobody heard anything.
    assert [one["duration_s"] for one in world.items(world.omar)] == [60]


def test_livekit_goes_away(world):
    call_id = world.talking()
    world.rooms.away = True
    world.later(5)
    world.later(20)
    assert world.state(call_id) == ("ended", "failed")


def test_livekit_is_away_from_the_start(world):
    call_id = world.call()["call_id"]
    world.ask(world.omar, call_id, "answer")
    world.rooms.away = True
    assert world.ask(world.omar, call_id, "notice", {"accept": True}) == "ended"
    world.ended(call_id, "failed", missed=False)


@pytest.mark.parametrize(("steps", "seconds"), [(("answer",), 60), (("answer", "notice"), 30)])
def test_a_phone_that_does_not_go_on(world, steps, seconds):
    call_id = world.call()["call_id"]
    for step in steps:
        world.ask(world.omar, call_id, step, {"accept": True} if step == "notice" else None)
    before = world.state(call_id)
    world.later(seconds - 1)
    assert world.state(call_id) == before
    world.later(1)
    world.ended(call_id, "failed", missed=False)


def test_the_same_request_again_is_the_same_call(server, world):
    client_id = str(uuid.uuid4())
    first = world.call(client_id=client_id)
    assert world.call(client_id=client_id) == first
    world.ask(world.sara, first["call_id"], "cancel")
    assert world.call(client_id=client_id) == first | {"state": "ended"}
    assert len(world.rows()) == 1
    # What is over stays over.
    for me, what, body in (
        (world.omar, "answer", None),
        (world.omar, "notice", {"accept": True}),
        (world.omar, "decline", None),
        (world.sara, "end", None),
    ):
        assert world.ask(me, first["call_id"], what, body) == "ended"
    assert [one["end_reason"] for one in world.items(world.sara)] == ["cancelled"]


def test_a_phone_that_forgot_its_last_call(world):
    first = world.call()["call_id"]
    second = world.call(world.sara, world.mona)
    assert second["state"] == "ringing"
    assert world.state(first) == ("ended", "cancelled")


def test_nobody_does_what_belongs_to_the_other_one(server, world):
    call_id = world.call()["call_id"]
    # Sara cannot answer or accept for Omar.
    assert world.ask(world.sara, call_id, "answer") == "ringing"
    world.ask(world.omar, call_id, "answer")
    assert world.ask(world.sara, call_id, "notice", {"accept": True}) == "answered"
    for what, body in (("answer", None), ("notice", {"accept": True}), ("decline", None), ("cancel", None)):
        assert server.ask(world.mona, "POST", f"/v1/calls/{call_id}/{what}", body).status_code == 404
    assert server.ask(world.mona, "GET", f"/v1/calls/{call_id}").status_code == 404
    assert world.state(call_id) == ("answered", None)


def test_who_cannot_be_called(server, world):
    def start(conversation_id: str, **more) -> int:
        body = {"client_id": str(uuid.uuid4()), "conversation_id": conversation_id, "notice_ok": True} | more
        return server.ask(world.sara, "POST", "/v1/calls", body).status_code

    chat = world.chat(world.sara, world.omar)
    assert start(str(uuid.uuid4())) == 404
    assert start(world.chat(world.omar, world.mona)) == 404
    assert start(chat, notice_ok=False) == 422

    server.ask(world.sara, "PUT", f"/v1/blocks/{world.omar['account_id']}", {})
    assert start(chat) == 403
    server.ask(world.sara, "DELETE", f"/v1/blocks/{world.omar['account_id']}")

    async def delete(db) -> None:
        (await db.get(m.AccountRow, uuid.UUID(world.omar["account_id"]))).status = "deleting"

    server.db(delete)
    assert start(chat) == 410
    assert world.rows() == []


def test_the_phone_that_a_push_woke(server, world):
    """A closed iPhone may have no access token ready."""
    call_id = world.call()["call_id"]
    tokens = server.tools.tokens
    omar = SimpleNamespace(id=uuid.UUID(world.omar["account_id"]))
    ring = {"access": tokens.ring_token(omar.id, uuid.UUID(call_id), server.time)}
    path = f"/v1/calls/{call_id}"
    assert server.ask(ring, "GET", path).json()["state"] == "ringing"
    # Nothing else.
    for what in ("answer", "cancel", "end", "join"):
        assert server.ask(ring, "POST", f"{path}/{what}").status_code == 401
    assert server.ask(ring, "GET", "/v1/me").status_code == 401
    other = world.call(world.mona, world.sara)["call_id"]
    assert server.ask(ring, "GET", f"/v1/calls/{other}").status_code == 401
    assert server.ask(ring, "POST", f"{path}/decline").json() == {"state": "ended"}
    assert server.ask(ring, "GET", path).json()["end_reason"] == "declined"
    server.later(minutes=2)
    assert server.ask(ring, "GET", path).status_code == 401


def test_a_phone_that_connects_later_hears_that_it_rings(server, world):
    call_id = world.call()["call_id"]
    with server.live(world.omar) as omar:
        news = omar.next()
        assert (news["type"], news["call_id"], news["state"]) == ("call", call_id, "ringing")
    with server.live(world.sara) as sara:
        assert sara.ping() == {"type": "pong"}
        world.ask(world.omar, call_id, "answer")
        assert sara.next()["state"] == "answered"
    with server.live(world.sara) as sara:
        assert sara.next()["state"] == "answered"


def test_too_many_calls(server, world):
    for _ in range(server.tools.settings.calls_at_once):
        world.ask(world.sara, world.call()["call_id"], "cancel")
    body = {"client_id": str(uuid.uuid4()), "conversation_id": world.chat(world.sara, world.omar), "notice_ok": True}
    answer = server.ask(world.sara, "POST", "/v1/calls", body)
    assert (answer.status_code, answer.json()["error"]["code"]) == (429, "slow_down")


# --- The server was restarted ---


def restart(world: World) -> None:
    """A new object knows nothing. It reads the open calls from the database."""
    server = world.server
    tools = server.tools
    old = tools.calls
    new = tools.calls = type(old)(
        tools.sessions, world.rooms, tools.queue, tools.live, tools.pushes, tools.tokens, tools.now
    )
    old._running.clear()
    server.client.portal.call(new._again)
    server.client.portal.call(new.look_at_all)


@pytest.mark.parametrize("state", ["ringing", "answered", "connecting", "connected"])
def test_the_server_was_restarted_and_nobody_is_there(world, state):
    if state == "connected":
        call_id = world.talking()
    else:
        call_id = world.call()["call_id"]
        if state != "ringing":
            world.ask(world.omar, call_id, "answer")
        if state == "connecting":
            world.ask(world.omar, call_id, "notice", {"accept": True})
    if state in ("connecting", "connected"):
        world.rooms.people[uuid.UUID(call_id)] = 0
    world.server.later(seconds=20)
    restart(world)
    assert world.state(call_id) == (state, None)
    for _ in range(12):
        world.later(5)
    world.ended(call_id, "missed" if state == "ringing" else "failed", missed=state == "ringing")


def test_an_old_call_ends_at_once_after_a_restart(world):
    call_id = world.call()["call_id"]
    world.server.later(minutes=10)
    restart(world)
    world.ended(call_id, "missed", missed=True)


def test_people_who_talk_go_on_after_a_restart(world):
    call_id = world.talking()
    restart(world)
    for _ in range(12):
        world.later(5)
    assert world.state(call_id) == ("connected", None)
    assert world.ask(world.sara, call_id, "end") == "ended"
    world.ended(call_id, "hung_up", missed=False)


def test_a_block_stays_unknown_after_a_restart(server, world):
    server.ask(world.omar, "PUT", f"/v1/blocks/{world.sara['account_id']}", {})
    call_id = world.call()["call_id"]
    restart(world)
    with server.live(world.omar) as omar:
        assert omar.ping() == {"type": "pong"}
    world.later(45)
    assert world.state(call_id) == ("ended", "missed")
    assert (world.items(world.omar), world.pushes()) == ([], [])
