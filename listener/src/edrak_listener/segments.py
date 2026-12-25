"""What was heard, as messages for the server (Appendix C). It is raw text, so it goes nowhere else."""

import uuid

from edrak_ai.interfaces import LiveSegment, Transcript

from edrak_listener.audio import PART_S


def of_note(note_id: uuid.UUID, part: int, heard: Transcript, begin: float) -> dict:
    """[begin]: when the note started, for a clock that counts through all of its parts."""
    offset = (part - 1) * PART_S
    return _segment(heard, begin, offset) | {
        "note_id": str(note_id),
        "part": part,
        # The server knows who sent the note.
        "speaker": str(uuid.UUID(int=0)),
        "segment_id": f"{note_id}-{part}",
        "final": True,
    }


def of_call(call_id: uuid.UUID, speaker: uuid.UUID, stream: str, one: LiveSegment, begin: float) -> dict:
    """[begin]: when this speaker's sound began, by the server's clock. [stream] makes the id the only one of its kind,
    also after the sound broke and began again."""
    return _segment(one.transcript, begin, 0) | {
        "call_id": str(call_id),
        "speaker": str(speaker),
        "segment_id": f"{stream}-{one.segment_id}",
        "final": one.final,
    }


def _segment(heard: Transcript, begin: float, offset: float) -> dict:
    words = [
        {"w": one.w, "start_s": round(offset + one.start_s, 3), "end_s": round(offset + one.end_s, 3), "conf": one.conf}
        for one in heard.words
    ]
    return {
        "type": "segment",
        "words": words,
        "mean_conf": heard.mean_conf if words else None,
        "speech_ratio": heard.speech_ratio,
        "recogniser": heard.recogniser,
        "start_at": begin + (words[0]["start_s"] if words else offset),
        "end_at": begin + (words[-1]["end_s"] if words else offset),
    }
