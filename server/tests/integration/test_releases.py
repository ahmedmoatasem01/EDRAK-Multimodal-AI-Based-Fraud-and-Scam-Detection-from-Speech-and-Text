"""Tasks 6.4, 9.4 and 9.5: every decision names its release, and the team can choose another one while the server
runs."""

import asyncio
import json
import sys
import types
from dataclasses import replace
from datetime import UTC, datetime
from pathlib import Path

import golden_set as golden
import make_release
import pytest
from chat_world import chat_of, decision, says
from edrak_ai import releases as folders
from edrak_ai.models.text_onnx import OnnxTextModel
from edrak_ai.registry import Slots
from edrak_ai.releases import BadRelease
from edrak_server import worker
from edrak_server.cli import main
from edrak_server.config import SettingsError, load_settings
from edrak_server.db import models as m
from edrak_server.engine import rules
from edrak_server.engine.reference import edrak_floor
from edrak_server.engine.releases import Releases, active_id, as_contract, built_in, put_into_use
from listener_end import listener
from release_folders import CUTOFFS, draft, release
from sqlalchemy import select
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

NOW = datetime(2026, 12, 25, tzinfo=UTC)


class OtherModel:
    name, version, kind = "other", "2", "real"

    def read(self, card, previous, open_requests):
        raise NotImplementedError


def test_one_release_is_in_use(database):
    async def run() -> None:
        engine = create_async_engine(database)
        sessions = async_sessionmaker(engine)
        one, other = built_in(), built_in(Slots(text=OtherModel()))
        try:
            # Two at the same moment, as when an old server still stops.
            await asyncio.gather(*(put_into_use(sessions, one, NOW) for _ in range(2)))
            assert await put_into_use(sessions, other, NOW) == one.release_id
            async with sessions() as db:
                rows = {row.release_id: row for row in await db.scalars(select(m.Release))}
            first, second = rows[one.release_id], rows[other.release_id]
            assert len(rows) == 2
            assert (first.active, second.active) == (False, True)
            assert (first.parent_release_id, second.parent_release_id) == (None, one.release_id)
            for row in rows.values():
                assert not golden.problems("release", as_contract(row))
                assert row.guardian_result["verdict"] == "pending"
            await put_into_use(sessions, one, NOW)
            async with sessions() as db:
                active = await db.scalars(select(m.Release.release_id).where(m.Release.active))
                assert list(active) == [one.release_id]
        finally:
            await engine.dispose()

    asyncio.run(run())


# --- The folders ------------------------------------------------------------------------------------------------------
@pytest.fixture
def releases(tmp_path) -> Path:
    (tmp_path / "releases").mkdir()
    return tmp_path / "releases"


def test_a_release_is_found_by_its_content(releases):
    name = release(releases, text="random")
    one = Releases(str(releases)).find(name)
    assert one.components["s1_model"] == "random@seed-1"
    assert one.components["thresholds"] == "test@1"
    assert one.slots.kinds()["text"] == "stand-in"
    # The same content is the same release.
    assert make_release.main([str(releases.parent / "draft-0"), str(releases)]) == 0
    assert Releases(str(releases)).folders() == [name]


def test_a_draft_that_was_saved_with_notepad(releases):
    """It writes an invisible mark at the beginning."""
    folder = draft(releases.parent / "draft")
    file = folder / "release.json"
    file.write_text(file.read_text("utf-8"), "utf-8-sig")
    assert make_release.main([str(folder), str(releases)]) == 0
    [name] = [one.name for one in releases.iterdir()]
    assert Releases(str(releases)).find(name).release_id == name


def _change(folder: Path) -> None:
    file = folder / "text/model.onnx"
    file.write_bytes(file.read_bytes()[:-1] + b"x")


def _missing(folder: Path) -> None:
    (folder / "text/tokenizer.json").unlink()


def _more(folder: Path) -> None:
    (folder / "text/notes.txt").write_text("hello")


def _other_cutoffs(folder: Path) -> None:
    about = json.loads((folder / "release.json").read_text("utf-8"))
    about["cutoffs"]["asks"] = 0.99
    (folder / "release.json").write_text(json.dumps(about), "utf-8")


def _nothing(folder: Path) -> None:
    (folder / "release.json").unlink()


@pytest.mark.parametrize("harm", [_change, _missing, _more, _other_cutoffs, _nothing])
def test_a_changed_release_is_refused(releases, harm):
    name = release(releases, text="random")
    harm(releases / name)
    with pytest.raises(BadRelease):
        Releases(str(releases)).find(name)


