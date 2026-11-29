# Taca

Taca (Irish for "support") is a script mod for Farming Simulator 25 that lets you play with
one hand. The mouse steers, the mouse wheel sets the speed, and single clicks open an Action
Wheel of commands and a Farm Board that shows what needs doing. Nothing needs a held key, a
key combination, a double-click, a drag or any typing.

Single-player, Windows, free and open source under the MIT licence.

## Status: built, not yet accepted

**No part of this mod has run in the game yet.** It was written before the game was installed
on the development PC, under the rules in [docs/PRD.md](docs/PRD.md) (decision D18):

- every game call is taken from a cited source and recorded in [docs/engine/](docs/engine/);
- everything that does not touch the game is covered by automated tests (about 2,400);
- each milestone counts as *built*, and becomes *accepted* only when its checklist in
  PRD §8 and a play test pass in the game.

The first runs in the game are the twelve checks listed in
[docs/spikes/README.md](docs/spikes/README.md). Expect them to find things to fix. Tested
game version: none yet.

## What it does

| Part | What you get |
|---|---|
| One-handed driving | The mouse steers; a click switches the mouse between steering and looking around. The wheel sets a speed that holds. Stop is always one action away. |
| Action Wheel | One click opens a ring of the commands that make sense right now (lower the tool, start work, lights, next vehicle). Point in a direction and click. |
| Farm Board | One screen with three columns: what needs attention, who is working, what to do next. A card puts you in the right vehicle. |
| Fleet | Short nicknames and favourites for vehicles, chosen from lists. |
| Speech (optional) | A small companion program reads Taca's notices aloud and can take spoken commands (in English). |
| Languages | English and Irish, switchable in Taca's settings. The Irish text still needs review by a fluent speaker. |

Taca never spends money, sells, deletes or resets anything, and contains no network code.
Starting a hired worker is the one exception to "spends nothing": that is the game's own
worker, at the game's own wage.

## Install

1. Build the mod ZIP: `tools\pack.ps1`. It writes `.scratch\FS25_Taca.zip`.
2. Copy the ZIP into the game's `mods` folder
   (`Documents\My Games\FarmingSimulator2025\mods`), or run `tools\dev.ps1 -Launch`, which
   packs, copies, starts the game and follows the log.
3. Switch the mod on for a save. Default mouse buttons: right = look, middle = Action Wheel,
   first side button = Farm Board. Everything else is bound in the game's controls menu,
   under the actions that start with "Taca".

Taca needs no other mod.

## Speech and voice commands

The game cannot make speech or hear a microphone from inside a mod, so those run in a
separate program in [companion/](companion/). It is optional, needs only Python on Windows,
and talks to the mod through files and a local pipe on the same PC. See
[companion/README.md](companion/README.md) for how to start it, and
[docs/PROTOCOL.md](docs/PROTOCOL.md) for exactly what passes between the two.

## For developers

- [docs/PRD.md](docs/PRD.md): requirements, milestones and acceptance checklists.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): the layers and the contracts between them.
  Only `FS25_Taca/src/engine/` touches the game; everything else is plain Lua with tests.
- [docs/engine/](docs/engine/): every game call the mod makes, with where it was verified.
- [docs/spikes/](docs/spikes/): the open in-game checks, and the decisions taken while
  building that the product owner still has to confirm.
- [docs/FS22-BACKPORT.md](docs/FS22-BACKPORT.md): what a Farming Simulator 22 version would take.

The whole check is one command, `tools\check.ps1`: formatting (StyLua), a syntax check in the
game's Lua dialect (Luau), the mod's tests (`busted` on Lua 5.1) and the companion's tests
(`pytest`). It needs Lua 5.1 with `busted`, StyLua, the Luau compiler and Python 3.11 or
newer. `tools\setup.ps1` installs all of them at fixed versions and says what is still
missing; `tools\setup.ps1 -CheckOnly` only looks. The same two scripts run on every push to `main`
(`.github/workflows/ci.yml`).

For work at the game, [docs/FIRST-SESSION.md](docs/FIRST-SESSION.md) gives the order:
set-up, the test save, the first load and the checks. `tools\log.ps1` prints what to read in
the game's log after each run. `tools\reference.ps1` fetches the reference repositories that
[docs/engine/](docs/engine/) cites, at the commits it cites.

## Licence

MIT; see [LICENSE](LICENSE). Code adapted from other MIT projects is credited where it is
used. Mods under other licences were read for technique only.
