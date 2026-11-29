# S12 — The edit–run loop

**Question.** How fast can the edit–run loop be?

**Pass condition.** A documented one-command loop: pack → deploy → launch into a test save →
tail the log.

**Status: PROVISIONAL — not run in the game.**

## Answer so far

- `tools\check.ps1` is the gate without the game: formatting, a Luau syntax check of every
  mod file, then the unit specs.
- `tools\pack.ps1` writes `.scratch\FS25_Taca.zip` with `modDesc.xml` at the root and refuses
  to pack without the icon.
- `tools\dev.ps1` packs, copies the ZIP to the game's `mods` folder, starts the game and
  follows `log.txt`, showing only `[Taca]`, `Error:` and `LUA call stack:` lines. On this PC
  it stops with a clear message because the game's folder does not exist yet.
- `tools\dev.ps1 -Savegame N` passes `-autoStartSavegameId N`. That option has only been
  seen as a restart argument, so loading a save from a cold start is unconfirmed.
- No way to reload scripts without restarting the game has been confirmed.

Evidence: `docs/engine/shell-ui.md` section F.

## In-game check

1. Run `tools\dev.ps1 -Savegame <test save number>` and time it from Enter to the first
   `[Taca]` line.
2. If the save does not load by itself, record that and load it by hand.
3. Change one log line, run it again, and confirm the new line appears (the old ZIP was
   replaced).

## If it fails

PRD fallback: accept choosing the save by hand.

## Result

Not run yet.
