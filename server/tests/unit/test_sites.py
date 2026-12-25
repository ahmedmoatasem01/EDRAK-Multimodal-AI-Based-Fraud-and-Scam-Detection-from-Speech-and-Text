"""Task 6.8: what is asked about a site, and what goes out for it (SEC-07)."""

import asyncio
import base64
import hashlib
import json
from datetime import UTC, datetime, timedelta

import golden_set as golden
import httpx
import pytest
from edrak_server.engine import links
from edrak_server.services.sites import Question, Sites, hashes_of

NOW = datetime(2026, 12, 25, 9, 41, tzinfo=UTC)
REGISTRIES = {"services": [[["example", "com"], ["http://old.example/", "https://rdap.example/v1/"]]]}


class World:
    """Everybody outside, and what they were asked."""

    def __init__(self, *, ages: bool = True, key: str = "") -> None:
        self.asked: list[httpx.Request] = []
        self.answers: dict[str, httpx.Response | Exception] = {
            "data.iana.org": httpx.Response(200, json=REGISTRIES),
            "rdap.example": born("2026-12-22T10:00:00Z"),
            "safebrowsing.googleapis.com": httpx.Response(200, json={"cacheDuration": "600s"}),
        }
        self.time = NOW
        transport = httpx.MockTransport(self._answer)
        self.sites = Sites(now=lambda: self.time, ages=ages, key=key, transport=transport)

    def _answer(self, request: httpx.Request) -> httpx.Response:
        self.asked.append(request)
        answer = self.answers[request.url.host]
        if isinstance(answer, Exception):
            raise answer
        return answer

    def look(self, *questions: Question) -> list[dict]:
        async def run() -> list[dict]:
            await self.sites.ask(questions)
            return [self.sites.known(one) for one in questions]

        return asyncio.run(run())


def born(*days: str) -> httpx.Response:
    events = [{"eventAction": "registration", "eventDate": day} for day in days]
    return httpx.Response(200, json={"events": [{"eventAction": "expiration", "eventDate": "2030-01-01"}, *events]})


def link(address: str) -> links.Link:
    (found,) = links.find(address, golden.BRANDS)
    return found


def test_the_age_of_a_site():
    world = World()
    question = Question("quick-shop.example")
    assert world.sites.known(question)["age_lookup"] == "pending"
    (facts,) = world.look(question)
    assert (facts["age_days"], facts["age_lookup"]) == (2, "done")
    assert [str(one.url) for one in world.asked] == [
        "https://data.iana.org/rdap/dns.json",
        "https://rdap.example/v1/domain/quick-shop.example",
    ]
    # Asked once a day, and the age goes on.
    world.time += timedelta(hours=23)
    assert world.look(question)[0]["age_days"] == 3
    assert len(world.asked) == 2


def test_two_at_the_same_time_ask_once():
    world = World()
    world.look(*[Question("quick-shop.example")] * 5)
    assert len(world.asked) == 2


@pytest.mark.parametrize("site", ["news.eg", "bank.com.eg", "203.0.113.7", "[2001:db8::1]", "localhost", ""])
def test_some_ages_are_not_published(site):
    world = World()
    (facts,) = world.look(Question(site))
    assert (facts["age_days"], facts["age_lookup"]) == (None, "done")
    assert "rdap.example" not in {one.url.host for one in world.asked}


@pytest.mark.parametrize(
    ("answer", "lookup"),
    [
        (httpx.Response(404), "done"),
        (httpx.Response(200, json={"events": []}), "done"),
        (httpx.Response(200, json={}), "done"),
        (httpx.Response(429), "failed"),
        (httpx.Response(302, headers={"location": "http://127.0.0.1/"}), "failed"),
        (httpx.Response(200, text="<html>"), "failed"),
        (httpx.Response(200, json=["no"]), "failed"),
        (httpx.Response(200, json={"events": [{"eventAction": "registration", "eventDate": "soon"}]}), "failed"),
        (httpx.Response(200, content=b" " * 1_100_000), "failed"),
        (httpx.ConnectTimeout("quick-shop.example"), "failed"),
    ],
)
def test_no_answer_is_no_age(answer, lookup, logs):
    world = World()
    world.answers["rdap.example"] = answer
    (facts,) = world.look(Question("quick-shop.example"))
    assert (facts["age_days"], facts["age_lookup"]) == (None, lookup)
    assert len(world.asked) == 2, "nothing is followed"
    assert "quick-shop" not in logs.getvalue()
    # It asks again, but not at once.
    world.answers["rdap.example"] = born("2026-12-22T10:00:00Z")
    world.look(Question("quick-shop.example"))
    assert len(world.asked) == 2
    if lookup == "failed":
        world.time += timedelta(minutes=11)
        assert world.look(Question("quick-shop.example"))[0]["age_days"] == 2


