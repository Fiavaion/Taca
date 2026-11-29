import threading
import time

import pytest

from taca_companion.speech import BackendError


class FakeClock:
    """A clock that only moves when something sleeps or the test advances it."""

    def __init__(self):
        self.t = 100.0

    def now(self):
        return self.t

    def sleep(self, seconds):
        self.t += seconds

    def advance(self, seconds):
        self.t += seconds


@pytest.fixture
def clock():
    return FakeClock()


class FakeSpeaker:
    def __init__(self):
        self.said = []
        self.settings = []

    def say(self, text, urgent=False):
        self.said.append((text, urgent))

    def set_settings(self, rate_pct=None, volume_pct=None):
        self.settings.append((rate_pct, volume_pct))


@pytest.fixture
def speaker():
    return FakeSpeaker()


class FakeVoice:
    """Records what the bridge passes to the voice session."""

    def __init__(self):
        self.states = []
        self.commands = []
        self.events = []

    def on_state(self, frame):
        self.states.append(frame)

    def on_commands(self, frame):
        self.commands.append(frame)

    def on_event(self, event):
        self.events.append(event)


@pytest.fixture
def voice():
    return FakeVoice()


class FakeBackend:
    """A voice that records what it was asked and can be held mid-utterance."""

    def __init__(self, hold_first=False):
        self.calls = []
        self.fail = False
        self.closed = 0
        self.active = 0
        self.max_active = 0
        self.started = threading.Event()
        self.release = threading.Event()
        if not hold_first:
            self.release.set()
        self._first = True

    def speak(self, text, rate_pct, volume_pct):
        self.active += 1
        self.max_active = max(self.max_active, self.active)
        try:
            self.calls.append((text, rate_pct, volume_pct))
            self.started.set()
            if self.fail:
                raise BackendError("no voice")
            if self._first:
                self._first = False
                self.release.wait(5)
        finally:
            self.active -= 1

    def close(self):
        self.closed += 1


def wait_until(condition, timeout=5.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if condition():
            return True
        time.sleep(0.01)
    return condition()
