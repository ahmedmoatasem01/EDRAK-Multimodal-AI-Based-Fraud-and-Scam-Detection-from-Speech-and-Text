"""The live engine for one event (rule R7): masks it once, then goes once through the card, the text model, the tracker
and the rules for each of the two people.

It knows no database and no network. The worker gives it what is stored and saves what comes back.
"""

import copy
import uuid
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass, field, replace
from datetime import UTC, datetime
from typing import Any

from edrak_ai.interfaces import Transcript
from edrak_ai.registry import Slots

from .card_builder import CardBuilder, Contact, Prepared, Said, contact_facts
from .links import YOUNG_DAYS, Brand, Link, later_on_card
from .masking import Asked, Tail
from .reading import Reader, Reading, nothing_read
from .reference.edrak_floor import RANK
from .releases import InUse, built_in
from .state import PersonState

Json = dict[str, Any]
# What is known about the site of a link already. Nothing is looked up here.
SiteFacts = Callable[[Link], Mapping[str, Any] | None]


@dataclass
class Person:
    """One of the two people: what is stored for them, and the other one as they know them."""

    account_id: uuid.UUID | str
    state: PersonState
    contact: Contact = field(repr=False)


@dataclass(frozen=True)
class Outcome:
    """What one event means for one person. All of it is masked."""

    viewer: uuid.UUID | str
    card: Json
    # Numbers only: where the links are in the original text.
    places: Json
    # None: the engine failed before it had any.
    s1_output: Json | None
    decision: Json
    decision_seq: int
    # The release that decided.
    release_id: str
    level_before: str
    text: str
    tracked: Sequence[Json]
    # The requests that changed, as contract `slot` objects.
    requests: Sequence[Json]
    # None: nobody could read it, so it stays as it is stored.
    state: PersonState | None
    # Made by time or by the person, not by a message: it says nothing about whether a message is checked.
    by_itself: bool = False
    # Made by a fact that came in later. Nobody said anything.
    late: bool = False

    @property
    def next_end_at(self) -> datetime | None:
        end = self.state.next_end() if self.state else None
        return None if end is None else datetime.fromtimestamp(end, UTC)


