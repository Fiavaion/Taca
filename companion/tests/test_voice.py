import json
import threading

import pytest

from taca_companion import voice as voice_module
from taca_companion.bridge import Bridge
from taca_companion.hub import HubError
from taca_companion.recorder import RecorderError, to_wav
from taca_companion.speech import Speaker
from taca_companion.voice import VoiceSession
from conftest import FakeBackend, wait_until

WAV = to_wav(b"\x10\x00" * 1600)
ITEMS = [
    {"id": "vehicle.stop", "phrases": ["stop", "stop the tractor", "halt"]},
    {"id": "walk.stop", "phrases": ["stop walking"]},
    {"id": "work.stop", "phrases": ["stop work", "stop working"]},
    {"id": "vehicle.lights", "phrases": ["lights", "the lights"]},
    {"id": "fleet.enter", "phrases": []},
]
CAN = ["vehicle.stop", "walk.stop", "work.stop", "vehicle.lights", "fleet.enter"]


class FakeRecorder:
    def __init__(self, result=WAV, error=None, wait_for_cancel=False):
        self.result, self.error, self.wait_for_cancel = result, error, wait_for_cancel
        self.calls = 0
        self.started = threading.Event()

    def record(self, cancel):
        self.calls += 1
        self.started.set()
        if self.error:
            raise self.error
        if self.wait_for_cancel:
            cancel.wait(5)
            return None
        return self.result


class FakeHub:
    def __init__(self, text="stop", error=None, gate=None):
        self.text, self.error, self.gate = text, error, gate
        self.calls = []

    def transcribe(self, wav, language, timeout):
        self.calls.append((wav, language, timeout))
        if self.gate:
            self.gate.wait(5)
        if self.error:
            raise self.error
        return self.text


class FakeWriter:
    def __init__(self):
        self.sent = []

    def send(self, name, args, source="bridge"):
        self.sent.append((name, dict((k, v) for k, _, v in args), source, [t for _, t, _ in args]))
        return f"r{len(self.sent)}"


class HoldingSpeaker:
    def __init__(self):
        self.log = []

    def hold(self):
        self.log.append("hold")

    def release(self):
        self.log.append("release")


class FakeClips:
    def __init__(self):
        self.saved = []

    def save(self, wav, command, phrase, heard):
        self.saved.append((wav, command, phrase, heard))
        return "clip"


class Rig:
    def __init__(self, tmp_path, clock, recorder=None, hub=None, voice=True, save_clips=False, can=CAN, commands=True):
        self.recorder = recorder or FakeRecorder()
        self.hub = hub or FakeHub()
        self.writer = FakeWriter()
        self.speaker = HoldingSpeaker()
        self.clips = FakeClips()
        self.session = VoiceSession(self.recorder, self.hub, self.writer, self.speaker, self.clips,
                                    tmp_path / "commands.json", clock.now)
        self.state(voice=voice, save_clips=save_clips, can=can)
        if commands:
            self.session.on_commands({"event": "commands", "language": "en", "voiceLanguage": "en", "items": ITEMS})

    def state(self, voice=True, save_clips=False, can=CAN, language="en"):
        self.session.on_state({"event": "state", "language": language, "can": can,
                               "settings": {"voice": voice, "saveClips": save_clips}})

    def listen(self, on=True):
        self.session.on_event({"event": "listen", "seq": 1, "on": on})

    def finish(self):
        thread = self.session._thread
        if thread is not None:
            thread.join(5)
            assert not thread.is_alive()

    def answer(self):
        self.listen()
        self.finish()
        assert len(self.writer.sent) == 1
        name, args, source, types = self.writer.sent[0]
        assert (name, source) == ("voice.heard", "voice")
        assert set(types) == {"s"}
        return args


@pytest.fixture
def rig(tmp_path, clock):
    return lambda **kwargs: Rig(tmp_path, clock, **kwargs)


def test_an_exact_phrase_is_answered_run(rig):
    assert rig(hub=FakeHub(" Stop walking.")).answer() == {"status": "run", "first": "walk.stop", "heard": " Stop walking."}


def test_an_unsure_match_is_answered_choose_with_two(rig):
    assert rig(hub=FakeHub("stop walk")).answer() == {"status": "choose", "first": "walk.stop", "second": "work.stop",
                                                      "heard": "stop walk"}


def test_nothing_close_is_answered_none_with_what_was_heard(rig):
    assert rig(hub=FakeHub("banana")).answer() == {"status": "none", "heard": "banana"}
    assert rig(hub=FakeHub("")).answer() == {"status": "none", "heard": ""}


def test_a_command_not_in_can_is_never_answered(rig):
    r = rig(hub=FakeHub("stop walking"), can=["vehicle.lights"])
    assert r.answer() == {"status": "none", "heard": "stop walking"}


