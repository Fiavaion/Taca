import json
import logging
import os
import time

import pytest

from taca_companion.bridge import Bridge


def say(seq, text="Hello", urgent=False):
    return {"event": "say", "seq": seq, "kind": "toast", "text": text, "speak": text, "urgent": urgent}


def state(seq, up=1000, recent=(), protocol=1, **extra):
    frame = {"event": "state", "protocol": protocol, "upMs": up, "seq": seq, "recent": list(recent)}
    frame.update(extra)
    return frame


@pytest.fixture
def bridge(tmp_path, speaker, voice, clock):
    return Bridge(speaker, voice, tmp_path, clock.now)


def pipe(bridge, frame):
    bridge.on_pipe_line(json.dumps(frame))


def spoken(speaker):
    return [text for text, _ in speaker.said]


def test_first_state_frame_is_the_starting_point_old_speech_not_replayed(bridge, speaker):
    pipe(bridge, state(6, recent=[say(5, "old"), say(6, "older")]))
    assert speaker.said == []
    pipe(bridge, state(7, recent=[say(6, "older"), say(7, "new")]))
    assert spoken(speaker) == ["new"]


def test_event_on_pipe_before_any_state_frame_is_not_spoken(bridge, speaker):
    pipe(bridge, {"event": "hello", "protocol": 1})
    pipe(bridge, say(5, "too early"))
    assert speaker.said == []
    pipe(bridge, state(5, recent=[say(5, "too early")]))
    pipe(bridge, state(5, recent=[say(5, "too early")]))
    assert speaker.said == []
    pipe(bridge, say(6, "live"))
    assert spoken(speaker) == ["live"]


def test_event_by_pipe_then_in_file_is_said_once(bridge, speaker, clock, tmp_path):
    pipe(bridge, state(1))
    pipe(bridge, say(2, "once"))
    clock.advance(5)
    (tmp_path / "state.json").write_text(json.dumps(state(2, recent=[say(2, "once")])))
    bridge.poll()
    assert spoken(speaker) == ["once"]


def test_event_in_file_then_on_pipe_is_said_once(bridge, speaker, tmp_path):
    (tmp_path / "state.json").write_text(json.dumps(state(1)))
    bridge.poll()
    (tmp_path / "state.json").write_text(json.dumps(state(2, recent=[say(2, "once")])))
    bridge.poll()
    pipe(bridge, say(2, "once"))
    assert spoken(speaker) == ["once"]


def test_events_in_order_and_urgent_flag_passed_on(bridge, speaker):
    pipe(bridge, state(1))
    pipe(bridge, state(4, recent=[say(2, "a"), say(3, "b", urgent=True), say(4, "c")]))
    assert speaker.said == [("a", False), ("b", True), ("c", False)]


def test_up_ms_going_backwards_takes_seq_as_handled(bridge, speaker):
    pipe(bridge, state(50, up=9000))
    pipe(bridge, state(3, up=100, recent=[say(2, "old"), say(3, "old")]))
    assert speaker.said == []
    pipe(bridge, state(4, up=350, recent=[say(4, "new")]))
    assert spoken(speaker) == ["new"]


def test_seq_lower_than_last_takes_seq_as_handled(bridge, speaker):
    pipe(bridge, state(50, up=9000))
    pipe(bridge, state(10, up=9250, recent=[say(10, "old")]))
    assert speaker.said == []
    pipe(bridge, state(11, up=9500, recent=[say(11, "new")]))
    assert spoken(speaker) == ["new"]


def test_non_say_events_advance_seq_and_unknown_events_are_ignored(bridge, speaker):
    pipe(bridge, state(1))
    pipe(bridge, {"event": "listen", "seq": 2, "on": True})
    pipe(bridge, {"event": "commands", "items": []})
    pipe(bridge, {"event": "future", "seq": 3})
    pipe(bridge, state(3, recent=[{"event": "ack", "seq": 3, "req": "r1", "ok": True}]))
    assert speaker.said == []


def test_settings_apply_from_state_frames(bridge, speaker):
    pipe(bridge, state(1, settings={"ratePct": 130, "volumePct": 40}))
    pipe(bridge, state(1, settings={"ratePct": "fast", "volumePct": True}))
    assert speaker.settings == [(130, 40), (None, None)]


def test_protocol_too_new_speaks_nothing_and_warns_once(bridge, speaker, caplog):
    caplog.set_level(logging.INFO)
    pipe(bridge, {"event": "hello", "protocol": 2})
    pipe(bridge, state(1, protocol=2))
    pipe(bridge, state(2, protocol=2, recent=[say(2, "no")]))
    pipe(bridge, say(3, "no"))
    assert speaker.said == []
    assert speaker.settings == []
    warnings = [r for r in caplog.records if r.levelno == logging.WARNING]
    assert len(warnings) == 1 and "update" in warnings[0].getMessage()


def test_speaks_again_when_the_mod_protocol_is_no_longer_newer(bridge, speaker):
    pipe(bridge, state(1, protocol=2))
    pipe(bridge, state(2, protocol=1))
    pipe(bridge, state(3, protocol=1, recent=[say(3, "yes")]))
    assert spoken(speaker) == ["yes"]


def test_bad_pipe_lines_are_skipped(bridge, speaker, caplog):
    bridge.on_pipe_line("{not json")
    bridge.on_pipe_line("[1,2]")
    pipe(bridge, state(1))
    pipe(bridge, state(2, recent=[say(2, "fine")]))
    assert spoken(speaker) == ["fine"]
    assert len([r for r in caplog.records if r.levelno == logging.WARNING]) == 2


