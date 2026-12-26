"""Task 6.2. All sites are made up, and none is ever opened."""

import json
import time
from pathlib import Path

import pytest
from edrak_server.engine.links import Brand, find, load_brands, spans

CONTRACTS = Path(__file__).parents[3] / "contracts"
GOLDEN = json.loads((CONTRACTS / "golden/EDRAK_golden_v0.json").read_text("utf-8"))
BRANDS = (
    *load_brands(),
    Brand("City Bank", "city bank", ("cib.example",)),
    Brand("Channel", "channel", ("cnn.example",)),
    Brand("Us", "us telecom", ("we.example", "te.example")),
)
BANK = "horizonbank.example"


def one(text: str):
    links = list(find(text, BRANDS))
    assert len(links) == 1, links
    return links[0]


def test_the_golden_links():
    seen = 0
    for conversation in GOLDEN["conversations"]:
        for event in conversation["events"]:
            links = list(find(event.get("text", ""), BRANDS))
            if "world" not in event:
                assert not links
                continue
            (link,), world = links, event["world"]
            seen += 1
            assert (link.address, link.has_token, link.lookalike_of) == (
                world["url"],
                world["has_token"],
                world["lookalike_of"],
            )
    assert seen == 11


@pytest.mark.parametrize(
    ("text", "copies"),
    [
        ("horizonbank-verify.online/login", BANK),
        ("https://horizonbank.shop", BANK),
        ("https://horizonbank.example.evil-site.com/x", BANK),
        ("https://horizonbank.example@evil-site.com/x", BANK),
        ("https://evil.com\\@horizonbank.example/", BANK),
        ("https://horizon-bank.net", BANK),
        ("https://h0rizonbank.com", BANK),
        ("https://horizonbamk.com", BANK),
        ("https://hroizonbank.com", BANK),
        ("https://horiz\u043enbank.com", BANK),  # a Cyrillic letter
        ("https://xn--horiznbank-ivi.com", BANK),  # the same name in the form of the network
        ("http://horizon\u200bbank.shop", BANK),
        ("https://sites.google.com/view/quickpost-customs-eg", "quickpost.example"),
        ("https://quickpost-eg.vercel.app", "quickpost.example"),
        ("https://digitalservices.online", "digital-services.example"),
        ("https://cib.shop", "cib.example"),
        ("https://cib-verify.com/login", "cib.example"),
        # The real ones
        ("https://www.horizonbank.example/a", None),
        ("HTTPS://QUICKPOST.EXAMPLE.", None),
        ("https://te.example/bill", None),
        # Others
        ("https://cnm.com", None),
        ("https://ibm.com", None),
        ("https://cibc.com", None),
        ("https://we-love-cats.com", None),
        ("https://news.com/horizonbank-opens-a-branch", None),
        ("https://wikipedia.org/wiki/Bank", None),
    ],
)
def test_look_alikes(text, copies):
    assert one(text).lookalike_of == copies


def test_every_link_of_a_message():
    text = "see a.com, (https://en.wikipedia.org/wiki/A_(b)). Then bit.ly/abc! \u0634\u0648\u0641https://b.com.eg/x?y=1"
    links = list(find(text, BRANDS))
    assert [text[a:b] for a, b in spans(text)] == [link.address for link in links]
    assert [(link.address, link.site) for link in links] == [
        ("a.com", "a.com"),
        ("https://en.wikipedia.org/wiki/A_(b)", "wikipedia.org"),
        ("bit.ly/abc", "bit.ly"),
        ("https://b.com.eg/x?y=1", "b.com.eg"),
    ]


@pytest.mark.parametrize(
    "text", ["call.me now.ok so.what", "i.e. e.g. 3.5 v1.2.3", "report.pdf main.py", "a@horizonbank.com", "https://"]
)
def test_no_link(text):
    assert not list(find(text, BRANDS))


def test_the_risk():
    copy, page, short, other = (
        one(t) for t in ("https://horizonbank.shop", "https://x.vercel.app/a", "https://bit.ly/a", "https://a.com/b")
    )
    assert (copy.risk, page.risk, short.risk, other.risk) == ("medium", "medium", "medium", "low")
    assert copy.later(age_days=3, age_lookup="done").risk == "high"
    assert copy.later(age_days=3000).risk == "medium"
    assert other.later(age_days=3).risk == "medium"
    assert other.later(reputation="listed").risk == "high"
    assert one("https://quickpost-eg.vercel.app").risk == "high"


def test_the_card_holds_no_address():
    link = one("https://user.name@x.example/reset?token=abc123&code=551802")
    assert link.has_token
    stored = json.dumps(link.on_card(1))
    for private in ("user.name", "abc123", "551802", "reset"):
        assert private not in stored
        assert private not in repr(link)
    assert link.on_card(1)["fetched"] is False


def test_the_list_of_companies():
    names = [brand.name for brand in load_brands()]
    assert len(names) == len(set(names)) >= 5
    assert all(brand.key == brand.key.lower() and brand.sites for brand in load_brands())


@pytest.mark.parametrize(
    "piece", ["a.", "a.com ", "https://a.com/", "www.", "-", "a-", "horizonbamk-", "(", ")", "a.b.c.d.e.f.com"]
)
def test_a_hostile_text_is_no_problem(piece):
    start = time.perf_counter()
    list(find("https://" + (piece * 4000)[:3990], BRANDS * 4))
    list(find((piece * 4000)[:4000], BRANDS * 4))
    assert time.perf_counter() - start < 3
