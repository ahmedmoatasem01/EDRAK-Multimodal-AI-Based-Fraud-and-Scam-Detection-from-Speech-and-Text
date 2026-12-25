"""The logs of the listener. They hold fixed words and ids, never what somebody said (plan, Appendix C)."""

import json
import logging
import sys
import time
import uuid

_logger = logging.getLogger("edrak_listener")


def log(event: str, *, error: BaseException | None = None, **ids: uuid.UUID) -> None:
    """One line. [event] is a fixed word in the code. Of an error only its kind is written: its text can hold words."""
    level = logging.WARNING if error is not None else logging.INFO
    line = {name: str(uuid.UUID(str(value))) for name, value in ids.items()}
    if error is not None:
        line["error"] = type(error).__name__
    _logger.log(level, event, extra={"edrak": line})


class _Lines(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        line = {"at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(record.created)), "level": record.levelname}
        if record.name == _logger.name:
            return json.dumps(line | {"event": record.msg} | record.__dict__.get("edrak", {}))
        # Other packages can write anything, so only who wrote is kept.
        return json.dumps(line | {"package": record.name})


def set_up_logs() -> None:
    handler = logging.StreamHandler(sys.stderr)
    handler.setFormatter(_Lines())
    root = logging.getLogger()
    root.handlers[:] = [handler]
    root.setLevel(logging.WARNING)
    _logger.setLevel(logging.INFO)
    # It writes about every address that it tries, and without the text that helps nobody.
    logging.getLogger("livekit").setLevel(logging.CRITICAL)
