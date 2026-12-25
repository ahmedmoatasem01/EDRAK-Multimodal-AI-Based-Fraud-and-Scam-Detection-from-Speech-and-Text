"""Contacts, search, blocks and chats (task 4.7)."""

import itertools
import json
import re
import uuid
from concurrent.futures import ThreadPoolExecutor

from edrak_server.db import models as m
from edrak_server.guard import RateLimit
from sqlalchemy import func, select

NOT_FOUND = (404, "not_found")
# The only requests without a sign-in, besides signing in itself (Appendix C).
OPEN = {"/v1/health", "/v1/config"}


def error(answer) -> tuple[int, str]:
    return answer.status_code, answer.json()["error"]["code"]


def find(server, me, email: str):
    return server.ask(me, "POST", "/v1/contacts/find", {"email": email})


def save(server, me, other, name: str = "Mona"):
    return server.ask(me, "POST", "/v1/contacts", {"account_id": other["account_id"], "saved_name": name})


def talk(server, me, other):
    return server.ask(me, "POST", "/v1/conversations", {"account_id": other["account_id"]})


def block(server, me, other, body: dict | None = None):
    return server.ask(me, "PUT", f"/v1/blocks/{other['account_id']}", body or {})


def contacts(server, me) -> dict[str, dict]:
    return {one["account_id"]: one for one in server.ask(me, "GET", "/v1/contacts").json()}


def test_two_people_find_each_other(server):
    nour, mona = server.person("Nour"), server.person("Mona")
    found = find(server, nour, "Mona@mail.example").json()
    assert found == {"account_id": mona["account_id"], "display_name": "Mona", "verified_business": False}
    # Only looking changes nothing.
    assert contacts(server, nour) == {}
    saved = save(server, nour, mona, "My sister").json()
    assert (saved["saved_name"], saved["display_name"], saved["conversation_id"]) == ("My sister", "Mona", None)
    chat = talk(server, nour, mona).json()
    assert chat["account_id"] == mona["account_id"]
    assert (chat["delivered_up_to"], chat["read_up_to"]) == (0, 0)
    assert contacts(server, nour)[mona["account_id"]]["conversation_id"] == chat["conversation_id"]
    assert server.ask(nour, "GET", "/v1/conversations").json() == [chat]
    # The other person does not learn that somebody opened a chat, before the first message.
    assert contacts(server, mona) == {}
    assert server.ask(mona, "GET", "/v1/conversations").json() == []
    # Both have the same chat, whoever starts.
    again = talk(server, mona, nour).json()
    assert (again["conversation_id"], again["account_id"]) == (chat["conversation_id"], nour["account_id"])


def test_a_chat_that_is_opened_many_times_at_once_is_one(server):
    nour, mona = server.person("Nour"), server.person("Mona")
    with ThreadPoolExecutor(8) as pool:
        pairs = [(nour, mona), (mona, nour)] * 4
        chats = list(pool.map(lambda pair: talk(server, *pair).json()["conversation_id"], pairs))
    assert len(set(chats)) == 1


def test_names_of_contacts(server):
    nour, mona = server.person("Nour"), server.person("Mona")
    path = f"/v1/contacts/{mona['account_id']}"
    assert error(server.ask(nour, "PATCH", path, {"saved_name": "M"})) == NOT_FOUND
    save(server, nour, mona)
    assert server.ask(nour, "PATCH", path, {"saved_name": " Mo \u202e na "}).json()["saved_name"] == "Mo na"
    assert error(server.ask(nour, "PATCH", path, {"saved_name": " "})) == (422, "bad_request")
    # Mona never sees how she is saved.
    assert "Mo na" not in server.ask(mona, "GET", "/v1/contacts").text + server.ask(mona, "GET", "/v1/me").text
    chat = talk(server, nour, mona).json()["conversation_id"]
    removed = server.ask(nour, "DELETE", path).json()
    assert (removed["saved_name"], removed["conversation_id"]) == (None, chat)


