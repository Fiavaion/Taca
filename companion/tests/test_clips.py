import datetime
import json

from taca_companion.clips import ClipStore, prompt_type
from taca_companion.recorder import to_wav

# The sample fields of the speech project's dataset bundle, manifest version 4.
SAMPLE_FIELDS = {"id", "prompt_type", "text", "duration_s", "sample_rate", "snr_db", "clipping", "created_at",
                 "source", "baseline_stt"}
NOON = datetime.datetime(2026, 11, 29, 12, 0, 5, tzinfo=datetime.timezone.utc)


def test_a_clip_is_saved_as_a_bundle_sample(tmp_path):
    store = ClipStore(tmp_path / "clips", lambda: NOON)
    wav = to_wav(b"\x00\x10" * 8000)
    first = store.save(wav, "vehicle.lights", "lights", " The lights.")
    second = store.save(to_wav(b"\xff\x7f" * 1600), "tool.lower", "lower the tool", "lower the tools")
    lines = (tmp_path / "clips" / "manifest.jsonl").read_text(encoding="utf-8").splitlines()
    entries = [json.loads(line) for line in lines]
    assert [e["id"] for e in entries] == [first, second]
    assert all(set(e) == SAMPLE_FIELDS for e in entries)
    assert entries[0] == {"id": first, "prompt_type": "word", "text": "lights", "duration_s": 0.5, "sample_rate": 16000,
                          "snr_db": None, "clipping": False, "created_at": "2026-11-29T12:00:05+00:00",
                          "source": "corrected", "baseline_stt": " The lights."}
    assert entries[1]["prompt_type"] == "phrase" and entries[1]["clipping"] is True
    assert first.startswith("taca-vehicle.lights-20261129T120005-")
    assert (tmp_path / "clips" / "audio" / f"{first}.wav").read_bytes() == wav
    assert sorted(p.name for p in (tmp_path / "clips").iterdir()) == ["audio", "manifest.jsonl"]


def test_a_command_id_cannot_steer_the_file_name(tmp_path):
    store = ClipStore(tmp_path / "clips", lambda: NOON)
    clip_id = store.save(to_wav(b"\x00\x00" * 160), "..\\..\\x/y:z", "lights", "lights")
    assert clip_id.startswith("taca-.._.._x_y_z-")
    assert [p.name for p in (tmp_path / "clips" / "audio").iterdir()] == [f"{clip_id}.wav"]
    assert sorted(p.name for p in tmp_path.iterdir()) == ["clips"]


def test_irish_text_is_kept_as_written(tmp_path):
    store = ClipStore(tmp_path, lambda: NOON)
    store.save(to_wav(b"\x00\x00" * 160), "vehicle.speed.up", "níos tapúla", "Níos tapúla.")
    entry = json.loads((tmp_path / "manifest.jsonl").read_text(encoding="utf-8"))
    assert entry["text"] == "níos tapúla"


def test_prompt_type_follows_the_word_count():
    assert [prompt_type(t) for t in ("stop", "stop the tractor", "a b c d", "a b c d e")] == [
        "word", "phrase", "phrase", "sentence"]
