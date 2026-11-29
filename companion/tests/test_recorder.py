import array
import io
import math
import sys
import threading
import wave

import pytest

from taca_companion import recorder
from taca_companion.recorder import CHUNK_BYTES, MAX_SECONDS, RATE, Endpointer, collect, rms, to_wav

SAMPLES = CHUNK_BYTES // 2


def tone(amplitude):
    samples = array.array("h", (int(amplitude * math.sin(2 * math.pi * 300 * i / RATE)) for i in range(SAMPLES)))
    if sys.byteorder != "little":
        samples.byteswap()
    return samples.tobytes()


QUIET, SPEECH = tone(40), tone(6000)


def chunks_for(seconds):
    return int(round(seconds * 1000 / recorder.CHUNK_MS))


def feed_until_done(sequence):
    endpointer = Endpointer()
    for count, chunk in enumerate(sequence, 1):
        if endpointer.feed(chunk):
            return count * recorder.CHUNK_MS / 1000
    return None


def test_rms_of_silence_and_a_tone():
    assert rms(b"") == 0.0
    assert rms(bytes(CHUNK_BYTES)) == 0.0
    assert 4000 < rms(SPEECH) < 4500


def test_ends_after_speech_and_then_trailing_quiet():
    sequence = [QUIET] * chunks_for(0.5) + [SPEECH] * chunks_for(1.0) + [QUIET] * chunks_for(3)
    ended = feed_until_done(sequence)
    assert ended == pytest.approx(0.5 + 1.0 + recorder.TRAILING_SILENCE_SECONDS)


def test_a_short_pause_inside_a_command_does_not_end_it():
    pause = recorder.TRAILING_SILENCE_SECONDS / 2
    sequence = [SPEECH] * chunks_for(0.4) + [QUIET] * chunks_for(pause) + [SPEECH] * chunks_for(0.4) + [QUIET] * 100
    assert feed_until_done(sequence) == pytest.approx(0.8 + pause + recorder.TRAILING_SILENCE_SECONDS)


def test_a_click_is_not_speech_and_silence_runs_to_the_cap():
    sequence = [QUIET] * 5 + [SPEECH] + [QUIET] * 200
    assert feed_until_done(sequence) == pytest.approx(MAX_SECONDS)


def test_continuous_speech_stops_at_the_cap():
    assert feed_until_done([SPEECH] * 200) == pytest.approx(MAX_SECONDS)


def test_a_dead_line_never_counts_as_speech():
    assert feed_until_done([bytes(CHUNK_BYTES)] * 3 + [tone(100)] * 200) == pytest.approx(MAX_SECONDS)


def test_collect_returns_a_16_khz_mono_16_bit_wav_of_what_was_read():
    sequence = [SPEECH] * chunks_for(0.3) + [QUIET] * 100
    data = collect(iter(sequence), threading.Event())
    with wave.open(io.BytesIO(data)) as wav:
        assert (wav.getnchannels(), wav.getsampwidth(), wav.getframerate()) == (1, 2, RATE)
        frames = wav.getnframes()
    assert frames == SAMPLES * (chunks_for(0.3) + chunks_for(recorder.TRAILING_SILENCE_SECONDS))


def test_collect_cancelled_part_way_returns_none_at_once():
    cancel = threading.Event()
    read = []

    def chunks():
        for i in range(1000):
            read.append(i)
            if i == 3:
                cancel.set()
            yield SPEECH

    assert collect(chunks(), cancel) is None
    assert len(read) == 4


def test_to_wav_round_trip():
    with wave.open(io.BytesIO(to_wav(SPEECH))) as wav:
        assert wav.readframes(SAMPLES) == SPEECH


def test_no_microphone_raises_recorder_error(monkeypatch):
    if sys.platform != "win32":
        with pytest.raises(recorder.RecorderError):
            recorder.WinmmRecorder().record(threading.Event())
        return

    class NoDevices:
        def waveInGetNumDevs(self):
            return 0

    monkeypatch.setattr(recorder, "_load_winmm", NoDevices)
    with pytest.raises(recorder.RecorderError, match="no microphone"):
        recorder.WinmmRecorder().record(threading.Event())


def test_a_device_that_stops_sending_sound_ends_the_recording_as_a_failure(monkeypatch):
    now = [0.0]

    class Clock:
        @staticmethod
        def monotonic():
            return now[0]

        @staticmethod
        def sleep(seconds):
            now[0] += seconds

    class Header:
        dwFlags = 0

    monkeypatch.setattr(recorder, "time", Clock)
    chunks = recorder.WinmmRecorder._chunks(None, None, [None], [Header()], 0, threading.Event())
    with pytest.raises(recorder.RecorderError):
        next(chunks)
    assert recorder.MAX_SECONDS < now[0] < recorder.MAX_SECONDS + 3


def test_real_microphone_records_and_cancels():
    stop_soon = threading.Event()
    threading.Timer(0.4, stop_soon.set).start()
    try:
        result = recorder.WinmmRecorder().record(stop_soon)
    except recorder.RecorderError as exc:
        pytest.skip(str(exc))
    assert result is None  # the room's sound is dropped, never kept
