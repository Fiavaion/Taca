# The first sessions in the game

The order to work in at the game PC, from a fresh clone to the Success Metric scenario. Each
step points at the file that holds the detail; results are written into those files, not here.

Three rules for every step:

- **Use the test save only.** Taca writes `taca.xml` into the save it is loaded with.
- **After every run of the game, run `tools\log.ps1`** and read all of it. It keeps a copy of
  the log in `.scratch\logs\`, because the game overwrites `log.txt` on each start.
- **A check that fails stops the work** (CLAUDE.md rule 6): write what was seen into the
  spike's file, take the fallback named there, and only then go on.

Windows blocks scripts by default, so the commands below are written in the form that always
runs: `powershell -ExecutionPolicy Bypass -File tools\<name>.ps1`, shortened here to `<name>`.

## 1. Once per PC, before the game is started

| Step | Command | Done when |
|---|---|---|
| Install the toolchain | `setup` | it ends with `SETUP OK` |
| Run the gate | `check` | it ends with `GATE PASSED` |
| Fetch the reference repositories the engine notes cite | `reference` | it ends with `REFERENCE OK` |
| Start the game once, then close it | | `setup -CheckOnly` shows the game folder |
| Switch the developer console on | `setup -EnableConsole` | `setup -CheckOnly` shows the developer console as `on` |
| Record the game's build, version and install path | in `CLAUDE.local.md` | S1 step 1 |

`setup` installs Python and a C compiler with winget if they are missing, builds Lua 5.1, and
downloads the other tools at fixed versions. It needs the internet and a few minutes.

## 2. The test save

1. `dev -NoTail`, without `-Launch`. It packs the mod and copies it into the game's `mods`
   folder, so that the game can offer it.
2. Start the game by hand. Look at which save slots are in use and pick an **empty** one.
3. Start a new career in that slot, with the start that gives a farm with vehicles, tools
   and fields. Switch Taca on in the list of mods the game shows for the save.
4. Save, leave the game, and write the slot number into `CLAUDE.local.md`.

From here on `-Savegame <slot>` loads whatever is in that slot without asking: read the
number back from `CLAUDE.local.md`, never from memory.

Over the sessions the checks need:

| Needed | For |
|---|---|
| a tractor, a combine with its header, a car or truck | S2 |
| a plough, a folding seeder, a trailer with a load | S4, M2 |
| a front loader with a bucket | M2 (Tool mode) |
| a cultivator, and a field at least 500 m from the farm | S8 |
| a seeder that can be run empty, a combine that can fill its tank | S6, M3 |
| three workers running at once | M3 |
| twenty or more owned fields | S7 (a second test save is fine) |

## 3. First load

1. `dev -Launch -Savegame <slot>`. It packs the mod, copies it into the game's `mods` folder,
   starts the game and follows the log. If the game is not found, pass
   `-GameExe "<path>\FarmingSimulator2025.exe"`. If the save does not load by itself, load it
   by hand and note that in [S12](spikes/S12-dev-loop.md). When Claude runs it, it adds
   `-NoTail`, because it cannot press Ctrl+C to stop the log.
2. In the game, check that it is the test save and that Taca is switched on for it.
3. `log`. The self-test block must run from `self-test begin` to `self-test end: OK`, with no
   `Error:` or `LUA call stack:` line. Anything else is the first thing to fix.
4. Open the console in the game and run `tacaCheck`, then `log` again.
5. Write the results into [S1](spikes/S1-package-and-sources.md) and S12.

## 4. The foundation (M0 and M1)

In this order, because each later one stands on the earlier:

1. [S11](spikes/S11-mouse-buttons.md): the buttons and the wheel reach Taca.
2. [S2](spikes/S2-mouse-steering.md): the mouse steers; one click looks around.
3. [S5](spikes/S5-overlay-mouse.md): Taca's screens take the mouse and give it back.
4. [S3](spikes/S3-walk-latch.md): walking from a latch.
5. The M0 and M1 checklists in [PRD §8](PRD.md).
6. **The M1 play test: farm to field and back with the mouse only.** Nothing after this
   point is worth testing until it passes.

## 5. Commands, workers and the Farm Board (M2 and M3)

1. [S4](spikes/S4-commands.md): every command, on the four set-ups listed there.
2. [S6](spikes/S6-worker-messages.md): why a worker stopped.
3. [S7](spikes/S7-field-scan-cost.md): the cost of reading the fields.
4. [S8](spikes/S8-send-worker.md): sending a parked vehicle to a field.
5. The M2 and M3 checklists. The M3 play test is the **Success Metric** in `CLAUDE.md`.

## 6. Fleet, speech and voice (M4 to M6)

1. The M4 checklist.
2. Start the companion ([companion/README.md](../companion/README.md)), then
   [S9](spikes/S9-bridge-transport.md) and [S10](spikes/S10-read-game-menus.md), then the M5
   checklist.
3. Voice commands need the speech hub on `127.0.0.1:8231`; `setup -CheckOnly` says whether it
   answers. Then the M6 checklist and "M6: what still needs a person" in
   [spikes/README.md](spikes/README.md).

## When something goes wrong

1. `log`, and keep the copy it names.
2. In the game's console: `tacaDump` writes Taca's state to
   `modSettings\FS25_Taca\diag\state.txt`; `tacaOverlay` shows the mode, the mouse and the
   speed on screen; `tacaList` shows which commands can run now.
3. Say what was done, what was expected and what happened. One problem, one fix, one commit;
   `check -Spec <spec file>` while fixing, the whole `check` once when the session's fixes are in.
