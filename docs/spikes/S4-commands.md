# S4 — Running the game's functions from code

**Question.** Can the game's own actions be raised from code reliably, including tap and
hold ones?

**Pass condition.** Each command in PRD §4.1 fires and its state reads back, on a tractor
with a plough, a seeder, a trailer, and a combine.

**Status: PROVISIONAL — not run in the game.**

## Answer so far

Most commands call the game's own functions directly and read the state back; a raised
input action is used only where the game's key handler is the only route. A reference mod
found in the game that raising the tip action fires its event and moves nothing, which is
why the direct route was preferred. This differs from PRD §4.1 ("raised as the game's own
input actions") and is listed for confirmation in `README.md`.

| Command group | Route | Least certain part |
|---|---|---|
| Steer | `setSteeringInput` each frame | see S2 |
| Speed, forward | the game's cruise control at the asked speed | the pedal cancels it (wanted) |
| Speed, reverse, manual gearbox | direction action, then cruise with a reverse speed | whether the gear reads back the same frame |
| Speed, reverse, automatic | `setTargetSpeedAndDirection` | no reference mod uses it |
| Stop | cruise off, `brakeToStop` | holding on a slope |
| Motor | `startMotor` / `stopMotor` | — |
| Lights, beacon | raise the light actions, read back | raising by name |
| Camera next, look behind | `setActiveCameraIndex`; turn the camera 180° and restore | the restore |
| Lower / raise | `setLoweredAll` with the joint index, or the tool's own control | combine headers |
| Fold / unfold | `setFoldState` with the tool's working direction | fold-middle seeders |
| Tool on / off | `setIsTurnedOn` after `getCanBeTurnedOn` | — |
| Attach / detach | the game's attach-in-range and detach functions | — |
| Tip, pipe, cover | the tool's own functions | tip state values |
| Next tool | the game's selection cycle (it includes the vehicle itself) | — |
| Tool axes (front loader) | the game's own axis handler each frame | whether the game's own input overwrites it |
| Worker on / off | the worker key's handler, only when a job can start | with no prepared job the game opens its menu |
| Steering assist, guide lines | `setAIAutomaticSteeringEnabled`; raise the lines action | — |
| Pause, time scale | `setManualPause`, `setTimeScale` | read-back timing |
| Save | **not available** | no call found |

Evidence: `docs/engine/control.md` sections A, B, C, G and H; `docs/engine/shell-ui.md` C.

## In-game check

1. `tacaCheck` in each of the four set-ups below and read the PASS / FAIL / SKIP lines.
2. `tacaList` shows which commands can run; run each with `tacaRun <id>` and watch the
   machine, then `tacaDump` and compare the state file with what is on screen.

| Set-up | Commands to run |
|---|---|
| Tractor + plough | `tool.attach`, `tool.lower`, `tool.lower` again, `tool.next`, `tool.detach` |
| Tractor + folding seeder | `tool.fold`, `tool.lower`, `tool.power`, then `work.start` and `work.stop` from the Action Wheel |
| Tractor + trailer | `tool.cover`, `tool.unload` (empties onto the ground: use a test load) |
| Combine + header | `tool.power`, `tool.pipe`, `tool.lower` (header) |
| Any vehicle | `vehicle.engine`, `vehicle.lights`, `vehicle.beacon`, `vehicle.camera`, `vehicle.lookbehind`, `vehicle.direction`, speed up and down in forward and reverse, `vehicle.stop` on a slope, `assist.worker`, `assist.steer`, `assist.lines`, `game.pause`, `game.time.faster`, `game.time.slower`, `game.save` |

For the save command, print the method names containing "save" on `g_currentMission` and
`g_savegameController` from the console and record them.

## If it fails

Per command: switch to the other route (direct call or raised action), or drop the command
from v1 (PRD fallback). For tool axes: write the tool's `move` value directly as the Farmhand
mod does, or drop CTL-8 from v1.

## Result

Not run yet.