class Engine:
    def __init__(
        self, using: Slots | InUse, brands: Sequence[Brand], site_facts: SiteFacts = lambda link: None
    ) -> None:
        """One engine for one release. With only [Slots], everything else is as this program has it."""
        self.in_use = using if isinstance(using, InUse) else built_in(using)
        self._builder = CardBuilder(self.in_use.slots.language, brands, self.in_use.slots.links)
        self._reader = Reader(self.in_use.slots.text, self.in_use.cutoffs)
        self._rules = self.in_use.rules
        self._site_facts = site_facts

    def analyse(
        self,
        said: Said,
        sender: Person,
        other: Person | None,
        *,
        now: datetime,
        revision: int = 0,
        card_id: Callable[[uuid.UUID | str], str] | None = None,
    ) -> tuple[Prepared, list[Outcome]]:
        """The states of the two people change. `other` is None when the event never reaches them (rule R8)."""
        event = self.prepare(said, sender)
        outcomes = [
            self._for(person, event, now, revision, card_id(person.account_id) if card_id else None)
            for person in (sender, other)
            if person is not None
        ]
        if other is not None and revision == 0:
            _remember_what_is_asked(other, [event])
        return event, outcomes

    def analyse_note(
        self, parts: Sequence[Said], sender: Person, other: Person | None, *, now: datetime
    ) -> list[Outcome]:
        """A voice note, part by part. A number can go on in the next part, so all of them are masked first."""
        events: list[Prepared] = []
        tail = None
        for said in parts:
            event = self.prepare(said, sender, tail)
            tail = event.masked.tail
            events.append(event)
            _settle(events)
        people = [person for person in (sender, other) if person is not None]
        outcomes = [self._for(person, event, now, 0, None) for event in events for person in people]
        if other is not None:
            _remember_what_is_asked(other, events)
        return outcomes

    def hear(
        self,
        said: Said,
        sender: Person,
        other: Person,
        *,
        now: datetime,
        tail: Tail | None,
        revisions: Mapping[uuid.UUID | str, int],
        provisional: bool,
    ) -> tuple[Prepared, list[Outcome]]:
        """What somebody says in a call (rule L9). `tail` is the end of what the same person said before.

        [provisional] words may turn out to be wrong. They can open a request and so raise the level. They never close
        one, and a code in them never starts HELP NOW. The caller keeps the states only for the final words."""
        event = self.prepare(said, sender, tail)
        outcomes = [
            self._for(one, event, now, revisions[one.account_id], None, provisional=provisional, latest=not provisional)
            for one in (sender, other)
        ]
        if not provisional:
            _remember_what_is_asked(other, [event])
        return event, outcomes

    def prepare(self, said: Said, sender: Person, tail: Tail | None = None) -> Prepared:
        """Masks it in the context of the sender (rule L1): the last message of the other person, and the secrets that
        are still asked from the sender."""
        state = sender.state
        still = Asked.by(None, [s["object_type"] for s in state.tracker.slots if s["status"] == "pending"])
        event = self._builder.prepare(said, Asked(state.asked.kinds | still.kinds, state.asked.unread), tail)
        known = [link.later(**facts) if (facts := self._site_facts(link)) else link for link in event.links]
        return event.with_links(known, self._builder.brands) if known else event

    def _for(
        self,
        person: Person,
        event: Prepared,
        now: datetime,
        revision: int,
        card_id: str | None,
        *,
        provisional: bool = False,
        latest: bool | None = None,
    ) -> Outcome:
        """`latest`: it becomes "the card before" for the text model. Without a word a first revision does."""
        state = self._state(person)
        card = self._builder.card(event, person.account_id, person.contact, now=now, revision=revision, card_id=card_id)
        before = copy.deepcopy(state.tracker.slots)
        ended = self._end_idle(state, card)
        waiting = [s for s in state.tracker.slots if s["status"] == "pending"]
        reading = self._reader.read(card, state.previous, copy.deepcopy(waiting))
        shown = card
        if provisional:
            certain, refs = reading.certain | {"updates": []}, reading.refs | {"updates": []}
            reading, shown = replace(reading, certain=certain, refs=refs), card | {"masks": []}
        tracked = state.tracker.step(card, reading.certain, reading.refs)
        decision, level_before = state.policy.decide(shown, reading.certain, state.tracker, tracked)
        if event.said.channel in ("voice_note", "call_segment") and _is_unheard(event.said.transcript):
            # The rules take it for silence, which is checked (rule R10).
            decision["checked"] = decision["checked"] and card["sender_role"] == "U"
        if latest if latest is not None else revision == 0:
            state.previous = card
        places = event.places | {"marks": _marks(event, card, state, tracked)}
        return self._outcome(person, card, places, reading, decision, level_before, tracked, [*before], ended)

    def time_passes(self, person: Person, *, now: datetime, revision: int) -> Outcome:
        """Something ends by itself (rule L5). The decision is silent."""
        one = self._by_itself(person, now, revision, None)
        one.decision["ui"] |= {"sound": False, "vibrate": False, "full_screen": False}
        return one

    def already_did_it(self, person: Person, slot_id: str | None, *, now: datetime, revision: int) -> Outcome | None:
        """The person says that they did what was asked. Without a `slot_id` it is the newest request of the warning.
        None: there is no such request, or it is done already."""
        open_ones = [s for s in person.state.tracker.slots if s["status"] != "done"]
        if slot_id is None:
            top = max((RANK[s["level"]] for s in open_ones), default=0)
            shown = [s for s in open_ones if RANK[s["level"]] == top > 0]
            slot = max(shown, key=lambda s: s["last_ask_at"], default=None)
        else:
            slot = next((s for s in open_ones if s["slot_id"] == slot_id), None)
        return slot and self._by_itself(person, now, revision, slot["slot_id"])

    def _by_itself(self, person: Person, now: datetime, revision: int, done: str | None) -> Outcome:
        """The tracker and the rules run with an empty event of the other person. The decision belongs to the last card.
        The text model is not asked. `done` is the request that the person carried out."""
        state = self._state(person)
        last = state.previous
        if last is None:
            raise ValueError("nothing was said yet")
        empty = self._empty_card(person, last, now, revision)
        # The rules keep the links of each card by its id. Under the id of the last card they would lose its links.
        empty["card_id"] = f"{last['card_id']}:end"
        if "P14" not in state.policy.flags:
            # Time ends warnings and starts none, also when somebody was saved under this name in the meantime.
            empty["contact"]["name_matches_saved_contact"] = None
        calls = state.policy.in_call, state.policy.call_alerted
        before = copy.deepcopy(state.tracker.slots)
        ended = self._end_idle(state, empty)
        reading = nothing_read(empty)
        tracked = state.tracker.step(empty, reading.certain, reading.refs)
        for slot in state.tracker.slots:
            if slot["slot_id"] == done:
                slot["status"], slot["status_at"] = "done", empty["occurred_at"]
        decision, level_before = state.policy.decide(empty, reading.certain, state.tracker, tracked)
        decision["card_id"] = empty["card_id"] = last["card_id"]
        state.policy.in_call, state.policy.call_alerted = calls
        return self._outcome(
            person, empty, {"links": []}, reading, decision, level_before, tracked, before, ended, by_itself=True
        )

    def late_facts(
        self,
        person: Person,
        card: Json,
        places: Json,
        facts: Sequence[Mapping[str, Any]],
        *,
        checked: bool,
        now: datetime,
        revision: int,
    ) -> Outcome | None:
        """Something about the links of an older message came in (rule L4). `card` is what is stored for it, `facts` has
        one entry for each of its links, `checked` is what its decision said. Only the rules run again: no request opens
        or closes, nothing becomes "the latest", and HELP NOW never starts. None: it changes nothing."""
        links = [later_on_card(link, more) for link, more in zip(card["links"], facts, strict=True)]
        if [_seen(link) for link in links] == [_seen(link) for link in card["links"]]:
            return None
        state = self._state(person)
        policy = state.policy
        contact = contact_facts(person.contact, self._builder.brands, now)
        revised = card | {
            "revision": revision,
            "available_at": now.timestamp(),
            "links": links,
            "contact": contact,
        }
        # For the rules it happens now. Its secrets were counted when it came.
        shown = copy.deepcopy(revised) | {"occurred_at": now.timestamp(), "masks": []}
        if "P14" not in policy.flags:
            shown["contact"]["name_matches_saved_contact"] = None
        card_id = card["card_id"]
        kept = set(policy.o_run), dict(policy.handed), policy.card_time.get(card_id, card["occurred_at"])
        before = copy.deepcopy(state.tracker.slots)
        reading = nothing_read(shown)
        decision, level_before = policy.decide(shown, reading.certain, state.tracker, [])
        policy.o_run, policy.handed, policy.card_time[card_id] = kept
        decision["checked"] = checked
        if state.previous and state.previous["card_id"] == card_id:
            state.previous = revised
        one = self._outcome(person, shown, places, reading, decision, level_before, [], before, [], late=True)
        return replace(one, card=revised)

    def not_checked(
        self, person: Person, said: Said, last: Json | None, *, decision_seq: int, readable: bool, now: datetime
    ) -> Outcome:
        """The engine failed at this message. The level stays as in the `last` decision, silently, and the message
        is not checked (rule R10). `said` holds no words: they may be what broke it. `readable`: the state could be
        read."""
        card = self._builder.card(self._builder.prepare(said), person.account_id, person.contact, now=now)
        before = last or {"level": "SAFE", "slots": [], "reason": None, "help": None, "ui": {"badges": []}}
        quiet = dict.fromkeys(("sound", "vibrate", "full_screen", "protection_notice", "show_to_other_party"), False)
        decision = {
            "schema": "edrak.decision/1",
            "card_id": card["card_id"],
            "revision": 0,
            "viewer_account": card["viewer_account"],
            **{name: copy.deepcopy(before[name]) for name in ("level", "slots", "reason", "help")},
            "checked": False,
            "ui": quiet | {"badges": list(before["ui"]["badges"])},
            "rules": [],
            "history_kept": True,
        }
        state = person.state if readable else None
        if state is not None:
            state.decision_seq = decision_seq
            if card["sender_role"] == "O":
                # Perhaps it asked for a code. So the next bare number is hidden, whatever it is (rule L1).
                state.asked = Asked(state.asked.kinds, unread=True)
        return Outcome(
            viewer=person.account_id,
            card=card,
            places={"links": []},
            s1_output=None,
            decision=decision,
            decision_seq=decision_seq,
            release_id=self.in_use.release_id,
            level_before=before["level"],
            text=self.text(decision),
            tracked=[],
            requests=[],
            state=state,
        )

    def text(self, decision: Json) -> str:
        """The full reason, in the words of the rule pack."""
        return self._rules.render(decision)

    def _state(self, person: Person) -> PersonState:
        person.state.follow(self._rules)
        return person.state

    def _empty_card(self, person: Person, last: Json, now: datetime, revision: int) -> Json:
        said = Said(
            event_id="",
            conversation_id=last["conversation_id"],
            seq=last["seq"],
            channel="chat",
            # Anybody but the viewer.
            sender="",
            occurred_at=now,
        )
        card = self._builder.card(
            self._builder.prepare(said),
            person.account_id,
            person.contact,
            now=now,
            revision=revision,
            card_id=last["card_id"],
        )
        return card | {"note_id": last["note_id"], "part": last["part"]}

    def _end_idle(self, state: PersonState, card: Json) -> list[Json]:
        """The tracker ends a request after 14 days without a new ask. Then it goes, before the card is read: otherwise
        "done" would bring it back to life (rule L5)."""
        idle = state.idle(card["occurred_at"])
        if idle:
            empty = nothing_read(card)
            state.tracker.step(card, empty.certain, empty.refs)
        ended = state.remove(idle)
        return [slot | {"level": "SAFE", "status_at": card["occurred_at"]} for slot in ended]

    def _outcome(
        self,
        person: Person,
        card: Json,
        places: Json,
        reading: Reading,
        decision: Json,
        level_before: str,
        tracked: Sequence[Json],
        before: Sequence[Json],
        ended: Sequence[Json],
        by_itself: bool = False,
        late: bool = False,
    ) -> Outcome:
        state = person.state
        changed = [copy.deepcopy(slot) for slot in state.tracker.slots if slot not in before]
        state.decision_seq += 1
        state.decided_at = card["occurred_at"]
        state.trim(card["occurred_at"], keep_ids=reading.given_ids)
        return Outcome(
            viewer=person.account_id,
            card=card,
            places=places,
            s1_output=reading.raw,
            decision=decision,
            decision_seq=state.decision_seq,
            release_id=self.in_use.release_id,
            level_before=level_before,
            text=self.text(decision),
            tracked=tracked,
            requests=[*changed, *ended],
            state=state,
            by_itself=by_itself,
            late=late,
        )


