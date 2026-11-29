"""The heartbeat file that tells the mod a companion is running (PROTOCOL section 3)."""

import logging
import secrets
import time

from . import PROTOCOL, SESSION_NAME, __version__
from .fsutil import atomic_write
from .periodic import Periodic

log = logging.getLogger("taca_companion")

HEARTBEAT_SECONDS = 1.0


class Session:
    def __init__(self, directory, interval=HEARTBEAT_SECONDS, clock=time.monotonic, sleep=time.sleep):
        self.path = directory / "session.xml"
        self.id = secrets.token_hex(4)
        self._beat = 0
        self._clock = clock
        self._sleep = sleep
        self._periodic = Periodic(self.write, interval, "heartbeat")

    def write(self):
        beat = self._beat
        self._beat += 1
        xml = (
            f'<session id="{self.id}" beat="{beat}" protocol="{PROTOCOL}"'
            f' name="{SESSION_NAME}" version="{__version__}"/>'
        )
        atomic_write(self.path, xml.encode("utf-8"), self._clock, self._sleep)

    def start(self):
        self.write()
        self._periodic.start()

    def stop(self):
        self._periodic.stop()
        try:
            self.path.unlink()
        except FileNotFoundError:
            pass
        except OSError as exc:
            log.warning("could not delete %s: %s", self.path, exc)
