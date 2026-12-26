"""What the pilot shows (task 10.4): the test payments, and the numbers for the objectives O1, O4 and O5.

The report counts. It holds no text, no name, no email and no id, so it can go into the thesis as it is. What it cannot
know stands in it too: a crash of the app, and the word error rate, which needs recordings that a person wrote down.
"""

import uuid
from collections import Counter, defaultdict
from collections.abc import Iterable, Sequence
from datetime import datetime, timedelta
from typing import Any

from sqlalchemy import exists, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from edrak_server.db import models as m
from edrak_server.engine import marks
from edrak_server.errors import ApiError

Json = dict[str, Any]
_WARNED = ("WARN", "HELP_NOW")
SCENARIOS = ("chat", "voice_note", "link", "call")
# Of O5: live, and still within the same stretch of speech.
LIVE_S, SEGMENT_S = 3.0, 8.0
# A phone that says it showed a warning so long before the server decided has a wrong clock.
_CLOCK = timedelta(seconds=1)


class Sandbox:
    def __init__(self, sessions: async_sessionmaker[AsyncSession]) -> None:
        self._sessions = sessions

    async def save(self, me: uuid.UUID, client_id: uuid.UUID, chat: uuid.UUID, kind: str, now: datetime) -> None:
        """Once for each [client_id]: a phone without an answer sends it again."""
        member = exists().where(m.ConversationMember.conversation_id == chat, m.ConversationMember.account_id == me)
        async with self._sessions.begin() as db:
            if not await db.scalar(select(member)):
                raise ApiError(404, "not_found")
            row = insert(m.SandboxAction).values(
                account_id=me, client_id=client_id, conversation_id=chat, kind=kind, at=now
            )
            await db.execute(row.on_conflict_do_nothing())


async def report(sessions: async_sessionmaker[AsyncSession], since: datetime) -> Json:
    async with sessions() as db:
        events = {
            one.event_id: one
            for one in await db.scalars(select(m.Event).where(m.Event.received_at >= since, m.Event.dropped.is_(False)))
        }
        decisions = list(
            await db.scalars(
                select(m.DecisionRow).where(m.DecisionRow.decided_at >= since).order_by(m.DecisionRow.decision_seq)
            )
        )
        cards = {
            (one.card_id, one.revision): one
            for one in await db.scalars(select(m.Card).where(m.Card.created_at >= since))
        }
        calls = {one.call_id: one for one in await db.scalars(select(m.Call).where(m.Call.created_at >= since))}
        members = defaultdict(set)
        for one in await db.scalars(select(m.ConversationMember)):
            members[one.conversation_id].add(one.account_id)
        people = set(
            await db.scalars(
                select(m.AccountRow.account_id).where(
                    m.AccountRow.status == "active", m.AccountRow.consent_at.is_not(None)
                )
            )
        )
        actions = list(await db.scalars(select(m.SandboxAction).where(m.SandboxAction.at >= since)))
        feedback = Counter(await db.scalars(select(m.Feedback.kind).where(m.Feedback.at >= since)))
        missed = Counter(await db.scalars(select(m.AccountReport.kind).where(m.AccountReport.at >= since)))
    warnings = _warnings(decisions, cards, events, calls)
    return {
        "since": since.isoformat(),
        "releases": sorted({one.release_id for one in decisions}),
        "O1": _scenarios(people, members, events, decisions, cards, calls),
        "O4": _before_the_person_acts(actions, decisions),
        "O5": _speech(events, cards) | {"call_warnings": _delays(warnings["call_segment"])},
        "warnings": {
            "chat": _delays(warnings["chat"]),
            "voice_note": _delays(warnings["voice_note"]),
            "by_level": dict(Counter(one.level for one in decisions if one.checked is not None and _is_news(one))),
        },
        "feedback": {kind: feedback[kind] for kind in m.FEEDBACK if kind != "displayed"}
        | {"reported_people": missed["person"], "reported_messages": missed["missed_scam"]},
    }


def _is_news(one: m.DecisionRow) -> bool:
    """It came with a sound, so the person was warned now and not before."""
    return bool(one.body["ui"]["sound"] or one.body["ui"]["vibrate"])


