"""Task 6.8: the age of a site comes in after the first decision (rule L4)."""

import asyncio
import uuid
from datetime import timedelta

import httpx
import pytest
from edrak_server.db import models as m
from sqlalchemy import select

LINK = "Please check your account: https://horizon-bank-check.example/login"
REGISTRIES = {"services": [[["example"], ["https://rdap.example/"]]]}


class Registry:
    """Answers when the test wants it."""

    def __init__(self, days: int | None = 3) -> None:
        self.days, self.asked, self.open = days, [], None

    async def __call__(self, request: httpx.Request) -> httpx.Response:
        self.asked.append(str(request.url))
        if self.open is not None:
            await self.open.wait()
        if request.url.host == "data.iana.org":
            return httpx.Response(200, json=REGISTRIES)
        if self.days is None:
            return httpx.Response(500)
        day = (self.server.time - timedelta(days=self.days)).isoformat()
        return httpx.Response(200, json={"events": [{"eventAction": "registration", "eventDate": day}]})

    def of(self, server) -> "Registry":
        self.server = server
        server.tools.sites._http = httpx.AsyncClient(transport=httpx.MockTransport(self), follow_redirects=False)
        return self


@pytest.fixture
def server(start):
    with start(site_age="on") as one:
        yield one


def chat_of(server, me: dict, other: dict) -> str:
    return server.ask(me, "POST", "/v1/conversations", {"account_id": other["account_id"]}).json()["conversation_id"]


def write(server, me: dict, chat: str, *texts: str) -> None:
    with server.live(me) as phone:
        for text in texts:
            phone.send({"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": chat, "text": text})
            assert phone.answer()["type"] == "accepted"


def finished(server) -> None:
    server.client.portal.call(server.tools.worker.idle)


def rows(server, table, viewer: dict) -> list:
    async def read(db):
        mine = select(table).where(table.viewer_account_id == viewer["account_id"])
        order = table.decision_seq if table is m.DecisionRow else (table.created_at, table.revision)
        return list(await db.scalars(mine.order_by(*(order if isinstance(order, tuple) else (order,)))))

    return server.db(read)


def levels(server, viewer: dict) -> list[str]:
    finished(server)
    return [one.level for one in rows(server, m.DecisionRow, viewer)]


def test_a_young_site_raises_the_warning(server):
    registry = Registry(days=3).of(server)
    sam, mona = server.person("Sam"), server.person("Mona")
    write(server, sam, chat_of(server, sam, mona), LINK)
    assert levels(server, mona) == ["CAUTION", "WARN"]
    # Only the name of the site went out.
    assert registry.asked == [
        "https://data.iana.org/rdap/dns.json",
        "https://rdap.example/domain/horizon-bank-check.example",
    ]
    first, late = rows(server, m.Card, mona)
    assert (first.body["links"][0]["lookups"]["domain_age"], first.body["links"][0]["risk"]) == ("pending", "medium")
    assert (late.revision, late.body["links"][0]["domain_age_days"], late.body["links"][0]["risk"]) == (1, 3, "high")
    assert late.body["seq"] == first.body["seq"], "no new number"
    assert late.body["text"] == first.body["text"]
    with server.live(mona) as phone:
        items = [phone.next() for _ in range(3)]
    got = sorted((one for one in items if one["kind"] == "decision"), key=lambda one: one["decision_seq"])
    assert [(one["revision"], one["checked"], one["links"][0]["risk"]) for one in got] == [
        (0, True, "medium"),
        (1, True, "high"),
    ]
    assert got[0]["card_id"] == got[1]["card_id"]
    assert got[1]["ui"]["sound"]
    # The next message with this site is right at once, and nobody is asked again.
    write(server, sam, chat_of(server, sam, mona), LINK)
    assert levels(server, mona) == ["CAUTION", "WARN", "WARN"]
    assert len(registry.asked) == 2


@pytest.mark.parametrize("days", [4000, None])
def test_an_old_site_or_no_answer_changes_nothing(server, days):
    Registry(days).of(server)
    sam, mona = server.person("Sam"), server.person("Mona")
    write(server, sam, chat_of(server, sam, mona), LINK)
    assert levels(server, mona) == ["CAUTION"]


def hold(server, registry: Registry) -> None:
    async def make() -> None:
        registry.open = asyncio.Event()

    server.client.portal.call(make)


