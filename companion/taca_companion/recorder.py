"""The microphone (SPK-4): record one spoken command as 16 kHz mono 16-bit WAV.

A recording ends when the speaker stops (speech seen, then a stretch of quiet), after
MAX_SECONDS, or at once when cancelled. The capture itself is Windows winmm (waveIn*)
through ctypes, kept thin in WinmmRecorder; the rest is plain Python.
"""

import array
import ctypes
import io
import sys
import time
import wave
from ctypes import wintypes

RATE = 16000
CHUNK_MS = 50
CHUNK_BYTES = RATE * CHUNK_MS // 1000 * 2
MAX_SECONDS = 6.0
MAX_SAMPLES = int(MAX_SECONDS * RATE)
# A chunk is speech when its loudness (RMS on the 16-bit scale) reaches this: about -36 dBFS,
# well above a quiet room through a headset, well below speech at a normal distance.
SPEECH_RMS = 500
# Speech must last this long, so a mouse click is not taken for the start of a command.
SPEECH_MIN_SAMPLES = RATE // 10
# Pauses inside a short command are shorter than this; once speech has been heard, this
# much quiet ends the recording.
TRAILING_SILENCE_SECONDS = 1.0
TRAILING_SILENCE_SAMPLES = int(TRAILING_SILENCE_SECONDS * RATE)
# A device that hands over no sound for this long has stalled (unplugged, or taken by
# another program): the recording ends as a failure instead of holding speech for ever.
STALL_SECONDS = MAX_SECONDS + 2.0


class RecorderError(Exception):
    """There is no microphone, or it could not be opened."""