def _scenarios(
    people: set[uuid.UUID],
    members: dict[uuid.UUID, set[uuid.UUID]],
    events: dict[uuid.UUID, m.Event],
    decisions: Sequence[m.DecisionRow],
    cards: dict[tuple[str, int], m.Card],
    calls: dict[uuid.UUID, m.Call],
) -> Json:
    """Who went through which of the four. Both people of a chat count: one acts the scam, the other one is warned."""
    did: dict[str, set[uuid.UUID]] = {name: set() for name in SCENARIOS}
    checked = {one.card_id for one in decisions if one.checked}
    wrote = defaultdict(set)
    for card in cards.values():
        event = events.get(card.event_id)
        if event is None or card.card_id not in checked:
            continue
        both = members[card.conversation_id]
        if event.channel == "chat":
            wrote[card.conversation_id].add(event.sender_account_id)
            if card.body["links"]:
                did["link"] |= both
        elif event.channel == "voice_note":
            did["voice_note"] |= both
    for writers in wrote.values():
        if len(writers) == 2:
            did["chat"] |= writers
    spoken = {one.call_id for one in events.values() if one.channel == "call_segment"}
    for call in calls.values():
        # A call in which nothing was heard shows nothing about the warnings.
        if call.connected_at and call.call_id in spoken:
            did["call"] |= {call.caller_id, call.callee_id}
    unchecked = Counter(
        events[card.event_id].channel
        for key, card in cards.items()
        if card.event_id in events
        and key[0] not in checked
        and card.viewer_account_id != events[card.event_id].sender_account_id
    )
    connected = [one for one in calls.values() if one.connected_at]
    return {
        "people": len(people),
        "people_who_did": {name: len(did[name] & people) for name in SCENARIOS},
        "people_who_did_all_four": len(people.intersection(*did.values())),
        "events": dict(Counter(one.channel for one in events.values() if one.channel in ("chat", "voice_note"))),
        "not_checked": dict(unchecked),
        "calls": {
            "connected": len(connected),
            "ended_by": dict(Counter(one.end_reason for one in calls.values() if one.end_reason)),
            "seconds": round(
                sum((one.ended_at - one.connected_at).total_seconds() for one in connected if one.ended_at)
            ),
            "seconds_not_checked": round(sum(one.unchecked_s for one in connected)),
        },
    }


def _before_the_person_acts(actions: Iterable[m.SandboxAction], decisions: Sequence[m.DecisionRow]) -> Json:
    """O4a: a warning that was really on the screen before the test payment, and after the last one in this chat."""
    shown = defaultdict(list)
    for one in decisions:
        if one.level in _WARNED and one.displayed_at is not None:
            shown[one.conversation_id, one.viewer_account_id].append(_shown_at(one))
    before: dict[tuple, datetime] = {}
    lead: list[float] = []
    kinds: Counter[str] = Counter()
    for action in sorted(actions, key=lambda one: one.at):
        where = action.conversation_id, action.account_id
        kinds[action.kind] += 1
        times = [at for at in shown[where] if at < action.at and (where not in before or at > before[where])]
        if times:
            lead.append((action.at - min(times)).total_seconds())
        before[where] = action.at
    count = kinds.total()
    return {
        "test_actions": dict(kinds),
        "warned_before": len(lead),
        "share": round(len(lead) / count, 3) if count else None,
        "seconds_before": _spread(lead),
    }


def _shown_at(one: m.DecisionRow) -> datetime:
    return max(one.displayed_at, one.decided_at)


def _warnings(
    decisions: Sequence[m.DecisionRow],
    cards: dict[tuple[str, int], m.Card],
    events: dict[uuid.UUID, m.Event],
    calls: dict[uuid.UUID, m.Call],
) -> dict[str, list[float | None]]:
    """For each new warning the seconds until it was on the screen. None: never shown, or by a wrong clock."""
    found: dict[str, list[float | None]] = defaultdict(list)
    for one in decisions:
        card = cards.get((one.card_id, one.revision))
        event = card and events.get(card.event_id)
        if event is None or one.level not in _WARNED or not _is_news(one):
            continue
        said = event.received_at
        if event.channel == "call_segment":
            said = _last_asking_word(card, one, calls.get(event.call_id)) or event.occurred_at
        seen = one.displayed_at
        right = seen is not None and seen >= one.decided_at - _CLOCK
        found[event.channel].append(max((_shown_at(one) - said).total_seconds(), 0.0) if right else None)
    return found


def _last_asking_word(card: m.Card, one: m.DecisionRow, call: m.Call | None) -> datetime | None:
    """The times of the words count from the moment in which both were connected."""
    words = marks.shown(card.places, one.body)
    return call.connected_at + timedelta(seconds=max(end for _, end in words)) if words and call else None


