"""The logs. They may hold ids, never message text, emails, tokens or codes.

Nothing is filtered out of a text, because a filter always forgets something. It works the other way round:

- Our own lines are written with `log(event, field=value)`. Only the fields below exist, and each value must look as its
  field says. Anything else is written as "hidden".
- Lines of other packages can hold anything, so only their level, their package, the kind of an error and where it
  happened are written. The few texts of `_HARMLESS` are the exception.
"""

import json
import logging
import re
import sys
import time
import traceback
from typing import TextIO

_UUID = re.compile(r"[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}")
_WORD = re.compile(r"[A-Za-z][A-Za-z_.]{0,63}")
_ROUTE = re.compile(r"(/([a-z][a-z0-9_.-]*|\{[a-z_]+\}))+")

HIDDEN = "hidden"
_FIELDS: dict[str, re.Pattern[str] | type] = {
    "request_id": _UUID,
    "account_id": _UUID,
    "conversation_id": _UUID,
    "event_id": _UUID,
    "call_id": _UUID,
    "note_id": _UUID,
    "report_id": _UUID,
    "device_id": _UUID,
    "release_id": re.compile(r"r-[0-9a-f]{10}"),
    "method": _WORD,
    "route": _ROUTE,
    "code": _WORD,
    "error": _WORD,
    "status": int,
    "ms": int,
    "count": int,
}

# What uvicorn says about its own start and end, by the text before the values are put in.
_HARMLESS = {
    "Started server process [%d]",
    "Finished server process [%d]",
    "Waiting for application startup.",
    "Application startup complete.",
    "Application startup failed. Exiting.",
    "Waiting for application shutdown.",
    "Application shutdown complete.",
    "Shutting down",
    "Uvicorn running on %s://%s:%d (Press CTRL+C to quit)",
}

_logger = logging.getLogger("edrak")


def log(event: str, *, level: int = logging.INFO, error: BaseException | None = None, **values: object) -> None:
    """One line. [event] is a fixed word in the code, never something that came from outside."""
    _logger.log(level, event, extra={"edrak": values}, exc_info=error)


def _checked(name: str, value: object) -> object:
    shape = _FIELDS.get(name)
    if shape is int:
        return value if isinstance(value, int) else HIDDEN
    if shape is None:
        return HIDDEN
    text = str(value)
    return text if shape.fullmatch(text) else HIDDEN


def _where(error: BaseException) -> list[str]:
    """The way to the error, without its text: a database or a check puts the values into it."""
    return [
        f"{frame.filename.replace(chr(92), '/').rsplit('/src/', 1)[-1].rsplit('/site-packages/', 1)[-1]}"
        f":{frame.lineno} {frame.name}"
        for frame in traceback.extract_tb(error.__traceback__)[-12:]
    ]


class SafeFormatter(logging.Formatter):
    """One JSON object a line."""

    def format(self, record: logging.LogRecord) -> str:
        line: dict[str, object] = {
            "at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(record.created)),
            "level": record.levelname,
        }
        if record.name == _logger.name:
            line["event"] = record.msg if _WORD.fullmatch(str(record.msg)) else HIDDEN
            line |= {name: _checked(name, value) for name, value in record.__dict__.get("edrak", {}).items()}
        else:
            line["package"] = record.name
            line["message"] = record.getMessage() if record.msg in _HARMLESS else HIDDEN
        error = record.exc_info[1] if record.exc_info else None
        if error is not None:
            line["error"] = type(error).__name__
            line["where"] = _where(error)
        return json.dumps(line)


def set_up_logs(stream: TextIO | None = None) -> None:
    """Every line of every package goes through [SafeFormatter]."""
    handler = logging.StreamHandler(stream or sys.stderr)
    handler.setFormatter(SafeFormatter())
    root = logging.getLogger()
    root.handlers[:] = [handler]
    root.setLevel(logging.WARNING)
    _logger.setLevel(logging.INFO)
    # Other packages bring handlers of their own, and uvicorn writes the whole address of every request.
    for name in list(logging.root.manager.loggerDict):
        one = logging.getLogger(name)
        one.handlers[:] = []
        one.propagate = True
    logging.getLogger("uvicorn.error").setLevel(logging.INFO)
    access = logging.getLogger("uvicorn.access")
    access.propagate = False
    access.disabled = True
