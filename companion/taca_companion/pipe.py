"""The named-pipe server (PROTOCOL section 2), written with ctypes.

The mod connects as a write-only client, so the pipe is inbound and in byte mode. Every
blocking call is overlapped and waits in short slices, so stop() never hangs on a client
that is silent or absent.

The mod's write waits until the companion reads, on the game's main thread. So the reader
thread only reads, cuts lines and puts them on an unbounded queue: no lock, no logging, no
parsing. A second thread takes them from the queue and hands them on, so a slow or stuck
handler can never stop the pipe being drained.
"""

import ctypes
import logging
import queue
import threading
from ctypes import wintypes

from .framing import LineSplitter

log = logging.getLogger("taca_companion")

PIPE_ACCESS_INBOUND = 0x00000001
FILE_FLAG_OVERLAPPED = 0x40000000
PIPE_REJECT_REMOTE_CLIENTS = 0x00000008
INVALID_HANDLE_VALUE = ctypes.c_void_p(-1).value
ERROR_IO_PENDING = 997
ERROR_PIPE_CONNECTED = 535
WAIT_OBJECT_0 = 0
WAIT_SLICE_MS = 200
CANCEL_WAIT_MS = 1000
BUFFER_BYTES = 65536
JOIN_SECONDS = 3.0


class _Overlapped(ctypes.Structure):
    _fields_ = [
        ("Internal", ctypes.c_size_t),
        ("InternalHigh", ctypes.c_size_t),
        ("Offset", wintypes.DWORD),
        ("OffsetHigh", wintypes.DWORD),
        ("hEvent", wintypes.HANDLE),
    ]


def _load_kernel32():
    k = ctypes.WinDLL("kernel32", use_last_error=True)
    h, d, b, p = wintypes.HANDLE, wintypes.DWORD, wintypes.BOOL, ctypes.c_void_p
    k.CreateNamedPipeW.argtypes = [wintypes.LPCWSTR, d, d, d, d, d, d, p]
    k.CreateNamedPipeW.restype = h
    k.ConnectNamedPipe.argtypes = [h, p]
    k.ConnectNamedPipe.restype = b
    k.DisconnectNamedPipe.argtypes = [h]
    k.DisconnectNamedPipe.restype = b
    k.ReadFile.argtypes = [h, p, d, ctypes.POINTER(d), p]
    k.ReadFile.restype = b
    k.GetOverlappedResult.argtypes = [h, p, ctypes.POINTER(d), b]
    k.GetOverlappedResult.restype = b
    k.CancelIoEx.argtypes = [h, p]
    k.CancelIoEx.restype = b
    k.CreateEventW.argtypes = [p, b, b, wintypes.LPCWSTR]
    k.CreateEventW.restype = h
    k.ResetEvent.argtypes = [h]
    k.ResetEvent.restype = b
    k.WaitForSingleObject.argtypes = [h, d]
    k.WaitForSingleObject.restype = d
    k.CloseHandle.argtypes = [h]
    k.CloseHandle.restype = b
    return k


class PipeServer:
    """Hosts one pipe and passes each received line to on_line, one client after another."""

    def __init__(self, name, on_line):
        self._name = name
        self._on_line = on_line
        self._k = _load_kernel32()
        self._stop = threading.Event()
        self._lines = queue.SimpleQueue()
        self._thread = threading.Thread(target=self._run, name="pipe", daemon=True)
        self._worker = threading.Thread(target=self._deliver, name="pipe-lines", daemon=True)
        self._pipe = None
        self._event = None
        self._buffer = ctypes.create_string_buffer(BUFFER_BYTES)

    def start(self):
        """Create the pipe and start serving. Return False when the pipe cannot be created."""
        k = self._k
        pipe = k.CreateNamedPipeW(
            self._name,
            PIPE_ACCESS_INBOUND | FILE_FLAG_OVERLAPPED,
            PIPE_REJECT_REMOTE_CLIENTS,  # byte type, byte read mode, blocking
            1,
            0,
            BUFFER_BYTES,
            0,
            None,
        )
        if pipe is None or pipe == INVALID_HANDLE_VALUE:
            log.warning("pipe %s could not be created (error %d); using files only", self._name, ctypes.get_last_error())
            return False
        self._pipe = pipe
        self._event = k.CreateEventW(None, True, False, None)
        self._worker.start()
        self._thread.start()
        return True

    def stop(self):
        self._stop.set()
        if self._pipe is None:
            return
        self._thread.join()
        self._lines.put(None)
        self._worker.join(JOIN_SECONDS)
        self._k.CloseHandle(self._event)
        self._k.CloseHandle(self._pipe)

    def _deliver(self):
        """Hand each queued line to on_line, until stop() queues None."""
        while (line := self._lines.get()) is not None:
            try:
                self._on_line(line)
            except Exception as exc:  # one bad line must not stop the others
                log.warning("bad line skipped: %s", exc)

    def _overlapped(self):
        self._k.ResetEvent(self._event)
        ov = _Overlapped()
        ov.hEvent = self._event
        return ov

    def _await(self, ov):
        """Wait for an overlapped call to finish. Return False if stop() cancelled it."""
        k = self._k
        while k.WaitForSingleObject(self._event, WAIT_SLICE_MS) != WAIT_OBJECT_0:
            if self._stop.is_set():
                k.CancelIoEx(self._pipe, ctypes.byref(ov))
                k.WaitForSingleObject(self._event, CANCEL_WAIT_MS)
                return False
        return True

    def _connect(self):
        """Wait for a client. Return True when one is connected."""
        k = self._k
        ov = self._overlapped()
        if k.ConnectNamedPipe(self._pipe, ctypes.byref(ov)):
            return True
        error = ctypes.get_last_error()
        if error == ERROR_PIPE_CONNECTED:
            return True
        if error != ERROR_IO_PENDING:
            log.warning("pipe connect failed (error %d)", error)
            self._stop.wait(1.0)
            return False
        return self._await(ov)

    def _read(self):
        """Return the next bytes, b"" when the client has gone, or None when stopping."""
        k = self._k
        ov = self._overlapped()
        count = wintypes.DWORD(0)
        ok = k.ReadFile(self._pipe, self._buffer, BUFFER_BYTES, None, ctypes.byref(ov))
        if not ok:
            if ctypes.get_last_error() != ERROR_IO_PENDING:
                return b""
            if not self._await(ov):
                return None
        if not k.GetOverlappedResult(self._pipe, ctypes.byref(ov), ctypes.byref(count), False):
            return b""
        return self._buffer.raw[: count.value]

    def _serve(self):
        splitter = LineSplitter()
        while not self._stop.is_set():
            data = self._read()
            if not data:
                return
            for line in splitter.feed(data):
                self._lines.put(line)

    def _run(self):
        while not self._stop.is_set():
            if self._connect():
                self._serve()
                self._k.DisconnectNamedPipe(self._pipe)