def _seen(link: Json) -> tuple:
    """What a rule or a sentence on the phone can depend on."""
    age = link["domain_age_days"]
    return link["risk"], age if age is not None and age < YOUNG_DAYS else None, link["reputation"] == "listed"


def _marks(event: Prepared, card: Json, state: PersonState, tracked: Sequence[Json]) -> list[list]:
    """For each request of this message, the place of the words that name it. Numbers and the id of the request."""
    if card["sender_role"] != "O":
        return []
    asked = {one["slot"] for one in tracked if one["kind"] in ("open", "reask")}
    found = []
    for slot in state.tracker.slots:
        if slot["slot_id"] in asked:
            place = event.place_of(slot["object_type"])
            found += [[slot["slot_id"], *place]] if place else []
    return found


def _is_unheard(heard: Transcript | None) -> bool:
    """Nobody listened, or there was a voice and no word of it was recognised, as with another language."""
    return heard is None or (not heard.words and heard.speech_ratio > 0)


def _remember_what_is_asked(person: Person, events: Sequence[Prepared]) -> None:
    """What a bare reply of this person can answer now. A sound without words changes nothing."""
    said = [event for event in events if event.source != "none"]
    if said:
        words = " ".join(event.said.words for event in said)
        person.state.asked = Asked.by(words, unread=not all(event.supported for event in said))


def _settle(events: list[Prepared]) -> None:
    """The last part shows what the digits at the end of the parts before it were."""
    kind = events[-1].masked.began_before
    place = len(events) - 2
    while kind is not None and place >= 0:
        earlier = events[place]
        events[place] = earlier.settled(kind)
        if earlier.masked.began_before is None:
            return
        place -= 1
