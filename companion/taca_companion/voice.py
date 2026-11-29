"""Voice commands, the companion's part (SPK-4 to SPK-6; PROTOCOL section 6).

On a `listen` event: hold speech, record, transcribe on the local hub, match against what
can run now, and answer with one `voice.heard` command. A cancel drops the recording and
sends nothing. The recording of a confirmed command is kept only while saveClips is on.
"""

import logging
import threading
import time

from .fsutil import read_json_file
from .hub import HubError
from .matcher import candidates, decide
from .recorder import RecorderError

log = logging.getLogger("taca_companion")

# The mod gives up 12 s after it asked (PROTOCOL section 6). Answer within this, counted
# from the moment the listen event arrived, leaving a second for the file poll and delays.
ANSWER_SECONDS = 11.0
# Kept back from the hub's time for writing the command file and the mod's 100 ms poll.
WRITE_RESERVE_SECONDS = 0.5
# With less than this left the hub cannot answer in time, so it is not asked.
MIN_HUB_SECONDS = 0.5


def _str(value):
    return value if isinstance(value, str) else None


class VoiceSession:
    def __init__(self, recorder, hub, writer, speaker, clips, commands_path, clock=time.monotonic):
        self._recorder = recorder
        self._hub = hub
        self._writer = writer
        self._speaker = speaker
        self._clips = clips
        self._commands_path = commands_path
        self._clock = clock
        self._lock = threading.Lock()
        self._voice = False
        self._save_clips = False
        self._can = []
        self._language = None
        self._items = None
        self._items_language = None
        self._voice_language = None
        self._microphone = threading.Lock()
        self._cancel = None
        self._thread = None
        self._pending = None

    def on_state(self, frame):
        settings = frame.get("settings") if isinstance(frame.get("settings"), dict) else {}
        can = frame.get("can")
        with self._lock:
            self._voice = settings.get("voice") is True
            self._save_clips = settings.get("saveClips") is True
            self._can = [c for c in can if isinstance(c, str)] if isinstance(can, list) else []
            self._language = _str(frame.get("language"))

    def on_commands(self, frame):
        items = frame.get("items")
        if isinstance(items, list):
            with self._lock:
                self._items, self._items_language = items, _str(frame.get("language"))
                self._voice_language = _str(frame.get("voiceLanguage"))

    def on_event(self, event):
        """A listen, confirmed or ack event, already de-duplicated by seq. Never waits for a recording."""
        kind = event.get("event")
        if kind == "listen":
            self._on_listen(event.get("on") is True)
        elif kind == "ack":
            self._on_ack(event)
        elif kind == "confirmed":
            self._on_confirmed(_str(event.get("command")))

    def stop(self):
        with self._lock:
            thread = self._thread
            if self._cancel is not None:
                self._cancel.set()
        if thread is not None:
            thread.join(ANSWER_SECONDS)

    def _on_listen(self, on):
        with self._lock:
            busy = self._thread is not None and self._thread.is_alive()
            if not on:
                if busy:
                    self._cancel.set()
                return
            # A cancelled recording may still be waiting for the hub. It will send nothing,
            # so it must not stand in the way of a new one.
            if not self._voice or (busy and not self._cancel.is_set()):
                return
            self._pending = None
            self._cancel = threading.Event()
            self._thread = threading.Thread(target=self._listen, args=(self._cancel, self._clock()), name="voice", daemon=True)
            self._thread.start()

    def _listen(self, cancel, started):
        with self._microphone:  # a recording cancelled a moment ago may still be closing the device
            self._speaker.hold()
            try:
                wav = self._recorder.record(cancel)
            except RecorderError as exc:
                log.warning("voice: %s", exc)
                wav = None
            finally:
                self._speaker.release()
        if cancel.is_set():
            return
        if wav is None:
            self._send(cancel, [("status", "s", "error")])
            return
        with self._lock:
            language = self._language
        items = self._commands(language)
        with self._lock:
            spoken_language = self._voice_language
        try:
            timeout = started + ANSWER_SECONDS - WRITE_RESERVE_SECONDS - self._clock()
            if timeout < MIN_HUB_SECONDS:
                raise HubError("no time left to ask the speech hub")
            heard = self._hub.transcribe(wav, spoken_language, timeout)
        except HubError as exc:
            log.warning("voice: %s", exc)
            self._send(cancel, [("status", "s", "error")])
            return
        with self._lock:
            commands = candidates(items, self._can)
            keep = self._save_clips
        status, ids = decide(heard, commands)
        log.debug("voice: heard %r, %s %s", heard, status, ids)
        args = [("status", "s", status)] + [(key, "s", cid) for key, cid in zip(("first", "second"), ids)]
        labels = {i.get("id"): i["phrases"][0] for i in items
                  if isinstance(i, dict) and isinstance(i.get("phrases"), list) and i["phrases"]}
        # Held while writing, so the ack cannot arrive before the mod's answer is looked for.
        with self._lock:
            req = self._send(cancel, args + [("heard", "s", heard)])
            if req is not None and keep and ids:
                self._pending = {"req": req, "status": status, "ids": ids, "wav": wav, "heard": heard, "labels": labels}

    def _send(self, cancel, args):
        """Write voice.heard unless the recording was cancelled meanwhile. Return its req."""
        if cancel.is_set():
            return None
        try:
            return self._writer.send("voice.heard", args, source="voice")
        except OSError as exc:
            log.warning("voice: the answer could not be written: %s", exc)
            return None

    def _commands(self, language):
        """The latest commands frame items for the state's language, from the pipe or commands.json."""
        with self._lock:
            if self._items is not None and self._items_language == language:
                return self._items
        frame = read_json_file(self._commands_path)
        items = frame.get("items") if isinstance(frame, dict) else None
        if not isinstance(items, list):
            return self._items or []
        self.on_commands(frame)
        return items

    def _on_ack(self, event):
        """An answer the mod refused (it had stopped listening) can never be confirmed."""
        with self._lock:
            pending = self._pending
            if pending is not None and event.get("req") == pending["req"] and event.get("ok") is not True:
                self._pending = None

    def _on_confirmed(self, command):
        """The mod says which command the recording was: it ran, or the player clicked it."""
        with self._lock:
            pending = self._pending
            if pending is None or command not in pending["ids"]:
                return
            self._pending = None
        self._keep(pending, command)

    def _keep(self, pending, command):
        with self._lock:
            if not self._save_clips:
                return
        phrase = pending["labels"].get(command)
        if not phrase:
            return
        try:
            self._clips.save(pending["wav"], command, phrase, pending["heard"])
        except OSError as exc:
            log.warning("voice: the clip could not be saved: %s", exc)
