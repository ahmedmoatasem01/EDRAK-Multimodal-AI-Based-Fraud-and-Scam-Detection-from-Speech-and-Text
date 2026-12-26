"""The keys of the queue: a new one every 30 days, and none older than 60 (task 8.7)."""

import os
import re
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta

import pytest
from cryptography.exceptions import InvalidTag
from edrak_server.services import keys as module
from edrak_server.services.keys import KeysError, QueueKeys

START = datetime(2026, 12, 26, 3, tzinfo=UTC)
HERE = b"here"


def after(**time: float) -> datetime:
    return START + timedelta(**time)


def test_old_keys_are_gone_after_a_moved_clock(tmp_path):
    folder = tmp_path / "keys"
    keys = QueueKeys(folder, START)
    [first] = folder.iterdir()
    raw = first.read_text()
    assert re.fullmatch("[0-9a-f]{64}", raw)
    first_id, closed = keys.close(b"hello", HERE)

    keys.turn(after(days=29, hours=23))
    assert keys.known == [first_id]
    keys.turn(after(days=30))
    second_id, _ = keys.close(b"hello", HERE)
    assert keys.known == [first_id, second_id]
    assert keys.open(first_id, closed, HERE) == b"hello"

    keys.turn(after(days=59, hours=23))
    assert first.exists()
    keys.turn(after(days=60))
    assert not first.exists()
    assert first_id not in keys.known
    assert raw not in "".join(one.read_text() for one in folder.iterdir())
    with pytest.raises(InvalidTag):
        keys.open(first_id, closed, HERE)


def test_the_file_is_written_over_before_it_goes(tmp_path, monkeypatch):
    keys = QueueKeys(tmp_path, START)
    [first] = tmp_path.iterdir()
    monkeypatch.setattr(module.Path, "unlink", lambda self, missing_ok=False: None)
    monkeypatch.setattr(module, "_remove", os.remove if os.name != "nt" else lambda path: None)
    module._destroy(first)
    assert first.read_text() == "0" * 64
    assert keys.known


def test_a_server_that_was_off_for_a_year_starts_with_a_new_key(tmp_path):
    old = QueueKeys(tmp_path, START).known
    late = QueueKeys(tmp_path, after(days=365))
    assert len(late.known) == 1
    assert late.known != old


def test_the_same_keys_after_a_new_start_and_in_another_program(tmp_path):
    one, other = QueueKeys(tmp_path, START), QueueKeys(tmp_path, after(hours=1))
    key_id, closed = one.close(b"hello", HERE)
    assert other.open(key_id, closed, HERE) == b"hello"
    # The other program is the first one who sees that it is time. This one learns of it within an hour.
    other.turn(after(days=31))
    one.turn(after(days=31, minutes=59))
    assert one.known == other.known
    assert len(one.known) == 2


def test_many_programs_at_once_make_one_key(tmp_path):
    with ThreadPoolExecutor(8) as many:
        found = list(many.map(lambda _: QueueKeys(tmp_path, START).known, range(16)))
    assert len({tuple(one) for one in found}) == 1
    assert len(list(tmp_path.iterdir())) == 1


@pytest.mark.skipif(os.name != "posix", reason="Windows does not delete a file that is open")
def test_many_programs_at_once_destroy_one_key(tmp_path):
    QueueKeys(tmp_path, START)
    QueueKeys(tmp_path, after(days=31))
    with ThreadPoolExecutor(8) as many:
        found = list(many.map(lambda _: QueueKeys(tmp_path, after(days=60)).known, range(16)))
    assert {len(one) for one in found} == {1}


def test_a_damaged_key_is_no_key(tmp_path):
    QueueKeys(tmp_path, START)
    [first] = tmp_path.iterdir()
    first.chmod(0o600)
    first.write_text("short")
    first.chmod(0o400)
    with pytest.raises(KeysError) as error:
        QueueKeys(tmp_path, START)
    assert "short" not in str(error.value)


@pytest.mark.skipif(os.name != "posix", reason="Windows has other rights")
def test_nobody_else_can_read_them(tmp_path):
    folder = tmp_path / "keys"
    QueueKeys(folder, START)
    [first] = folder.iterdir()
    assert (folder.stat().st_mode & 0o777, first.stat().st_mode & 0o777) == (0o700, 0o400)
    first.chmod(0o440)
    with pytest.raises(KeysError, match="Others can read"):
        QueueKeys(folder, START)