def test_unknown_blocked_and_closed_look_the_same(server):
    nour, mona = server.person("Nour"), server.person("Mona")
    server.join("half@mail.example")
    gone = server.person("Gone")
    server.ask(gone, "DELETE", "/v1/me")
    block(server, mona, nour)
    emails = ["nobody", "mona", "half", "gone", "nour"]
    answers = [find(server, nour, f"{name}@mail.example") for name in emails]
    assert {(one.status_code, one.text) for one in answers} == {(404, answers[0].text)}
    assert len({tuple(sorted(one.headers)) for one in answers}) == 1
    for other in (mona, gone, nour, {"account_id": str(uuid.uuid4())}):
        assert error(save(server, nour, other)) == NOT_FOUND
        assert error(talk(server, nour, other)) == NOT_FOUND
        assert error(block(server, nour, other)) == NOT_FOUND
    assert contacts(server, nour) == {}


def test_who_is_blocked_sees_no_difference(server):
    nour, mona = server.person("Nour"), server.person("Mona")
    save(server, nour, mona)
    talk(server, nour, mona)

    def everything_nour_sees() -> list:
        return [
            *(server.ask(nour, "GET", path).json() for path in ("/v1/contacts", "/v1/conversations")),
            save(server, nour, mona).json(),
            talk(server, nour, mona).json(),
        ]

    before = everything_nour_sees()
    assert block(server, mona, nour).status_code == 204
    assert everything_nour_sees() == before


def test_block_and_unblock(server):
    nour, mona = server.person("Nour"), server.person("Mona")
    for _ in range(2):
        assert block(server, nour, mona).status_code == 204
    # Also somebody who was not saved is in the list, so that the block can be taken back.
    assert contacts(server, nour)[mona["account_id"]]["blocked"] is True
    assert contacts(server, nour)[mona["account_id"]]["saved_name"] is None
    assert find(server, nour, "mona@mail.example").status_code == 200
    for _ in range(2):
        assert server.ask(nour, "DELETE", f"/v1/blocks/{mona['account_id']}").status_code == 204
    assert contacts(server, nour)[mona["account_id"]]["blocked"] is False
    assert find(server, mona, "nour@mail.example").status_code == 200


def test_a_block_from_a_warning_is_remembered_once(server):
    nour, mona, omar = (server.person(name) for name in ("Nour", "Mona", "Omar"))
    chat = uuid.UUID(talk(server, nour, mona).json()["conversation_id"])
    talk(server, nour, omar)

    async def warn(db) -> None:
        db.add(m.Release(release_id="test", components={}, guardian_result={}))
        await db.flush()
        db.add(
            m.DecisionRow(
                card_id="C-1",
                revision=2,
                conversation_id=chat,
                viewer_account_id=uuid.UUID(nour["account_id"]),
                decision_seq=1,
                decided_at=server.time,
                release_id="test",
                level="WARN",
                body={},
            )
        )

    async def feedback(db) -> list[tuple]:
        kept = select(m.Feedback.viewer_account_id, m.Feedback.card_id, m.Feedback.revision, m.Feedback.kind)
        return [(str(row[0]), *row[1:]) for row in await db.execute(kept)]

    server.db(warn)
    warning = {"card_id": "C-1", "revision": 2}
    # Not about this chat, not this person's warning, and not a warning at all: blocked, but nothing is remembered.
    assert block(server, nour, omar, warning).status_code == 204
    assert block(server, mona, nour, warning).status_code == 204
    assert block(server, nour, mona, warning | {"revision": 3}).status_code == 204
    assert server.db(feedback) == []
    for _ in range(2):
        assert block(server, nour, mona, warning).status_code == 204
    assert server.db(feedback) == [(nour["account_id"], "C-1", 2, "block_contact")]
    assert error(block(server, nour, mona, {"card_id": "C-1"})) == (422, "bad_request")


def test_a_verified_business_shows_its_sites(server):
    nour, bank = server.person("Nour"), server.person("Horizon")

    def mark(verified: bool) -> dict:
        async def change(db) -> None:
            account = await db.get(m.AccountRow, uuid.UUID(bank["account_id"]))
            account.verified_business, account.official_domains = verified, ["horizonbank.example"]

        server.db(change)
        return save(server, nour, bank).json()

    assert mark(True)["official_domains"] == ["horizonbank.example"]
    assert mark(False)["official_domains"] == []


