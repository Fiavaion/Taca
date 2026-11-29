import json
import xml.etree.ElementTree as ET

import pytest

from taca_companion.commands import CommandWriter, build_command_xml, parse_arg, wait_for_ack


def test_parse_arg_types():
    assert parse_arg("on=true") == ("on", "b", "true")
    assert parse_arg("on=false") == ("on", "b", "false")
    assert parse_arg("level=12") == ("level", "n", "12")
    assert parse_arg("level=-1.5") == ("level", "n", "-1.5")
    assert parse_arg("name=Fendt 942") == ("name", "s", "Fendt 942")
    assert parse_arg("x=nan") == ("x", "s", "nan")
    assert parse_arg("x=True") == ("x", "s", "True")
    assert parse_arg("x=") == ("x", "s", "")
    assert parse_arg("a=b=c") == ("a", "s", "b=c")


@pytest.mark.parametrize("bad", ["novalue", "=x"])
def test_parse_arg_rejects_missing_key_or_equals(bad):
    with pytest.raises(ValueError):
        parse_arg(bad)


def test_command_xml_shape_and_escaping_round_trip():
    nasty = 'a & b < c > d "q" \'s\' \né'
    text = build_command_xml("k1", "r1", "vehicle.lights", [("on", "b", "true"), ("note", "s", nasty), ("n", "n", "3")])
    assert text.startswith('<command id="k1" req="r1" name="vehicle.lights" source="bridge">')
    root = ET.fromstring(text)
    assert root.attrib == {"id": "k1", "req": "r1", "name": "vehicle.lights", "source": "bridge"}
    args = [(a.get("key"), a.get("type"), a.get("value")) for a in root.findall("arg")]
    assert args == [("on", "b", "true"), ("note", "s", nasty), ("n", "n", "3")]
    assert "\n" not in text


def test_a_voice_command_is_marked_with_its_source(tmp_path, clock):
    assert ET.fromstring(build_command_xml("k", "r", "voice.heard", [], "voice")).get("source") == "voice"
    CommandWriter(tmp_path, clock.now, clock.sleep).send("voice.heard", [("status", "s", "none")], source="voice")
    assert ET.parse(tmp_path / "command.xml").getroot().get("source") == "voice"


def test_no_args_gives_an_empty_command():
    assert ET.fromstring(build_command_xml("k", "r", "game.board", [])).findall("arg") == []


def test_first_command_is_written_at_once_with_a_new_id_and_req(tmp_path, clock):
    writer = CommandWriter(tmp_path, clock.now, clock.sleep)
    start = clock.now()
    req = writer.send("game.board", [])
    root = ET.parse(tmp_path / "command.xml").getroot()
    assert root.get("req") == req and root.get("name") == "game.board"
    assert clock.now() == start
    assert [p.name for p in tmp_path.iterdir()] == ["command.xml"]


def test_next_command_waits_until_the_file_is_gone(tmp_path, clock):
    writer = CommandWriter(tmp_path, clock.now, clock.sleep)
    writer.send("a.b", [])
    start = clock.now()
    path = tmp_path / "command.xml"
    real_sleep = clock.sleep
    ticks = []

    def sleep_and_mod_reads(seconds):
        real_sleep(seconds)
        ticks.append(1)
        if len(ticks) == 3:
            path.unlink()

    writer._sleep = sleep_and_mod_reads
    writer.send("c.d", [])
    assert clock.now() - start < 0.5
    assert ET.parse(path).getroot().get("name") == "c.d"


def test_next_command_overwrites_after_two_seconds(tmp_path, clock):
    writer = CommandWriter(tmp_path, clock.now, clock.sleep)
    writer.send("a.b", [])
    start = clock.now()
    writer.send("c.d", [])
    assert 2.0 <= clock.now() - start < 2.2
    assert ET.parse(tmp_path / "command.xml").getroot().get("name") == "c.d"


def test_a_leftover_file_from_before_waits_two_seconds_at_most(tmp_path, clock):
    (tmp_path / "command.xml").write_text("<command/>")
    start = clock.now()
    CommandWriter(tmp_path, clock.now, clock.sleep).send("a.b", [])
    assert 2.0 <= clock.now() - start < 2.2


def write_state(path, recent):
    path.write_text(json.dumps({"event": "state", "recent": recent}))


def test_ack_matched_by_req(tmp_path, clock):
    path = tmp_path / "state.json"
    write_state(path, [{"event": "ack", "seq": 1, "req": "other", "ok": True},
                       {"event": "say", "seq": 2, "req": "r7"},
                       {"event": "ack", "seq": 3, "req": "r7", "ok": False, "reason": "wrong_context"}])
    ack = wait_for_ack(path, "r7", clock.now, clock.sleep)
    assert ack["reason"] == "wrong_context"


def test_ack_arriving_later_is_found(tmp_path, clock):
    path = tmp_path / "state.json"
    write_state(path, [])
    ticks = []
    real_sleep = clock.sleep

    def sleep(seconds):
        real_sleep(seconds)
        ticks.append(1)
        if len(ticks) == 4:
            path.write_text('{"event": "state", "rec')  # mid-write
        if len(ticks) == 6:
            write_state(path, [{"event": "ack", "seq": 1, "req": "r7", "ok": True}])

    assert wait_for_ack(path, "r7", clock.now, sleep)["ok"] is True


def test_no_ack_gives_none_after_two_seconds(tmp_path, clock):
    start = clock.now()
    assert wait_for_ack(tmp_path / "state.json", "r7", clock.now, clock.sleep) is None
    assert 2.0 <= clock.now() - start < 2.2