def test_state_file_parse_error_is_retried_on_next_poll(bridge, speaker, tmp_path):
    path = tmp_path / "state.json"
    path.write_text(json.dumps(state(1)))
    bridge.poll()
    full = json.dumps(state(2, recent=[say(2, "later")]))
    path.write_text(full[:30])
    bridge.poll()
    assert speaker.said == []
    path.write_text(full)
    bridge.poll()
    assert spoken(speaker) == ["later"]


def test_missing_state_file_is_fine(bridge, speaker):
    bridge.poll()
    assert speaker.said == []


def test_works_from_files_alone(bridge, speaker, tmp_path):
    path = tmp_path / "state.json"
    for seq, text in ((1, None), (2, "one"), (3, "two")):
        recent = [say(2, "one")] if seq == 2 else [say(2, "one"), say(3, "two")] if seq == 3 else []
        path.write_text(json.dumps(state(seq, up=seq * 250, recent=recent)))
        bridge.poll()
    assert spoken(speaker) == ["one", "two"]


def test_file_is_ignored_while_the_pipe_is_active(bridge, speaker, clock, tmp_path):
    pipe(bridge, state(1, up=1000))
    (tmp_path / "state.json").write_text(json.dumps(state(1, up=500)))
    clock.advance(0.2)
    bridge.poll()
    (tmp_path / "state.json").write_text(json.dumps(state(1, up=750, recent=[say(1, "x")])))
    bridge.poll()
    pipe(bridge, state(2, up=1250, recent=[say(2, "live")]))
    assert spoken(speaker) == ["live"]


def test_mod_going_away_and_returning_logs_it(bridge, speaker, clock, caplog):
    caplog.set_level(logging.INFO)
    pipe(bridge, state(1))
    clock.advance(7)
    bridge.poll()
    pipe(bridge, state(1))
    messages = [r.getMessage() for r in caplog.records]
    assert sum("connected" in m for m in messages) == 2
    assert sum("gone away" in m for m in messages) == 1


def test_a_long_stall_of_the_game_does_not_lose_or_replay_events(bridge, speaker, clock):
    pipe(bridge, state(3, up=1000, recent=[say(3, "before")]))
    clock.advance(8)  # the game's main thread was busy, for example saving
    bridge.poll()
    pipe(bridge, say(4, "first after the stall"))
    pipe(bridge, state(5, up=9000, recent=[say(3, "before"), say(4, "first after the stall"), say(5, "next")]))
    assert spoken(speaker) == ["first after the stall", "next"]


def test_the_mod_restarting_after_going_away_starts_afresh(bridge, speaker, clock):
    pipe(bridge, state(30, up=90000))
    clock.advance(20)
    bridge.poll()
    pipe(bridge, state(5, up=1000, recent=[say(4, "old"), say(5, "old")]))
    assert speaker.said == []


def test_bridge_folder_reported_by_mod_is_logged_when_different(bridge, speaker, tmp_path, caplog):
    pipe(bridge, state(1, dir=str(tmp_path) + "/"))
    assert not [r for r in caplog.records if "bridge folder" in r.getMessage()]
    pipe(bridge, state(2, dir="C:/Users/x/Other/bridge/"))
    pipe(bridge, state(3, dir="C:/Users/x/Other/bridge/"))
    assert len([r for r in caplog.records if "bridge folder" in r.getMessage()]) == 1


def test_spoken_text_is_not_logged_at_info(bridge, speaker, caplog):
    caplog.set_level(logging.INFO)
    pipe(bridge, state(1))
    pipe(bridge, state(2, recent=[say(2, "secret words")]))
    assert "secret words" not in caplog.text


def test_a_state_file_left_from_an_earlier_game_is_ignored(tmp_path, speaker, voice, clock, caplog):
    caplog.set_level(logging.INFO)
    path = tmp_path / "state.json"
    path.write_text(json.dumps(state(1)))
    bridge = Bridge(speaker, voice, tmp_path, clock.now)
    bridge.poll()
    assert "connected" not in caplog.text and voice.states == []
    path.write_text(json.dumps(state(2, recent=[say(2, "old")])))
    old = time.time() - 60
    os.utime(path, (old, old))
    bridge.poll()
    assert "connected" not in caplog.text and voice.states == [] and speaker.said == []
    path.write_text(json.dumps(state(3, recent=[say(3, "now")])))
    bridge.poll()
    assert "connected" in caplog.text
    path.write_text(json.dumps(state(4, recent=[say(4, "live")])))
    bridge.poll()
    assert spoken(speaker) == ["live"]


def test_voice_events_state_and_commands_reach_the_voice_session(bridge, voice, speaker):
    pipe(bridge, state(1, settings={"voice": True}))
    pipe(bridge, {"event": "commands", "language": "en", "items": []})
    pipe(bridge, {"event": "listen", "seq": 2, "on": True})
    pipe(bridge, state(4, recent=[{"event": "listen", "seq": 2, "on": True}, {"event": "ack", "seq": 3, "req": "r1", "ok": True},
                                  {"event": "confirmed", "seq": 4, "command": "a.b"}]))
    pipe(bridge, {"event": "listen", "seq": 4, "on": False})
    assert [e["seq"] for e in voice.events] == [2, 3, 4]
    assert len(voice.commands) == 1 and len(voice.states) == 2
    assert speaker.said == []