def test_searching_has_a_limit(server):
    nour = server.person("Nour")
    clock = [0.0]
    server.tools.search_limit = RateLimit(30 / 60, 30, lambda: clock[0])
    answers = [find(server, nour, f"{number}@mail.example").status_code for number in range(31)]
    assert answers == [404] * 30 + [429]
    late = find(server, nour, "mona@mail.example")
    assert (error(late), late.json()["error"]["retry_after_s"]) == ((429, "too_many_tries"), 120)
    # Somebody else can still search, and Nour can go on later.
    assert find(server, server.person("Omar"), "nour@mail.example").status_code == 200
    clock[0] = 120
    assert find(server, nour, "omar@mail.example").status_code == 200


def routes(server) -> list[tuple[str, str]]:
    """Every request that the server knows, as in its own description."""
    paths = server.client.app.openapi()["paths"]
    found = [(method.upper(), path) for path, methods in paths.items() for method in methods]
    assert len(found) >= 18
    return [one for one in found if one[1] not in OPEN and not one[1].startswith("/v1/auth/")]


def test_nothing_works_without_a_sign_in(server):
    for method, path in routes(server):
        filled = re.sub(r"\{\w+\}", str(uuid.uuid4()), path)
        assert error(server.client.request(method, filled, json={})) == (401, "signed_out"), path


def test_nobody_reaches_others_before_joining_is_finished(server):
    half, mona = server.join("half@mail.example"), server.person("Mona")
    for method, path in routes(server):
        if path.startswith("/v1/me"):
            continue
        filled = re.sub(r"\{\w+\}", mona["account_id"], path)
        body = {"account_id": mona["account_id"], "saved_name": "M", "email": "mona@mail.example"}
        assert error(server.ask(half, method, filled, body)) == (403, "join_first"), path


def test_a_third_account_never_reads_the_data_of_a_pair(server):
    """SEC-04. Omar knows every id of Nour and Mona and tries them everywhere, as a path and in the body."""
    nour, mona, omar = (server.person(name) for name in ("Nour", "Mona", "Omar"))
    save(server, nour, mona, "My-secret-name")
    save(server, mona, nour, "Her-secret-name")
    chat = talk(server, nour, mona).json()["conversation_id"]
    block(server, mona, nour)
    ids = [nour["account_id"], mona["account_id"], chat]

    omar_id, chat_id = uuid.UUID(omar["account_id"]), uuid.UUID(chat)
    not_omars = [
        (m.Contact, m.Contact.owner_account_id != omar_id),
        (m.Block, m.Block.blocker_id != omar_id),
        (m.Conversation, m.Conversation.conversation_id == chat_id),
        (m.ConversationMember, m.ConversationMember.conversation_id == chat_id),
        (m.AccountRow, m.AccountRow.account_id != omar_id),
    ]

    async def of_the_pair(db) -> list[str]:
        rows = [await db.execute(select(*table.__table__.c).where(theirs)) for table, theirs in not_omars]
        return sorted(repr(row) for found in rows for row in found)

    before = server.db(of_the_pair)
    assert len(before) == 2 + 1 + 1 + 2 + 2
    # The requests below fit no contract on purpose.
    server.client.event_hooks["response"].clear()
    answers = []
    for (method, path), one, other in itertools.product(routes(server), ids, ids):
        if (method, path) == ("DELETE", "/v1/me"):
            continue
        body = {"account_id": other, "conversation_id": chat, "saved_name": "X", "display_name": "Omar"}
        body |= {"email": "mona@mail.example"}
        answers.append(server.ask(omar, method, re.sub(r"\{\w+\}", one, path), body).text)
    seen = "\n".join(answers)
    assert len(answers) > 100
    for secret in (chat, "secret-name", "mail.example"):
        assert secret not in seen, secret
    assert server.db(of_the_pair) == before
    # Omar has a chat of his own with each of them, and it is another one.
    own = {one["conversation_id"] for one in server.ask(omar, "GET", "/v1/conversations").json()}
    assert len(own) == 2
    assert chat not in own
    # He knows nothing about the block between them.
    assert not any(one["blocked"] for one in contacts(server, omar).values() if one["account_id"] not in ids[:2])


def test_the_search_leaves_no_trace_in_the_logs(server, logs):
    nour = server.person("Nour")
    find(server, nour, "mona.hassan@mail.example")
    written = logs.getvalue()
    routes = [json.loads(line).get("route") for line in written.splitlines()]
    assert "/v1/contacts/find" in routes
    assert "mona" not in written
    assert server.db(lambda db: db.scalar(select(func.count()).select_from(m.Contact))) == 0