def let_go(server, registry: Registry) -> None:
    server.client.portal.call(registry.open.set)


def chats_done(server) -> None:
    """Every message is checked, but the registry has not answered yet."""

    async def wait() -> None:
        await server.tools.worker._ready.wait()
        while server.tools.worker._chats:
            await asyncio.wait(list(server.tools.worker._chats.values()))

    server.client.portal.call(wait)


def test_a_late_fact_does_not_mix_up_the_requests(server):
    """An old message became "the latest request" before, and "done" closed the wrong one."""
    registry = Registry(days=3).of(server)
    hold(server, registry)
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    write(server, sam, chat, LINK, "Can you send me 500 EGP on FastPay right now?")
    chats_done(server)

    def slots() -> dict:
        async def read(db):
            mine = select(m.Slot).where(m.Slot.viewer_account_id == mona["account_id"])
            return {one.action: one for one in await db.scalars(mine)}

        return server.db(read)

    before = {name: (one.status, one.body["last_ask_at"], one.body["reask_count"]) for name, one in slots().items()}
    state = server.db(lambda db: db.get(m.EngineState, (uuid.UUID(chat), uuid.UUID(mona["account_id"]))))
    server.later(minutes=5)
    let_go(server, registry)
    finished(server)
    after = {name: (one.status, one.body["last_ask_at"], one.body["reask_count"]) for name, one in slots().items()}
    assert after == before
    assert {one[0] for one in after.values()} == {"pending"}
    late = server.db(lambda db: db.get(m.EngineState, (uuid.UUID(chat), uuid.UUID(mona["account_id"]))))
    assert late.last_event_at == state.last_event_at
    for name in ("last_ask_card", "slots"):
        kept = [{k: v for k, v in one.items() if "level" not in k} for one in late.state["tracker"]["slots"]]
        old = [{k: v for k, v in one.items() if "level" not in k} for one in state.state["tracker"]["slots"]]
        assert kept == old if name == "slots" else late.state["tracker"][name] == state.state["tracker"][name]
    assert late.state["policy"]["o_run"] == state.state["policy"]["o_run"]
    assert late.state["policy"]["card_time"] == state.state["policy"]["card_time"]
    write(server, mona, chat, "Sent \u2705")
    finished(server)
    done = {name for name, one in slots().items() if one.status == "done"}
    assert done == {
        name for name, one in slots().items() if one.body["last_card"] == late.state["tracker"]["last_ask_card"]
    }


def test_a_late_fact_never_starts_help_now(server):
    """An old booking code of her own stands next to a link. Then a warning is open, and the age comes in."""
    registry = Registry(days=3).of(server)
    hold(server, registry)
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    write(server, mona, chat, "My booking code is 551802, see https://horizon-bank-check.example/b")
    write(server, sam, chat, "Send me the code now")
    chats_done(server)
    assert [one.level for one in rows(server, m.DecisionRow, mona)] == ["SAFE", "WARN"]
    let_go(server, registry)
    assert "HELP_NOW" not in levels(server, mona)
    state = server.db(lambda db: db.get(m.EngineState, (uuid.UUID(chat), uuid.UUID(mona["account_id"]))))
    assert state.state["policy"]["handed"] == {}


def test_the_server_stops_before_the_answer(start):
    with start(site_age="on") as server:
        registry = Registry(days=3).of(server)
        hold(server, registry)
        sam, mona = server.person("Sam"), server.person("Mona")
        write(server, sam, chat_of(server, sam, mona), LINK)
        chats_done(server)
        assert [one.level for one in rows(server, m.DecisionRow, mona)] == ["CAUTION"]
        later = server.time
    with start(site_age="off") as server:
        # The test gives it its registry before it looks.
        server.time = later
        server.tools.sites._ages = True
        Registry(days=3).of(server)
        server.client.portal.call(server.tools.worker._prepare)
        assert levels(server, mona) == ["CAUTION", "WARN"]


def test_a_link_that_reaches_nobody_is_not_asked(server):
    registry = Registry().of(server)
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    assert server.ask(mona, "PUT", f"/v1/blocks/{sam['account_id']}", {}).status_code == 204
    write(server, sam, chat, LINK)
    finished(server)
    assert registry.asked == []
