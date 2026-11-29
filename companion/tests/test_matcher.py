import re
from pathlib import Path

import pytest

from taca_companion.matcher import candidates, decide, normalise

STRINGS = Path(__file__).parents[2] / "FS25_Taca" / "src" / "core" / "strings"
ENTRY = re.compile(r'\["([^"]+)"\]\s*=\s*\{([^}]*)\}')
QUOTED = re.compile(r'"([^"]*)"')


def vocabulary(file_name):
    """The real phrases from the mod's Lua phrase file, as the commands frame would carry them."""
    text = (STRINGS / file_name).read_text(encoding="utf-8")
    return [{"id": cid, "phrases": QUOTED.findall(body)} for cid, body in ENTRY.findall(text)]


ITEMS = vocabulary("EnPhrases.lua")


def everything():
    return candidates(ITEMS, [item["id"] for item in ITEMS])


def test_the_phrase_file_was_read():
    assert len(ITEMS) > 40
    assert all(item["phrases"] for item in ITEMS)
    assert {"vehicle.stop", "walk.stop", "work.stop", "mode.walk", "walk.faster"} <= {i["id"] for i in ITEMS}


def test_every_phrase_heard_exactly_runs_its_own_command():
    commands = everything()
    for item in ITEMS:
        for phrase in item["phrases"]:
            assert decide(phrase, commands) == ("run", [item["id"]]), phrase


def test_recogniser_noise_on_every_phrase_still_runs_its_own_command():
    commands = everything()
    for item in ITEMS:
        for phrase in item["phrases"]:
            for heard in (phrase.capitalize() + ".", "  " + phrase.upper() + "!  ", phrase + "?"):
                assert decide(heard, commands) == ("run", [item["id"]]), heard


def test_a_short_form_of_one_command_never_runs_another():
    # "lower" is nearer to "slower" by letters, and is two of the words of "lower tool".
    assert decide("lower", everything()) == ("choose", ["vehicle.speed.down", "tool.lower"])
    assert decide("Lower.", everything())[0] == "choose"


def test_part_of_a_phrase_never_runs_some_other_command():
    commands = everything()
    owner = {phrase: command for command, phrases in commands.items() for phrase in phrases}
    for item in ITEMS:
        for phrase in item["phrases"]:
            words = phrase.split()
            parts = {" ".join(words[i:j]) for i in range(len(words)) for j in range(i + 1, len(words) + 1)}
            for part in parts - {phrase}:
                status, ids = decide(part, commands)
                if status == "run":
                    # its own command, or one it is a whole phrase of
                    assert ids[0] in (item["id"], owner.get(part)), f"{part!r} (part of {phrase!r}) ran {ids[0]}"


@pytest.mark.parametrize("heard, command", [
    ("stop", "vehicle.stop"), ("Stop.", "vehicle.stop"), ("stop work", "work.stop"),
    ("Stop walking.", "walk.stop"), ("walk", "mode.walk"), ("Walk faster!", "walk.faster"),
    ("stop working", "work.stop"), ("walk slower", "walk.slower"),
])
def test_short_phrases_that_prefix_longer_ones_run_only_their_own_command(heard, command):
    assert decide(heard, everything()) == ("run", [command])


@pytest.mark.parametrize("heard, meant", [
    ("stop walk", "walk.stop"), ("stop wor", "work.stop"), ("walk fast", "walk.faster"),
    ("stop walkin", "walk.stop"), ("walk slow", "walk.slower"), ("stop the", "vehicle.stop"),
])
def test_a_clipped_prefix_phrase_never_runs_another_command(heard, meant):
    status, ids = decide(heard, everything())
    assert status in ("run", "choose") and ids[0] == meant
    assert len(ids) == len(set(ids))


def test_a_slip_halfway_between_two_prefix_phrases_offers_both():
    assert decide("stop walk", everything()) == ("choose", ["walk.stop", "work.stop"])


def test_a_command_that_cannot_run_now_is_never_returned():
    items = ITEMS
    can = [i["id"] for i in items if i["id"] not in ("vehicle.stop", "walk.stop")]
    commands = candidates(items, can)
    for heard in ("stop", "stop walking", "Stop the tractor.", "halt", "stop walk"):
        status, ids = decide(heard, commands)
        assert "vehicle.stop" not in ids and "walk.stop" not in ids, heard
    assert decide("stop walking", commands)[0] != "run"


def test_only_commands_in_can_with_phrases_are_candidates():
    items = [{"id": "a.b", "phrases": ["one"]}, {"id": "c.d", "phrases": []}, {"id": "e.f", "phrases": ["two"]},
             {"id": "g.h"}, "junk", {"id": "i.j", "phrases": ["", "  ", 3]}, {"id": "k.l", "phrases": "stop"}, {"id": ["a.b"], "phrases": ["x"]}]
    assert candidates(items, ["a.b", "c.d", "g.h", "i.j", "k.l"]) == {"a.b": ["one"]}
    assert decide("two", candidates(items, ["a.b"])) == ("none", [])


def test_a_command_with_no_phrases_never_matches():
    commands = candidates([{"id": "fleet.enter", "phrases": []}], ["fleet.enter"])
    assert decide("fleet enter", commands) == ("none", [])


@pytest.mark.parametrize("heard, command", [
    ("the light", "vehicle.lights"), ("lower the tools", "tool.lower"), ("farm boards", "game.board"),
    ("lower a tool", "tool.lower"), ("hire worker", "assist.worker"),
])
def test_a_very_close_match_clearly_ahead_runs(heard, command):
    assert decide(heard, everything()) == ("run", [command])


@pytest.mark.parametrize("heard, command", [
    ("stop tractor", "vehicle.stop"), ("turn on the lights", "vehicle.lights"), ("speed it up", "vehicle.speed.up"),
])
def test_a_dropped_or_extra_word_is_offered_with_the_right_command_first(heard, command):
    status, ids = decide(heard, everything())
    assert status == "choose" and ids[0] == command


@pytest.mark.parametrize("heard", ["", "   ", ".", "banana sandwich", "what is the weather like today",
                                   "Thank you for watching!", "xyzzy", "you"])
def test_gibberish_and_silence_give_none(heard):
    assert decide(heard, everything()) == ("none", [])


def test_irish_accents_and_hyphens_normalise_both_sides():
    assert normalise("Níos TAPÚLA.") == "níos tapúla"
    assert normalise("an t-inneall") == "an t inneall"
    assert normalise("Níos") == "níos"  # a decomposed accent is the same letter