def rms(chunk):
    samples = array.array("h", chunk[: len(chunk) // 2 * 2])
    if sys.byteorder != "little":
        samples.byteswap()
    if not samples:
        return 0.0
    return (sum(s * s for s in samples) / len(samples)) ** 0.5


class Endpointer:
    """Decides, one chunk at a time, when a recording is complete."""

    def __init__(self):
        self._samples = 0
        self._speech = 0
        self._quiet = 0
        self._heard = False

    def feed(self, chunk):
        """Take one chunk of 16-bit PCM. Return True when the recording should end."""
        count = len(chunk) // 2
        self._samples += count
        if rms(chunk) >= SPEECH_RMS:
            self._speech += count
            self._quiet = 0
            self._heard = self._heard or self._speech >= SPEECH_MIN_SAMPLES
        else:
            self._speech = 0
            self._quiet += count
        return self._samples >= MAX_SAMPLES or (self._heard and self._quiet >= TRAILING_SILENCE_SAMPLES)


def to_wav(pcm):
    out = io.BytesIO()
    with wave.open(out, "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(RATE)
        wav.writeframes(pcm)
    return out.getvalue()


def collect(chunks, cancel):
    """Read chunks until the endpointer ends the recording. Return WAV bytes, or None when cancelled."""
    endpointer = Endpointer()
    pcm = bytearray()
    for chunk in chunks:
        if cancel.is_set():
            return None
        pcm += chunk
        if endpointer.feed(chunk):
            break
    return None if cancel.is_set() else to_wav(bytes(pcm))


# winmm, mmsystem.h. Verified against the Windows SDK documentation for waveInOpen,
# waveInPrepareHeader, waveInAddBuffer, waveInStart, waveInReset, waveInUnprepareHeader,
# waveInClose and waveInGetNumDevs; CALLBACK_NULL with WHDR_DONE polling is documented there.
WAVE_MAPPER = 0xFFFFFFFF
WAVE_FORMAT_PCM = 1
CALLBACK_NULL = 0
WHDR_DONE = 0x00000001
BUFFERS = 4
POLL_SECONDS = 0.01


class _WaveFormatEx(ctypes.Structure):
    _fields_ = [
        ("wFormatTag", wintypes.WORD),
        ("nChannels", wintypes.WORD),
        ("nSamplesPerSec", wintypes.DWORD),
        ("nAvgBytesPerSec", wintypes.DWORD),
        ("nBlockAlign", wintypes.WORD),
        ("wBitsPerSample", wintypes.WORD),
        ("cbSize", wintypes.WORD),
    ]


class _WaveHdr(ctypes.Structure):
    _fields_ = [
        ("lpData", ctypes.c_void_p),
        ("dwBufferLength", wintypes.DWORD),
        ("dwBytesRecorded", wintypes.DWORD),
        ("dwUser", ctypes.c_size_t),
        ("dwFlags", wintypes.DWORD),
        ("dwLoops", wintypes.DWORD),
        ("lpNext", ctypes.c_void_p),
        ("reserved", ctypes.c_size_t),
    ]


def _load_winmm():
    w = ctypes.WinDLL("winmm")
    h, u, p = wintypes.HANDLE, wintypes.UINT, ctypes.c_void_p
    w.waveInGetNumDevs.argtypes = []
    w.waveInGetNumDevs.restype = u
    w.waveInOpen.argtypes = [ctypes.POINTER(h), u, p, ctypes.c_size_t, ctypes.c_size_t, wintypes.DWORD]
    for function in (w.waveInPrepareHeader, w.waveInUnprepareHeader, w.waveInAddBuffer):
        function.argtypes = [h, p, u]
    for function in (w.waveInStart, w.waveInReset, w.waveInClose):
        function.argtypes = [h]
    for function in (w.waveInOpen, w.waveInPrepareHeader, w.waveInUnprepareHeader, w.waveInAddBuffer,
                     w.waveInStart, w.waveInReset, w.waveInClose):
        function.restype = u
    return w


class WinmmRecorder:
    """The default input device, opened for each recording and closed after it."""

    def record(self, cancel):
        """Return WAV bytes, or None when cancelled. Raise RecorderError when there is no microphone."""
        if sys.platform != "win32":
            raise RecorderError("recording needs Windows")
        winmm = _load_winmm()
        if winmm.waveInGetNumDevs() == 0:
            raise RecorderError("no microphone")
        fmt = _WaveFormatEx(WAVE_FORMAT_PCM, 1, RATE, RATE * 2, 2, 16, 0)
        handle = wintypes.HANDLE()
        error = winmm.waveInOpen(ctypes.byref(handle), WAVE_MAPPER, ctypes.byref(fmt), 0, 0, CALLBACK_NULL)
        if error:
            raise RecorderError(f"the microphone could not be opened (error {error})")
        buffers = [ctypes.create_string_buffer(CHUNK_BYTES) for _ in range(BUFFERS)]
        headers = [_WaveHdr(ctypes.cast(b, ctypes.c_void_p), CHUNK_BYTES) for b in buffers]
        size = ctypes.sizeof(_WaveHdr)
        try:
            for header in headers:
                winmm.waveInPrepareHeader(handle, ctypes.byref(header), size)
                winmm.waveInAddBuffer(handle, ctypes.byref(header), size)
            if winmm.waveInStart(handle):
                raise RecorderError("the microphone could not start")
            return collect(self._chunks(winmm, handle, buffers, headers, size, cancel), cancel)
        finally:
            winmm.waveInReset(handle)
            for header in headers:
                winmm.waveInUnprepareHeader(handle, ctypes.byref(header), size)
            winmm.waveInClose(handle)

    @staticmethod
    def _chunks(winmm, handle, buffers, headers, size, cancel):
        """Each filled buffer in turn, handed back to the device once read."""
        index = 0
        deadline = time.monotonic() + STALL_SECONDS
        while not cancel.is_set():
            header = headers[index]
            if not header.dwFlags & WHDR_DONE:
                if time.monotonic() > deadline:
                    raise RecorderError("the microphone stopped sending sound")
                time.sleep(POLL_SECONDS)
                continue
            chunk = buffers[index].raw[: header.dwBytesRecorded]
            header.dwFlags &= ~WHDR_DONE
            winmm.waveInAddBuffer(handle, ctypes.byref(header), size)
            index = (index + 1) % BUFFERS
            yield chunk