@pytest.mark.parametrize("recorder, hub", [
    (FakeRecorder(error=RecorderError("no microphone")), FakeHub()),
    (FakeRecorder(), FakeHub(error=HubError("down"))),
])
def test_no_microphone_or_no_hub_is_answered_error(rig, recorder, hub):
    assert rig(recorder=recorder, hub=hub).answer() == {"status": "error"}


def test_the_hub_gets_the_language_and_the_time_left_of_the_budget(rig, clock):
    class SlowRecorder(FakeRecorder):
        def record(self, cancel):
            clock.advance(6.0)
            return WAV

    r = rig(recorder=SlowRecorder())
    r.state(language="ga")  # the screens are in Irish; the phrases, and so the hub, are not
    r.session.on_commands({"event": "commands", "language": "ga", "voiceLanguage": "en", "items": ITEMS})
    r.answer()
    _, language, timeout = r.hub.calls[0]
    assert language == "en"
    assert timeout == pytest.approx(voice_module.ANSWER_SECONDS - voice_module.WRITE_RESERVE_SECONDS - 6.0)
    assert 6.0 + timeout < 12.0 - 1.0


def test_with_no_time_left_the_hub_is_not_asked(rig, clock):
    class VerySlowRecorder(FakeRecorder):
        def record(self, cancel):
            clock.advance(10.5)
            return WAV

    r = rig(recorder=VerySlowRecorder())
    assert r.answer() == {"status": "error"}
    assert r.hub.calls == []


def test_voice_setting_off_records_and_sends_nothing(rig):
    r = rig(voice=False)
    r.listen()
    r.finish()
    assert r.recorder.calls == 0 and r.writer.sent == [] and r.speaker.log == []


def test_speech_is_held_while_recording_and_released_after(rig):
    r = rig()
    r.answer()
    assert r.speaker.log == ["hold", "release"]


def test_cancel_drops_the_recording_and_sends_nothing(rig):
    r = rig(recorder=FakeRecorder(wait_for_cancel=True))
    r.listen()
    assert r.recorder.started.wait(2)
    r.listen(on=False)
    r.finish()
    assert r.writer.sent == [] and r.hub.calls == []
    assert r.speaker.log == ["hold", "release"]


def test_listen_again_after_a_cancel_during_the_hub_call_records_again(rig):
    gate = threading.Event()
    hub = FakeHub("lights", gate=gate)
    r = rig(hub=hub)
    r.listen()
    assert wait_until(lambda: hub.calls)
    first = r.session._thread
    r.listen(on=False)
    r.listen()
    assert r.session._thread is not first
    assert wait_until(lambda: len(hub.calls) == 2)
    gate.set()
    first.join(5)
    r.finish()
    assert r.recorder.calls == 2
    assert [(name, args["status"]) for name, args, _, _ in r.writer.sent] == [("voice.heard", "run")]


def test_a_second_listen_while_one_is_recording_is_ignored(rig):
    recorder = FakeRecorder(wait_for_cancel=True)
    r = rig(recorder=recorder)
    r.listen()
    assert recorder.started.wait(2)
    first = r.session._thread
    r.listen()
    assert r.session._thread is first and recorder.calls == 1
    r.listen(on=False)
    r.finish()


def test_cancel_while_the_hub_works_sends_nothing(rig):
    gate = threading.Event()
    r = rig(hub=FakeHub(gate=gate))
    r.listen()
    assert wait_until(lambda: r.hub.calls)
    r.listen(on=False)
    gate.set()
    r.finish()
    assert r.writer.sent == []


def test_a_second_listen_while_recording_starts_no_second_recording(rig):
    r = rig(recorder=FakeRecorder(wait_for_cancel=True))
    r.listen()
    assert r.recorder.started.wait(2)
    r.listen()
    r.listen()
    assert r.recorder.calls == 1
    r.listen(on=False)
    r.finish()


def test_a_listen_event_by_pipe_and_by_file_records_once(tmp_path, clock, speaker):
    r = Rig(tmp_path, clock)
    bridge = Bridge(speaker, r.session, tmp_path, clock.now)
    settings = {"voice": True, "saveClips": False}
    listen = {"event": "listen", "seq": 2, "on": True}
    base = {"event": "state", "protocol": 1, "upMs": 1000, "language": "en", "can": CAN, "settings": settings}
    bridge.on_pipe_line(json.dumps(dict(base, seq=1, recent=[])))
    bridge.on_pipe_line(json.dumps(listen))
    r.finish()
    clock.advance(5)
    (tmp_path / "state.json").write_text(json.dumps(dict(base, seq=2, upMs=1250, recent=[listen])))
    bridge.poll()
    bridge.on_pipe_line(json.dumps(dict(base, seq=2, upMs=1500, recent=[listen])))
    r.finish()
    assert r.recorder.calls == 1 and len(r.writer.sent) == 1


