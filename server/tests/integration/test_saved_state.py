"""Task 6.6: the clock, and a server that stops at a bad moment (rules L5 and L6)."""

import asyncio
import uuid

import pytest
from edrak_server.db import models as m
from sqlalchemy import func, select


def write(server, me: dict, other: dict, *texts: str) -> str:
    """Sends without waiting for any check."""
    chat = server.ask(me, "POST", "/v1/conversations", {"account_id": other["account_id"]}).json()["conversation_id"]
    with server.live(me) as phone:
        for text in texts:
            phone.send({"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": chat, "text": text})
            assert phone.answer()["type"] == "accepted"
    return chat


def checked(server) -> None:
    server.client.portal.call(server.tools.worker.idle)


def decisions(server, viewer: dict) -> list[m.DecisionRow]:
    rows = select(m.DecisionRow).where(m.DecisionRow.viewer_account_id == viewer["account_id"])

    async def read(db):
        return list(await db.scalars(rows.order_by(m.DecisionRow.decision_seq)))

    return server.db(read)


def test_warnings_end_when_they_should(checking_server):
    server = checking_server
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = write(server, sam, mona, "Send me the code now")
    write(server, mona, sam, "551802")
    checked(server)
    assert [one.level for one in decisions(server, mona)] == ["WARN", "HELP_NOW"]

    def look() -> list[str]:
        server.client.portal.call(server.tools.worker.look_at_the_time)
        checked(server)
        return [one.level for one in decisions(server, mona)]

    server.later(hours=47, minutes=59)
    assert look() == ["WARN", "HELP_NOW"]
    server.later(minutes=2)
    assert look() == ["WARN", "HELP_NOW", "WARN"]
    server.later(days=12)
    assert look() == ["WARN", "HELP_NOW", "WARN", "SAFE"]
    assert look() == ["WARN", "HELP_NOW", "WARN", "SAFE"]
    last = decisions(server, mona)[-1]
    # Of the last message, without a word about whether it is checked.
    assert (last.checked, last.revision, last.decision_seq) == (None, 2, 4)
    slot = server.db(lambda db: db.scalar(select(m.Slot).where(m.Slot.viewer_account_id == mona["account_id"])))
    assert (slot.status, slot.level) == ("dropped", "SAFE")
    assert slot.closed_at == server.time
    # Her phone gets them all in their order.
    mona = server.sign_in("mona@mail.example")
    with server.live(mona) as phone:
        items = [phone.next() for _ in range(5)]
    got = [one for one in items if one["kind"] == "decision"]
    assert [one["level"] for one in got] == ["WARN", "HELP_NOW", "WARN", "SAFE"]
    assert ["checked" in one for one in got] == [True, True, False, False]
    assert not any(one["ui"]["sound"] for one in got[2:])
    assert got[-1]["conversation_id"] == chat


def test_opening_a_chat_looks_at_the_time_first(checking_server):
    server = checking_server
    sam, mona, omar = server.person("Sam"), server.person("Mona"), server.person("Omar")
    chat = server.ask(sam, "POST", "/v1/conversations", {"account_id": mona["account_id"]}).json()["conversation_id"]
    path = f"/v1/conversations/{chat}/protection"
    assert server.ask(mona, "GET", path).json() is None
    write(server, sam, mona, "Send me the code now")
    checked(server)
    now = server.ask(mona, "GET", path).json()
    assert (now["level"], now["checked"], now["decision_seq"]) == ("WARN", True, 1)
    assert server.ask(sam, "GET", path).json()["level"] == "SAFE"
    assert server.ask(omar, "GET", path).status_code == 404
    assert server.ask(omar, "GET", f"/v1/conversations/{uuid.uuid4()}/protection").status_code == 404
    server.later(days=14, minutes=1)
    mona = server.sign_in("mona@mail.example")
    later = server.ask(mona, "GET", path).json()
    assert (later["level"], later["decision_seq"], later["revision"]) == ("SAFE", 2, 1)
    assert "checked" not in later


STEPS = ["before the check", "after the check", "after the first person", "after both", "after it is saved"]


@pytest.mark.parametrize("step", STEPS)
def test_a_server_that_stops_leaves_nothing_unchecked(start, step, monkeypatch):
    texts = ["Hello", "Send me the code now", "are you there?"]
    with start() as server:
        sam, mona = server.person("Sam"), server.person("Mona")
        worker, saved = server.tools.worker, []

        def stop(*_: object, **__: object) -> None:
            # The same as when the program ends here: nothing behind this line runs, and nothing is committed.
            raise asyncio.CancelledError

        async def stop_soon(*_: object) -> None:
            stop()

        if step == "before the check":
            monkeypatch.setattr(worker, "_check", stop_soon)
        elif step == "after the check":
            monkeypatch.setattr(worker, "_save", stop_soon)
        elif step == "after the first person":
            save = worker._save

            async def once(*what: object) -> None:
                if saved:
                    stop()
                saved.append(1)
                await save(*what)

            monkeypatch.setattr(worker, "_save", once)
        elif step == "after both":
            monkeypatch.setattr(server.tools.queue, "analysed", stop_soon)
        else:
            monkeypatch.setattr(worker, "_tell", stop)
        write(server, sam, mona, *texts)
        checked(server)
        # What is saved is saved for both.
        assert len(decisions(server, mona)) == len(decisions(server, sam)) < 3
        monkeypatch.undo()
    with start() as server:
        checked(server)
        open_events = select(func.count()).select_from(m.Event).where(m.Event.analysed_at.is_(None))
        assert server.db(lambda db: db.scalar(open_events)) == 0
        for one, levels in ((mona, ["SAFE", "WARN", "WARN"]), (sam, ["SAFE"] * 3)):
            rows = decisions(server, one)
            assert [row.decision_seq for row in rows] == [1, 2, 3]
            assert [row.level for row in rows] == levels
        with server.live(mona) as phone:
            items = [phone.next() for _ in range(6)]
        assert [one["kind"] for one in items].count("decision") == 3