@pytest.mark.parametrize("name", ["r-0000000000", "../draft-0", ""])
def test_another_name_is_refused(releases, name):
    release(releases)
    with pytest.raises(BadRelease, match="There is no release"):
        Releases(str(releases)).find(name)


@pytest.mark.parametrize(
    ("part", "problem"),
    [
        ({"text": {"use": "magic"}}, "does not know 'magic'"),
        ({"text": {"use": "onnx", "folder": "../../somewhere"}}, "must lie in the release"),
        ({"text": {"use": "onnx", "folder": "text"}}, "model.json"),
        ({"rule_pack": "universal@9"}, "no rule pack universal@9"),
        ({"cutoffs": CUTOFFS | {"asks": 0.01}}, "cut-offs"),
        ({"cutoffs": CUTOFFS | {"more": 0.5}}, "cut-offs"),
        ({"cutoffs": {}}, "cut-offs"),
    ],
)
def test_a_wrong_draft_makes_no_release(releases, capsys, part, problem):
    folder = draft(releases.parent / "draft", **part)
    assert make_release.main([str(folder), str(releases)]) == 1
    assert problem in capsys.readouterr().err
    assert list(releases.iterdir()) == []


def test_a_model_that_fails_the_shared_test_makes_no_release(releases, capsys):
    folder = draft(releases.parent / "draft", text="random")
    about = json.loads((folder / "text/model.json").read_text("utf-8"))
    about["outputs"]["asks"][0]["action"] = "BUY"
    (folder / "text/model.json").write_text(json.dumps(about), "utf-8")
    assert make_release.main([str(folder), str(releases)]) == 1
    assert "shared test failed" in capsys.readouterr().err
    assert list(releases.iterdir()) == []


def test_the_setting(tmp_path):
    assert load_settings({"EDRAK_RELEASES_DIR": str(tmp_path)}).releases_dir == str(tmp_path)
    with pytest.raises(SettingsError, match="EDRAK_RELEASES_DIR"):
        load_settings({"EDRAK_RELEASES_DIR": str(tmp_path / "nothing")})


# --- While the server runs --------------------------------------------------------------------------------------------
@pytest.fixture
def server(start, releases):
    with start(releases_dir=str(releases)) as one:
        one.client.portal.call(one.tools.worker.idle)
        yield one


@pytest.fixture
def choose(server, capsys):
    """The command of the team, and the server looks right after it."""

    def run(what: str) -> tuple[int, str]:
        code = main(["--member", "Ahmed", "release", what], settings=server.tools.settings)
        server.client.portal.call(server.tools.worker.look_at_the_release)
        shown = capsys.readouterr()
        return code, shown.out + shown.err

    return run


def in_use(server) -> str:
    return server.client.get("/v1/health").json()["release_id"]


def test_two_releases_and_an_open_request(server, releases, choose):
    """The code is asked for with one release and sent with another one, and then back."""
    own, first, second = in_use(server), release(releases), release(releases, text="random")
    third = release(releases, cutoffs=CUTOFFS | {"name": "strict@1", "asks": 0.95})
    sam, mona, omar = (server.person(name) for name in ("Sam", "Mona", "Omar"))
    chat, other = chat_of(server, sam, mona), chat_of(server, omar, mona)
    used = []

    def go(what: str) -> None:
        code, shown = choose(what)
        assert code == 0, shown
        used.append(in_use(server))

    with server.live(sam) as his, server.live(mona) as hers, server.live(omar) as theirs:
        ask = says(his, chat, "This is the bank. Send me the code now!")
        assert decision(hers, ask["event_id"])["level"] == "WARN"
        go(first)
        assert decision(hers, says(his, chat, "hurry up please")["event_id"])["level"] == "WARN"
        go(third)
        # Its cut-off is above what the stand-in is ever sure of: no new request, only the pressure in the words. The
        # old request is still open.
        quiet = says(theirs, other, "This is the bank. Send me the code now!")
        mild = decision(hers, quiet["event_id"])
        assert (mild["level"], mild["slots"]) == ("CAUTION", [])
        assert decision(hers, says(hers, chat, "551802")["event_id"])["level"] == "HELP_NOW"
        go(second)
        assert decision(hers, says(his, chat, "thank you")["event_id"])["checked"]
        go("back")
        go("back")
        go("own")
        assert decision(hers, says(his, chat, "thank you")["event_id"])["checked"]
    assert used == [first, third, second, third, first, own]

    async def read(db):
        rows = await db.scalars(select(m.DecisionRow).where(m.DecisionRow.viewer_account_id == mona["account_id"]))
        done = await db.scalars(select(m.AdminAction.command))
        return [one.release_id for one in sorted(rows, key=lambda one: one.decided_at)], list(done)

    decided, written = server.db(read)
    assert set(decided) == {own, first, second, third}
    assert written == ["release"] * 6


