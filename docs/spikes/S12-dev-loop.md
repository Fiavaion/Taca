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
- `tools\dev.ps1 -Launch` packs, copies the ZIP to the game's `mods` folder, starts the game
  and follows `log.txt`, showing only `[Taca]`, `Error:` and `LUA call stack:` lines. On the
  PC it was written on it stops with a clear message, because the game's folder does not
  exist there.
- `-Launch` looks for `FarmingSimulator2025.exe` in the Windows uninstall entries and the
  Steam libraries (`tools\paths.ps1`). That search has never met an installed game;
  `-GameExe <path>` and `TACA_GAME_EXE` name the program directly.
- The game's folder is looked for in the Documents folder Windows reports, which may be
  inside OneDrive. The Microsoft Store build may keep it elsewhere; that is not handled.
- `tools\dev.ps1 -Launch -Savegame N` passes `-autoStartSavegameId N`. That option has only
  been seen as a restart argument, so loading a save from a cold start is unconfirmed.
- `tools\dev.ps1 -NoTail` stops after deploying and starting the game, for a caller that
  cannot press Ctrl+C.
- `tools\log.ps1` prints the report for after a run (self-test block, `[Taca]` warnings,
  `Error:` lines, call stacks) and keeps a copy of the log in `.scratch\logs\`.
- `tools\setup.ps1 -EnableConsole` sets `<development><controls>` to `true` in `game.xml`.
  That the key exists is shown by a reference mod; that it is what opens the console for
  typed commands is the common account and has not been seen here.
- No way to reload scripts without restarting the game has been confirmed.

Evidence: `docs/engine/shell-ui.md` section F.

## In-game check

1. Run `tools\setup.ps1 -CheckOnly`: the game program and the game folder it names are the
   right ones. Run `tools\setup.ps1 -EnableConsole`, start the game, and note the key that
   opens the console and whether `tacaCheck` can be typed.
2. Run `tools\dev.ps1 -Launch -Savegame <test save number>` and time it from Enter to the
   first `[Taca]` line.
3. If the save does not load by itself, record that and load it by hand.
4. Change one log line, run it again, and confirm the new line appears (the old ZIP was
   replaced).
5. Run `tools\log.ps1` and compare its "Game version" lines with the top of `log.txt`.

## If it fails

PRD fallback: accept choosing the save by hand.

## Result

Not run yet.
