"""A background thread that calls one function at a fixed interval and survives its errors."""

import logging
import threading

log = logging.getLogger("taca_companion")

JOIN_SECONDS = 3.0


class Periodic:
    def __init__(self, fn, interval, name):
        self._fn = fn
        self._interval = interval
        self._name = name
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._run, name=name, daemon=True)

    def start(self):
        self._thread.start()

    def stop(self):
        self._stop.set()
        self._thread.join(JOIN_SECONDS)

    def _run(self):
        failing = False
        while not self._stop.wait(self._interval):
            try:
                self._fn()
                failing = False
            except Exception as exc:  # the loop must keep running whatever one pass does
                if not failing:
                    log.warning("%s: %s", self._name, exc)
                failing = True
