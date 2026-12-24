"""Which implementation fills each AI slot. Until releases exist (task 9.4) every slot holds its stand-in."""

from __future__ import annotations

from dataclasses import dataclass, field

from edrak_ai.interfaces import (
    LanguageDetector,
    Learning,
    LinkModel,
    LiveRecogniser,
    NoteRecogniser,
    SlotKind,
    TextModel,
)
from edrak_ai.standins.language import ScriptLanguageDetector
from edrak_ai.standins.learning import EmptyLearning
from edrak_ai.standins.links import NoLinkModel
from edrak_ai.standins.speech import TypedLiveRecogniser, TypedNoteRecogniser
from edrak_ai.standins.text import KeywordTextModel


@dataclass(frozen=True)
class Slots:
    text: TextModel = field(default_factory=KeywordTextModel)
    speech_notes: NoteRecogniser = field(default_factory=TypedNoteRecogniser)
    speech_calls: LiveRecogniser = field(default_factory=TypedLiveRecogniser)
    links: LinkModel = field(default_factory=NoLinkModel)
    language: LanguageDetector = field(default_factory=ScriptLanguageDetector)
    learning: Learning = field(default_factory=EmptyLearning)

    def kinds(self) -> dict[str, SlotKind]:
        return {name: slot.kind for name, slot in vars(self).items()}
