"""What the companion does with the frames the mod sends (PROTOCOL section 4).

Frames arrive from two places: lines on the pipe, and the state.json file. Both end in
handle_frame. Events are handled once, by their seq, whichever way they arrive: `say` goes
to the speaker, `listen`, `confirmed` and `ack` to the voice session.
"""

import json
import logging
import os
import threading
import time

from . import PROTOCOL

log = logging.getLogger("taca_companion")

PRESENT_SECONDS = 6.0
PIPE_QUIET_SECONDS = 1.5
VOICE_EVENTS = ("listen", "confirmed", "ack")


def _is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _is_int(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _same_dir(a, b):
    return os.path.normcase(os.path.normpath(a)) == os.path.normcase(os.path.normpath(b))


class Bridge:
    def __init__(self, speaker, voice, directory, clock=time.monotonic, wall=time.time):
        self._speaker = speaker
        self._voice = voice
        self._dir = str(directory)
        self._state_path = directory / "state.json"
        self._clock = clock
        self._wall = wall
        self._start_mtime = self._mtime()
        self._lock = threading.Lock()
        self._last_file = None
        self._last_pipe_frame = None
        self._last_frame = None
        self._connected = False
        self._blocked = False
        self._last_seq = None
        self._last_up_ms = None
        self._reported_dir = None

    def on_pipe_line(self, line):
        """Handle one line from the pipe. A line that is not a JSON object is logged and skipped."""
        try:
            frame = json.loads(line)
        except ValueError as exc:
            log.warning("bad line on the pipe skipped: %s", exc)
            return
        if not isinstance(frame, dict):
            log.warning("bad line on the pipe skipped: not an object")
            return
        with self._lock:
            self._last_pipe_frame = self._clock()
            self._handle_frame(frame, "pipe")

    def poll(self):
        """Read state.json and notice when the mod has gone. Called every 250 ms."""
        with self._lock:
            self._read_file()
            self._check_present()

    def _read_file(self):
        """Use the file only while the pipe is quiet, so the two never give frames out of order."""
        if self._last_pipe_frame is not None and self._clock() - self._last_pipe_frame < PIPE_QUIET_SECONDS:
            return
        # A file left by an earlier game, or one the mod stopped writing, is not the mod running.
        mtime = self._mtime()
        if mtime is None or mtime == self._start_mtime or self._wall() - mtime / 1e9 > PRESENT_SECONDS:
            return
        try:
            with open(self._state_path, "rb") as handle:
                raw = handle.read()
        except OSError:
            return
        if raw == self._last_file:
            return
        try:
            frame = json.loads(raw)
        except ValueError:
            return  # the mod was part-way through writing; the next poll tries again
        if not isinstance(frame, dict):
            return
        self._last_file = raw
        self._handle_frame(frame, "file")

    def _mtime(self):
        try:
            return os.stat(self._state_path).st_mtime_ns
        except OSError:
            return None

    def _check_present(self):
        if self._connected and self._clock() - self._last_frame > PRESENT_SECONDS:
            self._connected = False
            log.info("the mod has gone away")

    def _handle_frame(self, frame, source):
        self._last_frame = self._clock()
        if not self._connected:
            self._connected = True
            log.info("the mod is connected (%s)", "pipe" if source == "pipe" else "files")
        protocol = frame.get("protocol")
        if _is_int(protocol):
            newer = protocol > PROTOCOL
            if newer and not self._blocked:
                log.warning(
                    "the mod speaks protocol %d, this companion only %d: please update the companion. "
                    "It will say and send nothing until then",
                    protocol,
                    PROTOCOL,
                )
            self._blocked = newer
        if self._blocked:
            return
        event = frame.get("event")
        if event == "state":
            self._on_state(frame)
        elif event == "commands":
            self._voice.on_commands(frame)
        elif event != "hello":
            self._take_event(frame)

    def _on_state(self, frame):
        self._voice.on_state(frame)
        settings = frame.get("settings")
        if isinstance(settings, dict):
            rate, volume = settings.get("ratePct"), settings.get("volumePct")
            self._speaker.set_settings(rate if _is_number(rate) else None, volume if _is_number(volume) else None)
        reported = frame.get("dir")
        if isinstance(reported, str) and reported != self._reported_dir and not _same_dir(reported, self._dir):
            self._reported_dir = reported
            log.warning("the mod reports the bridge folder %s but this companion uses %s", reported, self._dir)
        seq, up_ms = frame.get("seq"), frame.get("upMs")
        if not _is_int(seq):
            return
        went_back = _is_number(up_ms) and self._last_up_ms is not None and up_ms < self._last_up_ms
        if _is_number(up_ms):
            self._last_up_ms = up_ms
        if self._last_seq is None or went_back or seq < self._last_seq:
            self._last_seq = seq  # a start or a restart: whatever is in recent was said before
            return
        recent = frame.get("recent")
        for event in recent if isinstance(recent, list) else []:
            if isinstance(event, dict):
                self._take_event(event)

    def _take_event(self, event):
        seq = event.get("seq")
        # Before the first state frame there is nothing to compare with, so a line on the pipe
        # in that gap is not said: the first state frame fixes the starting point.
        if not _is_int(seq) or self._last_seq is None or seq <= self._last_seq:
            return
        self._last_seq = seq
        kind = event.get("event")
        if kind in VOICE_EVENTS:
            self._voice.on_event(event)
        if kind != "say":
            return
        text = event.get("speak")
        if isinstance(text, str) and text.strip():
            log.debug("say seq %d: %s", seq, text)
            self._speaker.say(text, event.get("urgent") is True)