def test_switched_off_nothing_goes_out():
    world = World(ages=False)
    question = Question.about(link("https://quick-shop.example/pay"))
    assert not world.sites.asks
    assert not world.sites.open(question)
    (facts,) = world.look(question)
    assert facts == {"age_days": None, "age_lookup": "failed", "reputation": "unknown", "reputation_lookup": "failed"}
    assert not world.asked


ADDRESS = "https://pay.quick-shop.example/mona.adel/card?code=551802&mail=mona@mail.example#top"


def listed(text: str, **detail) -> dict:
    full = base64.b64encode(hashlib.sha256(text.encode()).digest()).decode()
    return {"fullHash": full, "fullHashDetails": [{"threatType": "SOCIAL_ENGINEERING"} | detail]}


def test_only_the_start_of_a_hash_goes_out():
    world = World(ages=False, key="the-key")
    question = Question.about(link(ADDRESS))
    (facts,) = world.look(question)
    assert (facts["reputation"], facts["reputation_lookup"]) == ("not_listed", "done")
    (request,) = world.asked
    sent = [base64.b64decode(value) for name, value in request.url.params.multi_items() if name == "hashPrefixes"]
    assert sent
    assert {len(one) for one in sent} == {4}
    assert set(sent) == {one[:4] for one in question.hashes}
    everything = f"{request.url} {dict(request.headers)} {request.content!r}"
    for private in ("shop", "mona", "adel", "551802", "card"):
        assert private not in everything
    # The key does not stand in the address, because addresses are written into logs.
    assert "the-key" not in str(request.url)
    assert request.headers["x-goog-api-key"] == "the-key"
    assert "551802" not in repr(question)


@pytest.mark.parametrize(
    ("answer", "reputation"),
    [
        (listed("quick-shop.example/"), "listed"),
        (listed("pay.quick-shop.example/mona.adel/card"), "listed"),
        (listed("pay.quick-shop.example/mona.adel/"), "listed"),
        (listed("other.example/"), "not_listed"),
        (listed("quick-shop.example/", attributes=["CANARY"]), "not_listed"),
        (listed("quick-shop.example/", attributes=["FRAME_ONLY"]), "not_listed"),
        (listed("quick-shop.example/", threatType="SOMETHING_NEW"), "not_listed"),
    ],
)
def test_the_comparison_is_made_here(answer, reputation):
    world = World(ages=False, key="the-key")
    world.answers["safebrowsing.googleapis.com"] = httpx.Response(200, json={"fullHashes": [answer]})
    assert world.look(Question.about(link(ADDRESS)))[0]["reputation"] == reputation


@pytest.mark.parametrize("answer", [httpx.Response(403), httpx.Response(200, json=[]), httpx.ReadTimeout("x")])
def test_the_list_of_google_fails(answer):
    world = World(ages=False, key="the-key")
    world.answers["safebrowsing.googleapis.com"] = answer
    (facts,) = world.look(Question.about(link(ADDRESS)))
    assert (facts["reputation"], facts["reputation_lookup"]) == ("unknown", "failed")


def test_a_path_is_written_in_one_way():
    def names(address: str) -> set[bytes]:
        return set(hashes_of(link(address)))

    def one(text: str) -> bytes:
        return hashlib.sha256(text.encode()).digest()

    assert one("shop.example/a/b") in names("https://shop.example/x/../a//b?c=1")
    assert one("shop.example/a%20b") in names("https://shop.example/a%2520b")
    # The highest first names count, four at most.
    found = names("https://a.b.c.d.e.f.shop.example/1/2/3/4/5.html")
    assert one("a.b.c.d.e.f.shop.example/1/2/3/4/5.html") in found
    assert one("shop.example/1/2/3/") in found
    assert one("d.e.f.shop.example/") in found
    assert one("c.d.e.f.shop.example/") not in found
    assert len(found) <= 30


def test_the_answer_of_a_registry_is_read_as_utc():
    world = World()
    world.answers["rdap.example"] = born("2026-12-25T01:00:00+05:00", "2027-01-01")
    assert world.look(Question("quick-shop.example"))[0]["age_days"] == 0
    assert json.dumps(world.sites.known(Question("quick-shop.example")))
