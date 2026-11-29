"""Labelled clips of confirmed voice commands (SPK-6), kept only while the player opts in.

The clips folder takes the sample half of the speech project's dataset bundle, manifest
version 4: audio/<id>.wav plus one SampleEntry per line in manifest.jsonl, with the same
fields and value sets. The bundle's bundle.json header is not written: its speaker profile
holds health and age details, which this program never records. The person importing the
clips adds that header in the speech project. Nothing here leaves this PC.
"""

import datetime
import io
import json
import secrets
import wave

SOURCE = "corrected"  # a real-use recording whose label was confirmed, not a prompted one
CLIPPING_PEAK = 0.95


def prompt_type(text):
    """The bundle's prompt type from the word count, as the speech project slices its own."""
    words = len(text.split())
    return "word" if words <= 1 else "phrase" if words <= 4 else "sentence"


def _peak(frames):
    if not frames:
        return 0
    return max(abs(int.from_bytes(frames[i : i + 2], "little", signed=True)) for i in range(0, len(frames) - 1, 2))


class ClipStore:
    def __init__(self, directory, now=None):
        self._dir = directory
        self._now = now or (lambda: datetime.datetime.now(datetime.timezone.utc))

    def save(self, wav_bytes, command, phrase, heard):
        """Write one clip and its manifest line. Return the clip id."""
        with wave.open(io.BytesIO(wav_bytes)) as wav:
            rate, frames = wav.getframerate(), wav.readframes(wav.getnframes())
        stamp = self._now()
        # The id becomes a file name, so nothing but letters, digits, dot and underscore.
        name = "".join(c if c.isalnum() or c in "._" else "_" for c in command)
        clip_id = f"taca-{name}-{stamp:%Y%m%dT%H%M%S}-{secrets.token_hex(3)}"
        audio = self._dir / "audio"
        audio.mkdir(parents=True, exist_ok=True)
        (audio / f"{clip_id}.wav").write_bytes(wav_bytes)
        entry = {
            "id": clip_id,
            "prompt_type": prompt_type(phrase),
            "text": phrase,
            "duration_s": round(len(frames) / 2 / rate, 3),
            "sample_rate": rate,
            "snr_db": None,
            "clipping": _peak(frames) > CLIPPING_PEAK * 32767,
            "created_at": stamp.isoformat(timespec="seconds"),
            "source": SOURCE,
            "baseline_stt": heard,
        }
        with open(self._dir / "manifest.jsonl", "a", encoding="utf-8") as manifest:
            manifest.write(json.dumps(entry, ensure_ascii=False) + "\n")
        return clip_id
