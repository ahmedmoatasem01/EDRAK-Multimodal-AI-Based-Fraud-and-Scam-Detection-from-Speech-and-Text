"""A call in which people say things. The test plays the listener."""

import json
import uuid

from call_world import World
from edrak_ai.interfaces import LiveSegment
from edrak_ai.standins.speech import transcript_of
from edrak_listener import segments
from edrak_server.db import models as m
from sqlalchemy import select

ASK = "This is Horizon Bank security. Read me the code we sent you now or your card is blocked"


class Call:
    """Sara calls Omar, whom she does not know, and Omar is the one who is protected."""

    def __init__(self, server, ears) -> None:
        self.server, self.ears = server, ears
        self.world = World(server)
        self.sara, self.omar = self.world.sara, self.world.omar
        self.chat = self.world.chat(self.sara, self.omar)
        self.id = self.world.talking()
        self.beat(self.id)

    def beat(self, *calls: str) -> None:
        self.ears.send({"type": "heartbeat", "calls": list(calls), "clock": self.server.time.timestamp()})

    def says(self, who: dict, text: str, stretch: str, final: bool = True, after: float = 2) -> None:
        self.server.later(seconds=after)
        heard = LiveSegment(stretch, final, transcript_of(text))
        begin = self.server.time.timestamp() - len(text.split()) * 0.4
        self.ears.send(segments.of_call(uuid.UUID(self.id), uuid.UUID(who["account_id"]), "s", heard, begin))
        # The server answers in the order in which it takes the messages.
        self.beat(self.id)
        self.settled()

    def settled(self) -> None:
        self.server.ask(self.omar, "GET", "/v1/me")
        self.server.client.portal.call(self.server.tools.worker.idle)

    def decisions(self, who: dict) -> list[dict]:
        async def read(db):
            mine = m.DecisionRow.viewer_account_id == uuid.UUID(who["account_id"])
            rows = await db.scalars(select(m.DecisionRow).where(mine).order_by(m.DecisionRow.decision_seq))
            return [one.body for one in rows]

        self.settled()
        return self.server.db(read)

    def last(self, who: dict | None = None) -> tuple[str, bool]:
        """The level, and whether it came with a sound and the card on the whole screen."""
        one = self.decisions(who or self.omar)[-1]
        assert one["ui"]["sound"] == one["ui"]["vibrate"] == one["ui"]["full_screen"]
        return one["level"], one["ui"]["sound"]

    def events(self) -> list[str]:
        async def read(db):
            return [
                (one.seq, one.channel, one.analysed_at is not None)
                for one in await db.scalars(select(m.Event).where(m.Event.call_id.is_not(None)).order_by(m.Event.seq))
            ]

        self.settled()
        rows = self.server.db(read)
        assert all(done for _, _, done in rows)
        assert [seq for seq, _, _ in rows] == sorted({seq for seq, _, _ in rows})
        return [channel for _, channel, _ in rows]

    def everything(self) -> str:
        """All that is stored about it."""

        async def read(db):
            out = []
            for table in (m.Card, m.S1Output, m.DecisionRow, m.Slot, m.EngineState):
                for row in await db.scalars(select(table)):
                    out.append({name: str(value) for name, value in vars(row).items() if name[0] != "_"})
            return json.dumps(out)

        self.settled()
        return self.server.db(read)

    def ends(self) -> None:
        assert self.world.ask(self.sara, self.id, "end") == "ended"
        self.settled()
