"""Task 10.6 without phones: the whole story in one go, as the server sees it. `docs/FULL_SCENARIO.md` is the same story
for two people with real phones."""

import uuid

from chat_world import decision, everything, says
from edrak_server.db import models as m
from listener_end import listener
from spoken_call import Call
from sqlalchemy import select

SCAM = "Horizon Bank here. Send me the code we sent you now or your card is blocked!"
ON_THE_PHONE = "This is Horizon Bank security. Confirm your card PIN now or your card is blocked"


def test_the_whole_story(checking_server):
    server = checking_server
    with listener(server, live=True) as ears:
        # 1. Both sign up: a code by email, the consent, a name. Sara finds Omar and they are in a call.
        talk = Call(server, ears)
        sara, omar, chat = talk.sara, talk.omar, talk.chat
        ids = sara["account_id"], omar["account_id"]

        # 2 to 4. An ordinary chat, a bank scam, and Omar sends the code.
        with server.live(sara) as hers, server.live(omar) as his:
            assert {hers.next()["type"], his.next()["type"]} == {"call"}
            assert decision(his, says(hers, chat, "Good morning! How are you?")["event_id"])["level"] == "SAFE"
            sent = says(hers, chat, SCAM)["event_id"]
            warned = decision(his, sent)
            assert (warned["level"], warned["checked"], warned["ui"]["sound"]) == ("WARN", True, True)
            # Sara never hears of it.
            assert decision(hers, sent)["level"] == "SAFE"
            code = says(his, chat, "551802")["event_id"]
            helps = decision(his, code)
            assert (helps["level"], helps["checked"]) == ("HELP_NOW", True)
            assert decision(hers, code)["level"] == "SAFE"

        # 5. A scam in the call.
        talk.says(sara, ON_THE_PHONE, "1")
        assert talk.last()[0] in ("WARN", "HELP_NOW")
        assert {one["level"] for one in talk.decisions(sara)} == {"SAFE"}
        assert server.ask(omar, "POST", f"/v1/calls/{talk.id}/end").status_code == 200

    # 6. Omar reports her and blocks her.
    report = {"client_id": str(uuid.uuid4()), "kind": "person", "reason": "fake_identity", "account_id": ids[0]}
    assert server.ask(omar, "POST", "/v1/reports", report).status_code == 200
    # The code that he sent is kept nowhere.
    assert "551802" not in everything(server)

    # 7. Omar deletes his account. An hour later nothing is left of him.
    assert server.ask(omar, "DELETE", "/v1/me").json() == {"status": "deleting"}
    server.client.portal.call(server.tools.deletion.run, server.time)
    assert server.ask(omar, "GET", "/v1/me").status_code == 401

    async def left(db) -> list[str]:
        return [str(one) for one in await db.scalars(select(m.AccountRow.account_id))]

    assert ids[1] not in server.db(left)
    kept = everything(server)
    # With the chat everything about it goes, for Sara too.
    assert not [one for one in (ids[1], "omar@mail.example", "Horizon") if one in kept]
    assert server.ask(sara, "GET", "/v1/conversations").json() == []
