import logging
import subprocess
import sys
from pathlib import Path

import pytest

from taca_companion.speech import BackendError, PowerShellBackend, Speaker, sapi_rate, sapi_volume
from conftest import FakeBackend, wait_until

FAKE_HOST = str(Path(__file__).with_name("fake_host.py"))


@pytest.fixture
def running():
    made = []

    def make(backend, **kwargs):
        speaker = Speaker(backend, **kwargs)
        speaker.start()
        made.append(speaker)
        return speaker

    yield make
    for speaker in made:
        speaker.stop()


def test_lines_are_spoken_in_order_one_at_a_time(running):
    backend = FakeBackend(hold_first=True)
    speaker = running(backend)
    for text in ("a", "b", "c"):
        speaker.say(text)
    assert backend.started.wait(2)
    assert [c[0] for c in backend.calls] == ["a"]
    backend.release.set()
    assert wait_until(lambda: len(backend.calls) == 3)
    assert [c[0] for c in backend.calls] == ["a", "b", "c"]
    assert backend.max_active == 1


def test_urgent_goes_to_the_front_without_cutting_off_the_current_line(running):
    backend = FakeBackend(hold_first=True)
    speaker = running(backend)
    speaker.say("current")
    assert backend.started.wait(2)
    speaker.say("normal 1")
    speaker.say("normal 2")
    speaker.say("urgent 1", urgent=True)
    speaker.say("urgent 2", urgent=True)
    assert [c[0] for c in backend.calls] == ["current"]
    backend.release.set()
    assert wait_until(lambda: len(backend.calls) == 5)
    assert [c[0] for c in backend.calls] == ["current", "urgent 1", "urgent 2", "normal 1", "normal 2"]
    assert backend.max_active == 1


def test_rate_and_volume_apply_to_the_next_utterance(running):
    backend = FakeBackend(hold_first=True)
    speaker = running(backend)
    speaker.say("first")
    assert backend.started.wait(2)
    speaker.set_settings(150, 40)
    speaker.say("second")
    backend.release.set()
    assert wait_until(lambda: len(backend.calls) == 2)
    assert backend.calls == [("first", 100, 100), ("second", 150, 40)]


def test_queue_is_bounded(running):
    backend = FakeBackend(hold_first=True)
    speaker = running(backend, max_queue=3)
    speaker.say("current")
    assert backend.started.wait(2)
    for i in range(10):
        speaker.say(f"line {i}")
    backend.release.set()
    assert wait_until(lambda: len(backend.calls) == 4)
    assert [c[0] for c in backend.calls] == ["current", "line 7", "line 8", "line 9"]


def test_failing_voice_is_logged_once_and_the_speaker_keeps_going(running, caplog):
    backend = FakeBackend()
    backend.fail = True
    speaker = running(backend)
    for i in range(3):
        speaker.say(f"x{i}")
    assert wait_until(lambda: len(backend.calls) == 3)
    backend.fail = False
    speaker.say("works")
    assert wait_until(lambda: len(backend.calls) == 4)
    assert len([r for r in caplog.records if r.levelno == logging.WARNING]) == 1


def test_rate_and_volume_mapping():
    assert sapi_rate(100) == 0
    assert sapi_rate(150) == 5
    assert sapi_rate(50) == -5
    assert sapi_rate(1000) == 10 and sapi_rate(0) == -10
    assert sapi_volume(55.4) == 55 and sapi_volume(300) == 100 and sapi_volume(-5) == 0


def fake_backend(tmp_path, **kwargs):
    log = tmp_path / "host.log"
    return PowerShellBackend(command=[sys.executable, FAKE_HOST, str(log)], **kwargs), log


def entries(log):
    return [line.split("|", 3) for line in log.read_text(encoding="utf-8").splitlines()]


def test_text_travels_as_data_not_as_script_or_arguments(tmp_path):
    backend, log = fake_backend(tmp_path)
    nasty = '"; Remove-Item * ; $(calc) `n é中\U0001F69C'
    try:
        backend.speak(nasty, 120, 80)
    finally:
        backend.close()
    [(pid, rate, volume, text)] = entries(log)
    assert (rate, volume, text) == ("2", "80", nasty)


def test_one_host_is_reused_and_restarted_after_it_dies(tmp_path):
    backend, log = fake_backend(tmp_path)
    try:
        backend.speak("one", 100, 100)
        backend.speak("two", 100, 100)
        with pytest.raises(BackendError):
            backend.speak("die", 100, 100)
        backend.speak("three", 100, 100)
    finally:
        backend.close()
    pids = [e[0] for e in entries(log)]
    assert pids[0] == pids[1] == pids[2]
    assert pids[3] != pids[0]


def test_host_that_hangs_is_killed_and_replaced(tmp_path):
    backend, log = fake_backend(tmp_path, base_timeout=0.2)
    try:
        with pytest.raises(BackendError):
            backend.speak("hang", 100, 100)
        backend.speak("after", 100, 100)
    finally:
        backend.close()
    assert [e[3] for e in entries(log)] == ["hang", "after"]


def test_host_that_cannot_start_is_logged_once_and_the_speaker_survives(running, caplog, monkeypatch):
    attempts = []

    def cannot_start(*args, **kwargs):
        attempts.append(1)
        raise FileNotFoundError("no such program")

    monkeypatch.setattr(subprocess, "Popen", cannot_start)
    speaker = running(PowerShellBackend(command=["taca-no-such-program"]))
    for i in range(6):
        speaker.say(f"x{i}")
    assert wait_until(lambda: len(attempts) == 6)
    assert len([r for r in caplog.records if r.levelno == logging.WARNING]) == 1


@pytest.mark.skipif(sys.platform != "win32", reason="needs Windows speech")
def test_real_windows_host_speaks_a_line_to_null_output():
    backend = PowerShellBackend(null_output=True)
    try:
        backend.speak("Taca speech test é", 100, 100)
        backend.speak("A second line", 150, 50)
    finally:
        backend.close()