def test_commands_are_read_from_the_file_when_the_pipe_gave_none_or_another_language(rig, tmp_path):
    r = rig(hub=FakeHub("lights"), commands=False)
    (tmp_path / "commands.json").write_text(json.dumps({"event": "commands", "language": "en", "items": ITEMS}))
    assert r.answer()["status"] == "run"
    r = rig(hub=FakeHub("soilse"))
    r.state(language="ga")
    (tmp_path / "commands.json").write_text(json.dumps(
        {"event": "commands", "language": "ga", "items": [{"id": "vehicle.lights", "phrases": ["soilse"]}]}), encoding="utf-8")
    assert r.answer() == {"status": "run", "first": "vehicle.lights", "heard": "soilse"}


def test_no_commands_at_all_gives_none(rig):
    assert rig(hub=FakeHub("lights"), commands=False).answer() == {"status": "none", "heard": "lights"}


def ack(req, ok=True):
    return {"event": "ack", "seq": 9, "req": req, "ok": ok}


def confirmed(command, seq=10):
    return {"event": "confirmed", "seq": seq, "command": command}


def test_a_run_the_mod_confirms_is_kept_as_a_labelled_clip(rig):
    r = rig(hub=FakeHub("The lights."), save_clips=True)
    r.answer()
    r.session.on_event(confirmed("vehicle.lights"))
    r.session.on_event(ack("r1"))
    r.session.on_event(confirmed("vehicle.lights", 11))
    assert r.clips.saved == [(WAV, "vehicle.lights", "lights", "The lights.")]


def test_an_answer_that_was_only_taken_is_not_kept(rig):
    r = rig(hub=FakeHub("lights"), save_clips=True)
    r.answer()
    r.session.on_event(ack("r1"))
    assert r.clips.saved == []


def test_an_answer_the_mod_refused_cannot_be_confirmed_afterwards(rig):
    r = rig(hub=FakeHub("lights"), save_clips=True)
    r.answer()
    r.session.on_event(ack("other", ok=False))
    r.session.on_event(ack("r1", ok=False))
    r.session.on_event(confirmed("vehicle.lights"))
    assert r.clips.saved == []


def test_a_choose_is_kept_under_the_command_the_player_clicked(rig):
    r = rig(hub=FakeHub("stop walk"), save_clips=True)
    r.answer()
    r.session.on_event(ack("r1"))
    r.session.on_event(confirmed("vehicle.lights"))
    assert r.clips.saved == []
    r.session.on_event(confirmed("work.stop", 11))
    r.session.on_event(confirmed("work.stop", 12))
    assert r.clips.saved == [(WAV, "work.stop", "stop work", "stop walk")]


def test_confirmed_for_a_command_that_was_not_sent_keeps_nothing(rig):
    r = rig(hub=FakeHub("lights"), save_clips=True)
    r.answer()
    r.session.on_event(confirmed("vehicle.beacon"))
    assert r.clips.saved == []
    r = rig(hub=FakeHub("zzzz"), save_clips=True)
    assert r.answer()["status"] == "none"
    r.session.on_event(confirmed("vehicle.lights"))
    assert r.clips.saved == []


def test_nothing_is_kept_when_save_clips_is_off(rig):
    r = rig(hub=FakeHub("lights"), save_clips=False)
    r.answer()
    r.state(save_clips=True)
    r.session.on_event(confirmed("vehicle.lights"))
    assert r.clips.saved == []
    r = rig(hub=FakeHub("stop walk"), save_clips=True)
    r.answer()
    r.state(save_clips=False)
    r.session.on_event(confirmed("work.stop"))
    assert r.clips.saved == []


def test_a_new_recording_forgets_the_last_unconfirmed_one(rig):
    r = rig(hub=FakeHub("stop walk"), save_clips=True)
    r.answer()
    r.listen()
    r.finish()
    r.session.on_event(confirmed("walk.stop"))
    assert [c[1] for c in r.clips.saved] == ["walk.stop"]
    r.session.on_event(confirmed("walk.stop", 11))
    assert len(r.clips.saved) == 1


def test_lines_said_while_recording_wait_and_follow_in_order(tmp_path, clock):
    backend = FakeBackend()
    speaker = Speaker(backend)
    speaker.start()
    recorder = FakeRecorder(wait_for_cancel=True)
    try:
        session = VoiceSession(recorder, FakeHub(), FakeWriter(), speaker, FakeClips(), tmp_path / "c.json", clock.now)
        session.on_state({"event": "state", "can": CAN, "settings": {"voice": True}})
        session.on_event({"event": "listen", "seq": 1, "on": True})
        assert recorder.started.wait(2)
        speaker.say("one")
        speaker.say("two")
        speaker.say("urgent", urgent=True)
        assert not wait_until(lambda: backend.calls, 0.3)
        session.on_event({"event": "listen", "seq": 2, "on": False})
        assert wait_until(lambda: len(backend.calls) == 3)
        assert [c[0] for c in backend.calls] == ["urgent", "one", "two"]
    finally:
        session.stop()
        speaker.stop()
