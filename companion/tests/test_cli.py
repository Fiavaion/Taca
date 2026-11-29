import json
import sys
import threading
import time
import uuid
import xml.etree.ElementTree as ET

import pytest

from taca_companion import cli
from taca_companion.paths import GAME_SUBFOLDER, default_bridge_dir, documents_folder
from conftest import FakeBackend, wait_until

windows_only = pytest.mark.skipif(sys.platform != "win32", reason="named pipes are Windows only")


def test_main_with_no_command_means_run(monkeypatch, tmp_path):
    seen = []
    monkeypatch.setattr(cli, "run", lambda directory, stop, hub_port: seen.append((directory, hub_port)))
    assert cli.main(["--dir", str(tmp_path)]) == 0
    assert cli.main(["--dir", str(tmp_path), "--hub-port", "9000"]) == 0
    assert seen == [(tmp_path, 8231), (tmp_path, 9000)]


@pytest.mark.parametrize("port", ["0", "70000", "-1", "hub"])
def test_main_refuses_a_hub_port_that_is_not_a_port(tmp_path, port):
    with pytest.raises(SystemExit):
        cli.main(["--dir", str(tmp_path), "--hub-port", port])


def test_main_send_rejects_argument_without_equals(tmp_path):
    with pytest.raises(SystemExit):
        cli.main(["send", "--dir", str(tmp_path), "vehicle.lights", "on"])


@windows_only
def test_run_works_from_files_alone_and_removes_session_on_stop(tmp_path):
    stop = threading.Event()
    backend = FakeBackend()
    name = rf"\\.\pipe\FS25_Taca_test_{uuid.uuid4().hex}"
    folder = tmp_path / "bridge"
    thread = threading.Thread(target=cli.run, args=(folder, stop, backend, name))
    thread.start()
    try:
        assert wait_until(lambda: (folder / "session.xml").exists())
        assert ET.parse(folder / "session.xml").getroot().get("name") == "taca-companion"
        state = folder / "state.json"
        state.write_text(json.dumps({"event": "state", "protocol": 1, "upMs": 1, "seq": 1, "recent": []}))
        time.sleep(0.8)  # long enough for the poller to take the first frame as the starting point
        state.write_text(json.dumps({"event": "state", "protocol": 1, "upMs": 251, "seq": 2, "recent": [
            {"event": "say", "seq": 2, "speak": "From the file", "urgent": False}]}))
        assert wait_until(lambda: [c[0] for c in backend.calls] == ["From the file"], 5)
    finally:
        stop.set()
        thread.join(5)
    assert not thread.is_alive()
    assert not (folder / "session.xml").exists()
    assert backend.closed >= 1


@windows_only
def test_ctrl_c_still_removes_the_session_file(tmp_path):
    class InterruptedEvent:
        def wait(self, timeout=None):
            raise KeyboardInterrupt

    name = rf"\\.\pipe\FS25_Taca_test_{uuid.uuid4().hex}"
    with pytest.raises(KeyboardInterrupt):
        cli.run(tmp_path, InterruptedEvent(), FakeBackend(), name)
    assert list(tmp_path.iterdir()) == []


def mod_that_acks(folder, ok):
    """Plays the mod: reads command.xml, deletes it, and answers in state.json."""
    stop = threading.Event()

    def loop():
        path = folder / "command.xml"
        while not stop.wait(0.02):
            if path.exists():
                req = ET.parse(path).getroot().get("req")
                path.unlink()
                ack = {"event": "ack", "seq": 1, "req": req, "ok": ok}
                if not ok:
                    ack.update(reason="wrong_context", text="Not in a vehicle")
                (folder / "state.json").write_text(json.dumps({"event": "state", "protocol": 1, "recent": [ack]}))

    thread = threading.Thread(target=loop)
    thread.start()
    return stop, thread


@pytest.mark.parametrize("ok, code, text", [(True, 0, "ok"), (False, 1, "refused: wrong_context - Not in a vehicle")])
def test_send_prints_the_ack(tmp_path, capsys, ok, code, text):
    (tmp_path / "session.xml").write_text("<session/>")
    stop, thread = mod_that_acks(tmp_path, ok)
    try:
        assert cli.send(tmp_path, "vehicle.lights", ["on=true"]) == code
    finally:
        stop.set()
        thread.join()
    assert capsys.readouterr().out.strip() == text


def test_send_with_no_answer_starts_no_heartbeat_and_says_so(tmp_path, capsys):
    assert cli.send(tmp_path, "game.board", []) == 1
    out = capsys.readouterr()
    assert out.out.strip() == "no answer"
    assert "No companion is running" in out.err
    assert (tmp_path / "command.xml").exists()
    assert not (tmp_path / "session.xml").exists()


def test_send_refuses_when_the_mod_protocol_is_newer(tmp_path, capsys):
    (tmp_path / "state.json").write_text(json.dumps({"event": "state", "protocol": 2}))
    assert cli.send(tmp_path, "game.board", []) == 1
    assert not (tmp_path / "command.xml").exists()
    assert "update" in capsys.readouterr().err


def test_default_bridge_folder_is_under_documents():
    folder = default_bridge_dir()
    assert folder.parts[-len(GAME_SUBFOLDER):] == GAME_SUBFOLDER
    assert folder.is_relative_to(documents_folder())


@windows_only
def test_documents_folder_is_an_existing_absolute_path():
    assert documents_folder().is_absolute() and documents_folder().is_dir()
