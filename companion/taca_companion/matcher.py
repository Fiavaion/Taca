"""Match recognised speech to a command (SPK-4, SPK-5; PROTOCOL section 6).

Pure functions. Only commands that can run now (state.can) and have phrases are candidates.
A command is run only on a confident match; a plausible one is offered as a choice of one
or two commands; anything else is "none".
"""

import difflib
import unicodedata

# An exact phrase always runs (no phrase belongs to two commands). Short of exact, a match
# must be nearly the whole phrase (a plural, one letter) to run: a dropped or extra word in a
# short phrase already falls below this, and those are the slips that turn one command into
# another ("stop work" / "stop walking").
RUN_SCORE = 0.9
# ...and clearly ahead of the best phrase of every other command, so that two similar
# commands are offered side by side instead of one of them being guessed.
RUN_MARGIN = 0.15
# Below this a phrase shares too little with what was heard to be worth offering: random
# words score around 0.3 to 0.5 against the short command phrases.
CHOOSE_SCORE = 0.6
# One more rule, which no score expresses: when every word heard is a word of a phrase of
# another command, it may be a short form of that command ("lower" for "lower tool", though
# by letters it is nearer to "slower"). Then nothing runs and both are offered.


def normalise(text):
    """Lower case (Unicode-aware, so Irish á é í ó ú are kept), punctuation and extra spaces removed."""
    text = unicodedata.normalize("NFC", text).casefold()
    kept = "".join(" " if unicodedata.category(ch)[0] in "PSZC" else ch for ch in text)
    return " ".join(kept.split())


def candidates(items, can):
    """{command id: [normalised phrases]} for the commands frame items that can run now."""
    allowed = set(can)
    found = {}
    for item in items:
        if not isinstance(item, dict) or not isinstance(item.get("id"), str) or item["id"] not in allowed:
            continue
        raw = item.get("phrases")
        phrases = [normalise(p) for p in raw if isinstance(p, str)] if isinstance(raw, list) else []
        phrases = [p for p in phrases if p]
        if phrases:
            found[item["id"]] = phrases
    return found


def _score(heard, phrase):
    return difflib.SequenceMatcher(None, heard, phrase, autojunk=False).ratio()


def decide(heard, commands):
    """Return (status, [command ids]): ("run", [id]), ("choose", [id] or [id, id]) or ("none", [])."""
    heard = normalise(heard)
    if not heard:
        return "none", []
    ranked = sorted(
        ((max(_score(heard, p) for p in phrases), command) for command, phrases in commands.items()),
        key=lambda pair: (-pair[0], pair[1]),
    )
    if not ranked or ranked[0][0] < CHOOSE_SCORE:
        return "none", []
    best, first = ranked[0]
    if best == 1.0:
        return "run", [first]
    words = set(heard.split())
    for _, other in ranked[1:]:
        if any(words <= set(phrase.split()) for phrase in commands[other]):
            return "choose", [first, other]
    runner_up = ranked[1][0] if len(ranked) > 1 else 0.0
    if best >= RUN_SCORE and best - runner_up >= RUN_MARGIN:
        return "run", [first]
    if runner_up >= CHOOSE_SCORE:
        return "choose", [first, ranked[1][1]]
    return "choose", [first]