def _delays(seconds: Sequence[float | None]) -> Json:
    known = [one for one in seconds if one is not None]
    return {
        "warnings": len(seconds),
        "shown": len(known),
        "seconds": _spread(known),
        "within_3_s": sum(one <= LIVE_S for one in known),
        "within_8_s": sum(one <= SEGMENT_S for one in known),
    }


def _spread(values: Sequence[float]) -> Json | None:
    if not values:
        return None
    ordered = sorted(values)

    def at(share: float) -> float:
        """The nearest value, not one between two."""
        return round(ordered[min(int(share * len(ordered)), len(ordered) - 1)], 2)

    return {"p50": at(0.5), "p90": at(0.9), "most": round(ordered[-1], 2)}


def _speech(events: dict[uuid.UUID, m.Event], cards: dict[tuple[str, int], m.Card]) -> Json:
    """How much was heard. The last revision of each stretch, once and not for each of the two people."""
    last: dict[uuid.UUID, m.Card] = {}
    for (_, revision), card in cards.items():
        if card.body.get("speech") and (card.event_id not in last or revision > last[card.event_id].revision):
            last[card.event_id] = card
    found: Json = {}
    for channel in ("voice_note", "call_segment"):
        mine = [
            (events[id_], card.body["speech"])
            for id_, card in last.items()
            if id_ in events and events[id_].channel == channel
        ]
        words = [len(speech["words"]) for _, speech in mine]
        found[channel] = {
            "speakers": len({event.sender_account_id for event, speech in mine if speech["words"]}),
            "words": sum(words),
            "recognisers": sorted({speech["recogniser"] for _, speech in mine}),
        }
    return found


NOT_MEASURED = """\
Not in here:
  O1  Whether the app crashed, and what people understood: the notes of whoever is with the testers.
  O4  Families that the model never saw, and the Guardian: the tests of the AI team.
  O5  The word error rate: it needs recordings that a person wrote down."""


def as_text(found: Json) -> str:
    """For the terminal."""

    def spread(name: str, one: Json | None) -> str:
        return (
            f"{name}: half within {one['p50']} s, 90 % within {one['p90']} s, at most {one['most']} s"
            if one
            else f"{name}: none yet"
        )

    def counts(one: Json) -> str:
        return ", ".join(f"{name} {count}" for name, count in one.items()) or "none"

    def delays(name: str, one: Json) -> str:
        line = spread(f"  {name}, {one['shown']} of {one['warnings']} shown", one["seconds"])
        return f"{line}\n    within 3 s: {one['within_3_s']}, within 8 s: {one['within_8_s']}"

    one, four, five, warned = found["O1"], found["O4"], found["O5"], found["warnings"]
    share = "none yet" if four["share"] is None else f"{four['share']:.0%} (wanted: 80 %)"
    return "\n".join(
        [
            f"Pilot since {found['since']}, with {', '.join(found['releases']) or 'no release yet'}",
            "",
            "O1  The app and the pilot (wanted: 20 people with all four)",
            f"  people with an account: {one['people']}",
            f"  went through: {counts(one['people_who_did'])}",
            f"  all four: {one['people_who_did_all_four']}",
            f"  messages: {counts(one['events'])}; not checked: {counts(one['not_checked'])}",
            f"  calls: {one['calls']['connected']} connected, {one['calls']['seconds']} s, of them "
            f"{one['calls']['seconds_not_checked']} s not checked; ended by: {counts(one['calls']['ended_by'])}",
            "",
            "O4  Warned before the person acts",
            f"  test payments and codes: {counts(four['test_actions'])}",
            f"  warned before: {four['warned_before']}, {share}",
            spread("  time between the warning and the action", four["seconds_before"]),
            "",
            "O5  Speech",
            *(
                f"  {name}: {five[key]['words']} words of {five[key]['speakers']} speakers "
                f"(wanted: 2,600 of 10), heard by {', '.join(five[key]['recognisers']) or 'nobody'}"
                for name, key in (("voice notes", "voice_note"), ("calls", "call_segment"))
            ),
            delays("warnings in calls, from the last asking word", five["call_warnings"]),
            "",
            "Other warnings",
            delays("chats", warned["chat"]),
            delays("voice notes", warned["voice_note"]),
            f"  new warnings by level: {counts(warned['by_level'])}",
            f"  people said: {counts(found['feedback'])}",
            "",
            NOT_MEASURED,
        ]
    )
