"""Write one command for the mod and wait for its answer (PROTOCOL section 5)."""

import math
import secrets
import time
import xml.etree.ElementTree as ET

from .fsutil import atomic_write, read_json_file

SLOT_SECONDS = 2.0
ACK_SECONDS = 2.0
POLL_SECONDS = 0.1


def parse_arg(text):
    """Turn "key=value" into (key, type, value): true/false are b, a finite number is n, the rest s."""
    key, sep, value = text.partition("=")
    if not sep or not key:
        raise ValueError(f"argument {text!r} is not key=value")
    if value in ("true", "false"):
        return key, "b", value
    try:
        if math.isfinite(float(value)):
            return key, "n", value
    except ValueError:
        pass
    return key, "s", value


def build_command_xml(command_id, req, name, args, source="bridge"):
    """The command file text. args is a list of (key, type, value); source is bridge or voice."""
    root = ET.Element("command", {"id": command_id, "req": req, "name": name, "source": source})
    for key, kind, value in args:
        ET.SubElement(root, "arg", {"key": key, "type": kind, "value": value})
    return ET.tostring(root, encoding="unicode")


class CommandWriter:
    def __init__(self, directory, clock=time.monotonic, sleep=time.sleep):
        self._path = directory / "command.xml"
        self._clock = clock
        self._sleep = sleep
        self._last_write = None

    def send(self, name, args, source="bridge"):
        """Write the command and return its req. Waits until the last file is gone or 2 s old."""
        self._wait_for_slot()
        req = "r" + secrets.token_hex(3)
        xml = build_command_xml("k" + secrets.token_hex(3), req, name, args, source)
        atomic_write(self._path, xml.encode("utf-8"), self._clock, self._sleep)
        self._last_write = self._clock()
        return req

    def _wait_for_slot(self):
        deadline = (self._last_write if self._last_write is not None else self._clock()) + SLOT_SECONDS
        while self._path.exists() and self._clock() < deadline:
            self._sleep(0.05)


def wait_for_ack(state_path, req, clock=time.monotonic, sleep=time.sleep):
    """Look in state.json's recent events for the ack of req. Return it, or None after 2 s."""
    deadline = clock() + ACK_SECONDS
    while True:
        frame = read_json_file(state_path)
        recent = frame.get("recent") if isinstance(frame, dict) else None
        for event in recent if isinstance(recent, list) else []:
            if isinstance(event, dict) and event.get("event") == "ack" and event.get("req") == req:
                return event
        if clock() >= deadline:
            return None
        sleep(POLL_SECONDS)
