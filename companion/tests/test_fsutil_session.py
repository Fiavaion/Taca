import os
import re
import xml.etree.ElementTree as ET

import pytest

from taca_companion import fsutil
from taca_companion.session import Session
from conftest import wait_until


def read_session(path):
    return ET.parse(path).getroot().attrib


def test_session_xml_fields_and_beat_increments(tmp_path, clock):
    session = Session(tmp_path, clock=clock.now, sleep=clock.sleep)
    for expected in (0, 1, 2):
        session.write()
        attrs = read_session(tmp_path / "session.xml")
        assert attrs["beat"] == str(expected)
    assert attrs["protocol"] == "1"
    assert attrs["name"] == "taca-companion"
    assert re.fullmatch(r"[0-9a-f]{8}", attrs["id"])
    assert attrs["version"]
    assert [p.name for p in tmp_path.iterdir()] == ["session.xml"]


def test_new_id_each_start(tmp_path):
    assert Session(tmp_path).id != Session(tmp_path).id


def test_rename_retries_on_permission_error_then_succeeds(tmp_path, clock, monkeypatch):
    real = os.replace
    attempts = []

    def flaky(src, dst):
        attempts.append(1)
        if len(attempts) < 4:
            raise PermissionError("open in the mod")
        real(src, dst)

    monkeypatch.setattr(os, "replace", flaky)
    fsutil.atomic_write(tmp_path / "a.xml", b"x", clock.now, clock.sleep)
    assert len(attempts) == 4
    assert (tmp_path / "a.xml").read_bytes() == b"x"


def test_rename_gives_up_after_one_second_and_cleans_up(tmp_path, clock, monkeypatch):
    def refuse(src, dst):
        raise PermissionError("open in the mod")

    monkeypatch.setattr(os, "replace", refuse)
    start = clock.now()
    with pytest.raises(PermissionError):
        fsutil.atomic_write(tmp_path / "a.xml", b"x", clock.now, clock.sleep)
    assert 1.0 <= clock.now() - start < 1.1
    assert list(tmp_path.iterdir()) == []


def test_heartbeat_thread_beats_and_clean_stop_deletes_file(tmp_path):
    session = Session(tmp_path, interval=0.01)
    session.start()
    path = tmp_path / "session.xml"
    assert path.exists()

    def beat():
        # Windows refuses a read at the moment the heartbeat renames over the file.
        try:
            return int(read_session(path)["beat"])
        except (OSError, ET.ParseError):
            return -1

    assert wait_until(lambda: beat() >= 3)
    session.stop()
    assert not path.exists()


def test_stop_without_file_is_quiet(tmp_path):
    session = Session(tmp_path, interval=0.01)
    session.start()
    (tmp_path / "session.xml").unlink()
    session.stop()
