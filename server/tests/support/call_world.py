"""Three people who call each other. LiveKit and Google are played by this file."""

import uuid

from edrak_server.db import models as m
from edrak_server.services.livekit import NoRooms
from edrak_server.services.push import Push
from sqlalchemy import select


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


def restart(world: World) -> None:
    """A new object knows nothing. It reads the open calls from the database."""
    server = world.server
    tools = server.tools
    old = tools.calls
    new = tools.calls = type(old)(
        tools.sessions,
        world.rooms,
        tools.queue,
        tools.live,
        tools.pushes,
        tools.tokens,
        tools.listeners,
        tools.worker,
        tools.now,
    )
    old._running.clear()
    server.client.portal.call(new._again)
    server.client.portal.call(new.look_at_all)
