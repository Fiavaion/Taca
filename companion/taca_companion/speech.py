"""Speech: a queue that says one line at a time, and the Windows voice behind it.

The voice is System.Speech.Synthesis in one long-lived PowerShell process. The text is
sent to it as base64 on stdin, so it is data and never part of a command line or script.
"""

import base64
import collections
import logging
import os
import queue
import subprocess
import threading
from pathlib import Path

log = logging.getLogger("taca_companion")

MAX_QUEUE = 20
START_TIMEOUT_SECONDS = 20.0
SPEAK_TIMEOUT_SECONDS = 30.0
SPEAK_TIMEOUT_PER_CHAR = 0.3
HOST_SCRIPT = Path(__file__).with_name("speech_host.ps1")


class BackendError(Exception):
    """The voice could not speak a line."""


def sapi_rate(rate_pct):
    """Map the player's rate percent (100 = normal) to the voice's -10..10 scale."""
    return max(-10, min(10, round((rate_pct - 100) / 10)))


def sapi_volume(volume_pct):
    return max(0, min(100, round(volume_pct)))


def default_command():
    root = os.environ.get("SystemRoot", r"C:\Windows")
    exe = Path(root) / "System32" / "WindowsPowerShell" / "v1.0" / "powershell.exe"
    script = base64.b64encode(HOST_SCRIPT.read_text(encoding="utf-8").encode("utf-16-le")).decode("ascii")
    return [str(exe), "-NoProfile", "-NonInteractive", "-EncodedCommand", script]


class PowerShellBackend:
    """Speaks through the host process, starting it when needed and again after it dies."""

    def __init__(self, command=None, null_output=False, base_timeout=SPEAK_TIMEOUT_SECONDS):
        self._command = command
        self._null_output = null_output
        self._base_timeout = base_timeout
        self._proc = None
        self._lines = None

    def speak(self, text, rate_pct, volume_pct):
        """Return when the line has been spoken. Raise BackendError if it could not be."""
        proc, lines = self._ensure_host()
        text_b64 = base64.b64encode(text.encode("utf-8")).decode("ascii")
        request = f"{sapi_rate(rate_pct)} {sapi_volume(volume_pct)} {text_b64}\n"
        try:
            proc.stdin.write(request.encode("ascii"))
            proc.stdin.flush()
        except (OSError, ValueError) as exc:
            self.close()
            raise BackendError(f"speech host not reachable: {exc}") from exc
        answer = self._answer(lines, self._base_timeout + SPEAK_TIMEOUT_PER_CHAR * len(text))
        if answer != "done":
            raise BackendError("speech host did not finish the line")

    def close(self):
        proc, self._proc, self._lines = self._proc, None, None
        if proc is None:
            return
        proc.kill()
        proc.wait()
        for stream in (proc.stdin, proc.stdout):
            try:
                stream.close()
            except OSError:
                pass

    def _answer(self, lines, timeout):
        """Return the host's next line, or None (after closing the host) if it died or hung."""
        try:
            line = lines.get(timeout=timeout)
        except queue.Empty:
            line = None
        if line is None:
            self.close()
        return line

    def _ensure_host(self):
        """Return the running host and its output lines, starting a new host if needed."""
        if self._proc is not None and self._proc.poll() is None:
            return self._proc, self._lines
        self.close()
        command = self._command or default_command()
        env = dict(os.environ)
        if self._null_output:
            env["TACA_SPEECH_NULL"] = "1"
        try:
            proc = subprocess.Popen(
                command,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                env=env,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
            )
        except OSError as exc:
            raise BackendError(f"speech host could not start: {exc}") from exc
        lines = queue.Queue()
        self._proc, self._lines = proc, lines
        threading.Thread(target=_pump, args=(proc.stdout, lines), name="speech-reader", daemon=True).start()
        if self._answer(lines, START_TIMEOUT_SECONDS) != "ready":
            raise BackendError("speech host did not start")
        return proc, lines


def _pump(stream, lines):
    """Pass each stdout line of the host to a queue; None marks the end of the stream."""
    try:
        for raw in stream:
            lines.put(raw.decode("ascii", "replace").strip())
    except (OSError, ValueError):
        pass
    lines.put(None)


class Speaker:
    """A queue of lines, spoken one at a time on its own thread."""

    def __init__(self, backend, max_queue=MAX_QUEUE):
        self._backend = backend
        self._max_queue = max_queue
        self._urgent = collections.deque()
        self._normal = collections.deque()
        self._cond = threading.Condition()
        self._stopped = False
        self._rate = 100
        self._volume = 100
        self._failing = False
        self._held = False
        self._thread = threading.Thread(target=self._run, name="speaker", daemon=True)

    def start(self):
        self._thread.start()

    def stop(self):
        with self._cond:
            self._stopped = True
            self._cond.notify()
        self._backend.close()
        self._thread.join()
        self._backend.close()

    def set_settings(self, rate_pct=None, volume_pct=None):
        """Apply to the next utterance; the one being spoken is not changed."""
        with self._cond:
            if rate_pct is not None:
                self._rate = rate_pct
            if volume_pct is not None:
                self._volume = volume_pct

    def hold(self):
        """Start no new line until release(), while the microphone records. The line being spoken finishes."""
        with self._cond:
            self._held = True

    def release(self):
        with self._cond:
            self._held = False
            self._cond.notify()

    def say(self, text, urgent=False):
        with self._cond:
            (self._urgent if urgent else self._normal).append(text)
            if len(self._urgent) + len(self._normal) > self._max_queue:
                (self._normal or self._urgent).popleft()
                log.debug("speech queue full; oldest line dropped")
            self._cond.notify()

    def _next(self):
        with self._cond:
            while not self._stopped and (self._held or not (self._urgent or self._normal)):
                self._cond.wait()
            if self._stopped:
                return None
            text = (self._urgent or self._normal).popleft()
            return text, self._rate, self._volume

    def _run(self):
        while True:
            item = self._next()
            if item is None:
                return
            try:
                self._backend.speak(*item)
            except BackendError as exc:
                if not self._failing:
                    log.warning("speech failed: %s", exc)
                self._failing = True
            else:
                if self._failing:
                    log.info("speech is working again")
                self._failing = False