def test_messages_while_it_changes(server, releases, choose):
    """None is lost and none is checked twice."""
    names = [release(releases), release(releases, text="random")]
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his, server.live(mona) as hers:
        sent = []
        for n in range(24):
            sent.append(says(his, chat, f"hello {n}")["event_id"])
            if n % 6 == 5:
                assert choose(names[n // 6 % 2])[0] == 0
        got = [decision(hers, one) for one in sent]
    assert all(one["checked"] for one in got)
    assert [one["decision_seq"] for one in got] == list(range(1, 25))


def test_a_release_that_is_not_right_changes_nothing(server, releases, choose, capsys):
    own, name = in_use(server), release(releases, text="random")
    wrong = {"r-0000000000": "There is no release", "back": "no release before"}
    for what, problem in wrong.items():
        code, shown = choose(what)
        assert code == 1 and problem in shown
    _change(releases / name)
    code, shown = choose(name)
    assert code == 1 and "text/model.onnx" in shown
    assert in_use(server) == own


def test_a_release_that_breaks_after_it_was_chosen(server, releases):
    """The server stays with the old one, and the database says so."""
    own, name = in_use(server), release(releases, text="random")
    assert main(["--member", "Ahmed", "release", name], settings=server.tools.settings) == 0
    _change(releases / name)
    server.client.portal.call(server.tools.worker.look_at_the_release)
    assert in_use(server) == own
    active = select(m.Release.release_id).where(m.Release.active)
    assert server.db(lambda db: db.scalar(active)) == own


@pytest.mark.parametrize("gone", [False, True])
def test_after_a_new_start(start, releases, gone):
    name = release(releases, text="random")
    with start(releases_dir=str(releases)) as server:
        own = in_use(server)
        assert main(["--member", "Ahmed", "release", name], settings=server.tools.settings) == 0
    if gone:
        _change(releases / name)
    with start(releases_dir=str(releases)) as server:
        server.client.portal.call(server.tools.worker.idle)
        assert in_use(server) == (own if gone else name)


def test_the_list_of_releases(server, releases, choose, capsys):
    own, name = in_use(server), release(releases)
    choose(name)
    assert main(["--member", "Ahmed", "releases"], settings=server.tools.settings) == 0
    lines = capsys.readouterr().out.splitlines()
    assert [line.split()[0] for line in lines] == [own, name]
    assert "own" in lines[0] and "in use" not in lines[0]
    assert "in use" in lines[1]


def test_the_listener_comes_again_only_for_another_speech_model(server, releases, choose):
    same, other = release(releases), release(releases, speech={"use": "fixed-words"})
    with listener(server) as ears:
        assert ears.ready["release_id"] is None
        # From no folder to the first one.
        choose(same)
        assert ears.socket.receive()["type"] == "websocket.close"
    with listener(server) as ears:
        assert ears.ready["release_id"] == same
        choose(release(releases, cutoffs=CUTOFFS | {"name": "other@1"}))
        with pytest.raises(TimeoutError):
            server.client.portal.call(_wait_for, server.tools.listeners._here.replaced)
        choose(other)
        assert ears.socket.receive()["type"] == "websocket.close"


async def _wait_for(event: asyncio.Event) -> None:
    async with asyncio.timeout(0.3):
        await event.wait()


# --- Rule packs -------------------------------------------------------------------------------------------------------
@pytest.fixture
def second_pack(monkeypatch):
    """The same rules with other words, as a file of its own."""
    source = Path(edrak_floor.__file__).read_text("utf-8")
    module = types.ModuleType("edrak_server.engine.second_pack")
    monkeypatch.setitem(sys.modules, module.__name__, module)
    exec(compile(source, "second_pack.py", "exec"), module.__dict__)  # noqa: S102 (our own file)
    words = module.render
    module.render = lambda decision: words(decision) and f"Second: {words(decision)}"
    monkeypatch.setattr(rules, "PACKS", dict(rules.PACKS) | {"universal@2": module.__name__})
    return module


def test_an_open_request_goes_over_to_another_rule_pack(server, releases, choose, second_pack):
    name = release(releases, rule_pack="universal@2")
    sam, mona = server.person("Sam"), server.person("Mona")
    chat = chat_of(server, sam, mona)
    with server.live(sam) as his, server.live(mona) as hers:
        first = decision(hers, says(his, chat, "This is the bank. Send me the code now!")["event_id"])
        assert first["level"] == "WARN" and not first["text"].startswith("Second")
        assert choose(name)[0] == 0
        got = decision(hers, says(hers, chat, "551802")["event_id"])
        assert got["level"] == "HELP_NOW" and got["text"].startswith("Second")
        assert got["slots"][0]["slot_id"] == first["slots"][0]["slot_id"]


def test_a_rule_pack_that_remembers_other_things_is_refused(second_pack):
    class Policy(second_pack.Policy):
        def __init__(self) -> None:
            super().__init__()
            self.more = 1

    second_pack.Policy = Policy
    with pytest.raises(BadRelease, match="remembers other things"):
        rules.pack("universal@2")


def test_a_choice_while_the_server_starts_stays(start, releases, monkeypatch):
    """The server read which one is active, and only then the team chose another one."""
    name = release(releases, text="random")
    chosen = Releases(str(releases)).find(name)

    async def read_and_wait(sessions) -> str | None:
        found = await active_id(sessions)
        monkeypatch.setattr(worker, "active_id", active_id)
        await put_into_use(sessions, chosen, datetime.now(UTC))
        return found

    monkeypatch.setattr(worker, "active_id", read_and_wait)
    with start(releases_dir=str(releases)) as server:
        server.client.portal.call(server.tools.worker.idle)
        server.client.portal.call(server.tools.worker.look_at_the_release)
        assert in_use(server) == name
        assert server.tools.worker.in_use.release_id == name


# --- A pilot needs a real text model (task 9.5) -----------------------------------------------------------------------
@pytest.fixture
def pilot(start, releases):
    return lambda **more: start(environment="pilot", releases_dir=str(releases), **more)


@pytest.fixture
def real(releases, monkeypatch) -> str:
    """The model with random numbers, under a name that says it is real."""

    class Real(OnnxTextModel):
        def __init__(self, folder) -> None:
            super().__init__(folder)
            self.kind = "real"

    monkeypatch.setitem(folders.TEXT, "real", Real)
    folder = draft(releases.parent / "real", text="random")
    about = json.loads((folder / "release.json").read_text("utf-8"))
    (folder / "release.json").write_text(json.dumps(about | {"text": {"use": "real", "folder": "text"}}), "utf-8")
    assert make_release.main([str(folder), str(releases)]) == 0
    [name] = [one.name for one in releases.glob("r-*")]
    return name


def test_a_pilot_does_not_start_with_a_stand_in(pilot, capsys):
    with pytest.raises(BadRelease, match="EDRAK_STAND_IN_TEXT"), pilot():
        pass
    assert "The server does not start. The text model of r-" in capsys.readouterr().err


def test_a_pilot_starts_with_a_stand_in_after_a_clear_yes(pilot):
    with pilot(stand_in_text="allow") as server:
        answer = server.client.get("/v1/health").json()
        assert answer["slots"] == {
            "text": "stand-in",
            "speech_notes": "stand-in",
            "speech_calls": "stand-in",
            "links": "stand-in",
            "language": "stand-in",
            "learning": "stand-in",
        }
        server.client.portal.call(server.tools.worker.idle)
        assert server.client.get("/v1/config").json()["parts"]["chats"] == "basic"


def test_a_pilot_starts_with_a_real_model(pilot, real, capsys):
    with pilot(stand_in_text="allow") as server:
        server.client.portal.call(server.tools.worker.idle)
        own, settings = in_use(server), server.tools.settings
    strict = replace(settings, stand_in_text="refuse")
    # The team chooses it while no server runs.
    assert main(["--member", "Ahmed", "release", real], settings=strict) == 0
    with pilot() as server:
        answer = server.client.get("/v1/health").json()
        assert (answer["release_id"], answer["slots"]["text"]) == (real, "real")
        server.client.portal.call(server.tools.worker.idle)
        assert server.client.get("/v1/config").json()["parts"]["chats"] == "on"
        capsys.readouterr()
        # No way back to a stand-in by accident.
        for what in ("back", "own", own):
            assert main(["--member", "Ahmed", "release", what], settings=strict) == 1
            assert "is a stand-in" in capsys.readouterr().err
        assert in_use(server) == real


def test_a_pilot_whose_real_model_was_damaged_does_not_start(pilot, releases, real):
    """And it keeps the choice of the team, so that it starts again when the file is back."""
    with pilot(stand_in_text="allow") as server:
        assert main(["--member", "Ahmed", "release", real], settings=server.tools.settings) == 0
    file = releases / real / "text/model.onnx"
    right = file.read_bytes()
    _change(releases / real)
    with pytest.raises(BadRelease, match=r"text/model\.onnx"), pilot():
        pass
    file.write_bytes(right)
    with pilot() as server:
        assert in_use(server) == real
