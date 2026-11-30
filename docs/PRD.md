# PRD.md — Taca: one-handed control and farm organiser for Farming Simulator 25

Version 0.1 · 2026-11-28 · Companion: `RESEARCH.md` (read it first; this PRD's binding decisions cite it as `R§n`).

Mod name: Taca (Irish: support, prop). Mod id: `FS25_Taca`. Renamed from the working name "Giolla" on 2026-11-28.

---

## 1. Summary

Taca is a script mod for Farming Simulator 25 on Windows that lets a player with limited two-handed coordination and slow reading play the game fully with **one hand at a time**, and keeps the farm and its AI workers organised on **one glanceable screen**.

It has three parts, built in this order:

1. **One-handed control.** The mouse does everything continuous (steer, look, walk). A single click switches what the mouse is doing. Nothing needs a held key, a chord, a double-click or a drag.
2. **Action Wheel.** One click shows only the actions that make sense right now, as large icons in fixed positions. Multi-step chores run as one-press sequences.
3. **Farm Board.** One screen with three columns: what needs attention, who is working, and what to do next, each with a one-click action.

Speech is a later layer on the same foundation: a companion program that reads things aloud and, after that, takes voice commands through the player's existing personalised speech model. The mod is fully usable without it.

---

## 2. Goals and non-goals

### Goals

- G1. The player can drive, do field work, walk, attach tools and manage workers without ever using both hands at the same time.
- G2. The player can see what needs doing and act on it without reading more than a few words per item and without typing.
- G3. Every feature is reachable by mouse alone, and every command is defined once so later input methods (voice, switch, tablet) reuse it.
- G4. The mod behaves predictably: fixed positions, consistent wording, clear state, no surprises.
- G5. Claude Code can verify most behaviour without seeing the game, through tests, the log and a diagnostic channel.

### Non-goals (v1)

- N1. No FS22 version. Backport is assessed in M6 only (R§2).
- N2. No console support; script mods are PC-only (R§2).
- N3. No multiplayer support. Single-player first.
- N4. No new automation engine. Field work and driving automation come from the game's own steering assist and AI workers (R§3.7, R§3.10); Courseplay and AutoDrive are coexisted with, not replaced.
- N5. No commands that spend money, sell, or delete anything.
- N6. No ModHub submission in v1.
- N7. No OS-level input injection and no modifier-latching ("sticky keys"); Windows already provides that (R§8.8).

---

## 3. Users and primary scenario

**Primary user.** One player on a Windows PC with keyboard and mouse (R§1). Design constraints that follow:

- Only one hand can be relied on for continuous input at a time.
- Double-clicks, timed presses, drags, small targets and key chords are treated as unavailable.
- Reading is slow; typing is slower.
- Tracking many vehicles, fields and workers is tiring.

**Product owner.** Drives the build with Claude Code and runs the in-game checks.

**Primary scenario.** The player loads their save. A card says where they left off. They open the Farm Board with one click: a worker has stopped because the seeder is empty, and field 7 is ready to harvest. They click the combine's card and are put in its cab. They roll the mouse wheel to set speed, steer with the mouse, click once to look around and once to go back to driving. At the field they open the Action Wheel and pick "Start work": the header unfolds and lowers, threshing starts, cruise is set, steering assist engages. The other hand has rested the whole time.

---

## 4. Requirements

Priority: **M** must, **S** should, **C** could. The milestone that delivers each is in brackets.

### 4.1 Command core (CMD)

- CMD-1 (M, M1). Every player-triggerable behaviour is a **command**: `id`, icon, short label (≤ 3 words), `speak` string, context (`foot`, `vehicle`, `any`), `canRun(state) → bool, reason`, `run(state, args) → ok, reason`.
- CMD-2 (M, M1). Commands are the only path from any input to the game. Mouse bindings, the Action Wheel, the Farm Board, console commands and (later) the bridge all dispatch through the registry.
- CMD-3 (M, M1). `run` never throws into the game loop; failures return a reason code that maps to a plain-language string.
- CMD-4 (M, M1). Commands that change vehicle state confirm the result by reading state back, not by assuming.
- CMD-5 (S, M2). A **sequence** is an ordered list of commands with per-step wait conditions and timeouts; it stops at the first failed step and reports which one.
- CMD-6 (M, M1). A minimum interval between accepted presses of the same command (default 250 ms, configurable) filters accidental repeats.

Initial command set (each maps to a verified call or action in R§3.7 unless marked):

| Group | Commands |
|---|---|
| Vehicle | engine on/off; stop (brake to stop, cruise off); set speed; cruise on/off; lights; beacon; change direction; switch camera; look behind |
| Implements | lower/raise; fold/unfold; turn on/off; attach/detach nearest; unload/tip; pipe; cover; next tool |
| Assists | AI worker start/stop; steering assist on/off; steering lines |
| Fleet | next/previous vehicle; enter vehicle by id; leave vehicle |
| Game | open Farm Board; open Action Wheel; pause; time faster/slower; save |

Attach/detach, unload/tip, pipe, cover, lights, beacon, camera and save are raised as the game's own input actions; their action names are confirmed in spike S4.

### 4.2 One-handed control (CTL)

- CTL-1 (M, M1). **Drive mode** in vehicles: horizontal mouse movement steers. Steering is position-based: the wheels hold their angle when the mouse stops.
- CTL-2 (M, M1). **Speed by wheel.** The mouse wheel moves a speed setpoint through reverse, stop and forward in configurable steps. The vehicle holds the setpoint with no input held.
- CTL-3 (M, M1). **Stop** is always one action away: wheel to zero, a dedicated single key (chosen in M0 so it does not clash with a game default), and the largest Action Wheel slice.
- CTL-4 (M, M1). **Look latch.** One click toggles between Drive (mouse steers) and Look (mouse moves the camera). Steering holds its angle while looking. Optional auto-return to Drive after N seconds without mouse movement (default 4 s, can be off).
- CTL-5 (S, M1). While in Look mode in a moving vehicle, speed drops to a configurable fraction (default 50%) unless steering assist is active.
- CTL-6 (M, M1). A **mode indicator** shows the current mouse mode at all times as an icon plus a word, never by colour alone.
- CTL-7 (M, M2). **On foot:** a walk latch moves the player forward with no key held; the mouse turns; the wheel sets pace (back, stop, walk, run), mirroring CTL-2.
- CTL-8 (S, M2). **Tool mode:** mouse X/Y drive the selected tool's axes (front loader arm and bucket, crane) with no button held; one click cycles the axis pair; leaving the mode stops all axes.
- CTL-9 (M, M1). Modes are on from the moment a save loads and persist per savegame. The player never has to enable the mod with a chord.
- CTL-10 (M, M1). Default bindings use single mouse buttons and single keys only. Every binding is rebindable in the game's controls menu.
- CTL-11 (M, M1). Steering feel is adjustable: sensitivity, dead zone, speed-adaptive reduction, optional gentle auto-centre.
- CTL-12 (S, M2). **Smart click:** one button performs the single most likely action shown in an on-screen hint (for example "Attach plough" when a tool is in range). Off by default until tested with the player.
- CTL-13 (M, M1). When the game's steering assist is steering, Taca does not fight it; mouse X is ignored until the assist is switched off.

### 4.3 Action Wheel (ACT)

- ACT-1 (M, M2). One click opens a radial menu of commands valid for the current context, with at most 8 slices per ring.
- ACT-2 (M, M2). Selection is by pointer **direction**, not by hitting a target: any pointer position inside a slice's sector selects it. One click confirms. One click (or the open button again) cancels.
- ACT-3 (M, M2). **Positions are fixed.** A command always occupies the same slice in a given context. Unavailable commands are dimmed and marked, not removed or reordered.
- ACT-4 (M, M2). Each slice shows an icon and a label of at most 3 words. The hovered slice shows a one-line reason when it is unavailable.
- ACT-5 (S, M2). A "More" slice pages to a second ring; no more than two rings.
- ACT-6 (M, M2). While the wheel is open the vehicle keeps its steering angle and speed setpoint, and the game does not receive the clicks.
- ACT-7 (M, M2). **Work sequences:** "Start work" and "Stop work" run the right steps for the attached tools (unfold → lower → turn on → set work speed → steering assist on, and the reverse), per CMD-5.

### 4.4 Farm Board (BRD)

- BRD-1 (M, M3). One click opens a full-screen overlay with the mouse cursor shown and three columns: **Needs attention**, **Working now**, **Next up**.
- BRD-2 (M, M3). **Needs attention** lists, most urgent first:
  - a worker stopped with an error, with its typed reason in plain words (R§3.10);
  - a tank that is full (harvester) or nearly empty (seed, spray, fuel), by configurable thresholds;
  - animals low on food or water;
  - a vehicle that is broken or badly worn.
- BRD-3 (M, M3). **Working now** lists each active AI job: vehicle, job, field if known. Actions: go to that vehicle; stop the worker.
- BRD-4 (M, M3). **Next up** lists owned fields with one suggested next step each (harvest, plough, lime, sow, fertilise, weed), derived from field state and the save's rules (R§3.11). Action: go to a suitable parked vehicle, or show the field on the map.
- BRD-5 (M, M3). At most 5 cards per column, then a "More" control. Each card has an icon, at most 6 words, and one primary button at least 96 px tall at 1080p.
- BRD-6 (M, M3). No typing anywhere on the board.
- BRD-7 (S, M3). The game pauses while the board is open (single-player; setting, default on).
- BRD-8 (M, M3). A new attention item raises a **toast** with icon and short text plus a bundled sound cue, even when the board is closed.
- BRD-9 (M, M3). Worker stops are event-driven; field scanning is spread across frames and never blocks (R§8.5).
- BRD-10 (S, M4). **Send worker:** from a Next up card, start an AI field job with a chosen vehicle. Ships only if spike S8 passes.

### 4.5 Fleet organisation (FLT)

- FLT-1 (M, M4). Each vehicle can carry a **tag**: an icon, a shape-plus-colour badge and a nickname built from pick-lists (no typing).
- FLT-2 (M, M4). **Favourites:** pinned vehicles appear first in the vehicle picker and the switch-vehicle cycle.
- FLT-3 (S, M4). **Crews:** named groups (for example harvester plus its trailers) shown together, with "go to next in crew".
- FLT-4 (M, M4). A **vehicle picker** (grid of large cards with tag, fill level and worker state) replaces repeated Tab presses.
- FLT-5 (M, M4). **Resume card** on load: last vehicle, last three activities, top attention items, with "Take me there".
- FLT-6 (M, M4). Tags, favourites, crews and the activity log save with the savegame (R§3.14).

### 4.6 Settings and language (CFG)

- CFG-1 (M, M1). A settings page inside the game's settings menu. Discrete options use multi-option controls (R§3.13).
- CFG-2 (M, M1). Settings persist per user under `modSettings/FS25_Taca/` (R§3.3).
- CFG-3 (S, M4). UI scale from 100% to 160%.
- CFG-4 (M, M1). All user-facing text comes from one string table keyed by id; no literals in code. Each UI string has a matching `speak` variant.
- CFG-5 (S, M6). An Irish (ga) option, switchable inside the mod's settings independently of the game language. English is the default.
- CFG-6 (S, M4). "Restore defaults" returns every setting and binding hint to the shipped profile.

### 4.7 Diagnostics (DIA)

- DIA-1 (M, M0). At load the mod writes a **self-test block** to `log.txt`: mod version, game version, hooks installed, actions registered, specializations injected, settings path.
- DIA-2 (M, M1). Console commands: run any command by id; list commands with their current `canRun` result; dump state.
- DIA-3 (M, M1). A **state dump** writes current mode, controlled vehicle, attached tools, active jobs and attention items as a file under `modSettings/FS25_Taca/diag/`.
- DIA-4 (S, M1). A debug overlay toggled from the console shows mode, raw mouse input, steering axis and speed setpoint.
- DIA-5 (M, M0). All log lines carry a `[Taca]` prefix and a level; default level is quiet.

### 4.8 Bridge and companion (BRG) — M5

- BRG-1 (M). State out as newline-delimited JSON on a named pipe when a host is present, plus a latest-frame JSON file; commands in through a polled XML file; acks by request id (R§6).
- BRG-2 (M). The bridge exposes exactly the command registry and the state the Farm Board already computes. It adds no capability the player does not have in-game.
- BRG-3 (M). `docs/PROTOCOL.md` specifies frames, commands, acks and versioning before any client code is written.
- BRG-4 (M). Nothing leaves the machine. No network code in the mod (there cannot be: R§3.3) and the companion binds nothing beyond loopback.
- BRG-5 (M). The mod behaves identically when no companion is running.

### 4.9 Speech (SPK) — M5 and M6

- SPK-1 (M, M5). The companion speaks toasts, command confirmations and Farm Board summaries using each item's `speak` string, with a local CPU voice (R§7.4).
- SPK-2 (S, M5). "Read this": one click speaks whatever Taca element is under the pointer. Reading base-game menus depends on spike S10.
- SPK-3 (M, M5). "Say again" repeats the last utterance; speech rate and volume are adjustable; speech never overlaps itself.
- SPK-4 (M, M6). Voice commands: push-once-to-talk (a toggle, not a hold) → the existing local speech hub (R§7.2) → an intent matcher that accepts only valid commands for the current state (R§7.3) → the command registry.
- SPK-5 (M, M6). Below a confidence threshold, show the top two candidates as large icons to click. Never run a command from a low-confidence match.
- SPK-6 (S, M6). Each confirmed voice command is saved as a labelled clip in the speech project's bundle format for later model refinement (R§7.2). Local only, opt-in setting.

### 4.10 Compatibility (CMP)

- CMP-1 (M, M1). Detect other mods that override the same steering or camera functions (Mouse Steering, Vehicle Control Addon, Mouse Driving) and show one clear warning with what to disable; do not attempt to co-drive.
- CMP-2 (S, M6). Courseplay and AutoDrive jobs appear in "Working now" when they register as AI jobs.
- CMP-3 (M, M1). The mod requires no other mod.

---

## 5. Binding design decisions

Each is binding unless the product owner changes it in this file.

- **D1. Target: FS25, Windows, single-player.** FS25 has the built-in assists, an active ecosystem and a proven external bridge (R§2). `<multiplayer supported="false"/>` in v1.
- **D2. Pure-Lua mod through M4.** No external program is needed for the MVP. The companion arrives in M5 and is optional forever (BRG-5).
- **D3. One command registry** (R§8.1). No feature may call the game directly from UI or input code.
- **D4. No holds, chords, double-clicks, timed presses or drags** in any default interaction (R§1). A feature that cannot meet this is redesigned, not shipped with an exception.
- **D5. Reuse the game's assists** (R§8.3). Start and stop AI workers and steering assist through the game's own actions and job system.
- **D6. Engine access through adapters only.** `src/core/` is plain Lua with no engine globals and is unit-tested with `busted` under Lua 5.1. `src/engine/` holds thin adapters that are the only files allowed to touch game globals (R§4). This is also what keeps an FS22 backport possible.
- **D7. Verify before use.** No engine function is called unless found in the local game source, GDN LUADOC, the community LUADOC or a reference mod (R, "How to read this file"). Each adapter function carries a comment naming where it was verified.
- **D8. Licence: MIT, clean-room.** Code may be adapted from MIT sources with attribution. GPL-3.0, all-rights-reserved and unlicensed mods are read for technique only; no code is copied (R§9).
- **D9. Files only under `modSettings/FS25_Taca/` and the savegame folder.** Write with `io.open(..., "w")`; read with the engine XML API (R§3.3, R§3.14).
- **D10. Hook hygiene.** Every hook is recorded and restored on unload; every message-centre subscription is removed. Start-up is idempotent and can run from the first `update` (R§3.4).
- **D11. Stable layout.** Action Wheel and Farm Board positions never reorder on their own (ACT-3, BRD-5).
- **D12. Icon, short label, `speak` string for every element** (R§8.6). State is never shown by colour alone (R§8.7).
- **D13. Events over polling; budgeted scans** (R§8.5). Targets: under 0.5 ms average added frame time when idle; no single frame over 2 ms from field scanning.
- **D14. Safe by scope.** No command spends money, sells, deletes or resets (N5). The bridge and voice inherit that limit (BRG-2).
- **D15. Local only.** No network, no telemetry, no cloud speech. Voice data stays on the machine (BRG-4, SPK-6).
- **D16. "Seen working" is the bar.** A milestone is done when its checklist has been run in the game and its play test with the primary user has passed, not when tests are green.
- **D17. Keep personal details out of the repository.** Docs describe functional constraints only (R§1).
- **D18. Build-ahead mode (product owner, 2026-11-29).** The game is not yet installed on the dev PC, so the code for M0–M6 is written before any in-game check can run. Three rules keep that honest:
  1. A milestone has two states. **Built**: its code exists, the local gate is green (StyLua, Luau syntax, `busted`), every engine call cites an entry in `docs/engine/`, and an independent review has passed. **Accepted**: its §8 checklist and play test have passed in the game. Only *accepted* satisfies D16. Building M(n+1) on a merely *built* M(n) is allowed.
  2. A spike that cannot run is answered provisionally from the reference sources. Its result in `docs/spikes/` is marked "provisional — pending in-game run", names the fallback already chosen in §7, and lists the exact in-game check that settles it.
  3. When the game is installed, acceptance runs in milestone order starting at S1. A failed spike or checklist stops new feature work until the affected code is reworked.

---

## 6. Architecture

```
            mouse / keys            Action Wheel        Farm Board        console        (M5) bridge
                 │                       │                  │               │                 │
                 └──────────────┬────────┴──────────┬───────┴───────┬───────┘                 │
                                ▼                   ▼               ▼                         ▼
                         ┌──────────────────────────────────────────────────────────────────────┐
                         │                     Command Registry  (core)                         │
                         │      canRun · run · sequences · rate limit · reason codes            │
                         └───────────────┬──────────────────────────────────┬───────────────────┘
                                         ▼                                  ▼
                              State model (core)                    Engine adapters
                     attention · jobs · fields · fleet        Vehicle · Player · AI · Field ·
                              activity log                      Input · Camera · Storage · Sound
                                         ▲                                  │
                                         └──────── game events / reads ─────┘
```

### Repository layout

```
FS25_Taca/                 packed as the mod ZIP
  modDesc.xml
  icon_Taca.dds
  l10n/l10n_en.xml
  src/main.lua               loader, lifecycle, hook ledger
  src/core/                  CommandRegistry, Sequencer, AttentionModel, FieldAdvice,
                             FleetModel, ActivityLog, Strings, SettingsSchema
  src/engine/                VehicleAdapter, PlayerAdapter, AIAdapter, FieldAdapter,
                             InputAdapter, CameraAdapter, Storage, SoundAdapter
  src/control/               DriveMode, LookLatch, WalkLatch, ToolMode, vehicle specialization
  src/ui/                    Theme, ModeIndicator, ActionWheel, FarmBoard, Toasts,
                             VehiclePicker, ResumeCard, settings page
  src/diag/                  SelfTest, ConsoleCommands, StateDump, DebugOverlay
  assets/icons/  assets/sounds/
spec/                        busted specs for src/core
types/                       LuaLS stubs for engine classes (never shipped)
tools/                       dev.ps1: pack, deploy, launch, tail log, run TestRunner
companion/                   (M5+) Python companion
docs/                        RESEARCH.md, PRD.md, PROTOCOL.md (M5), adr/
CLAUDE.md                    written in M0 from §5 and §12 of this file
```

### Data kept

| Data | Where | When written |
|---|---|---|
| Settings, bindings hints | `modSettings/FS25_Taca/settings.xml` | On change |
| Tags, favourites, crews, activity log, mode state | `<savegame>/taca.xml` | With the game's save |
| Diagnostics | `modSettings/FS25_Taca/diag/` | On request |
| Bridge files (M5) | `modSettings/FS25_Taca/bridge/` | While running |

---

## 7. Milestones

M0–M4 deliver the mod. M3 is the MVP. M5–M6 add speech.

### M0 — Foundation and spikes

Set up the repository, tooling, CI and an empty mod that loads from a ZIP, then run the spikes that the design rests on. Each spike is a small throwaway mod or branch with a written result in `docs/spikes/`.

| Spike | Question | Pass condition | If it fails |
|---|---|---|---|
| S1 | Which `descVersion` does the installed game accept, and which game Lua sources are readable locally? (R§3.1, R§4) | Hello mod loads from a ZIP with icon; self-test block appears in `log.txt`; source location recorded | Use GDN LUADOC plus reference mods as the only API sources |
| S2 | Can mouse X be diverted from camera look to steering, and back, on one click, without fighting the game's own mouse tool control or steering assist? (R§3.8) | Steer, look, steer again in three vehicle types; no stuck input; assist engages and releases cleanly | Fall back to an on-screen steering target; revisit with product owner |
| S3 | Can the player be walked from a latch with no key held? (R§3.9) | Walk, turn, change pace, stop on foot for 60 s with one hand | Fall back to walking toward a clicked point, or defer on-foot to M4 |
| S4 | Can the game's own actions be raised from code reliably, including tap/hold ones? (R§3.7) | Each command in §4.1 fires and state reads back, on a tractor with a plough, a seeder, a trailer, and a combine | Replace failing commands with direct function calls, or drop them from v1 |
| S5 | Can a custom overlay take the mouse cleanly? (R§3.13) | Cursor shows; clicks hit the overlay only; closing restores the previous mode | Build the board as an in-game menu page instead |
| S6 | Do AI job messages arrive with usable typed reasons? (R§3.10) | Start and stop events logged with reason class for: finished, stopped by user, out of seed, tank full, blocked | Poll `getActiveJobs` and diff |
| S7 | What does scanning all owned fields cost? (R§3.11) | Full scan spread over frames stays inside D13 on the target PC | Scan only on board open, or lengthen cadence |
| S8 | Can a parked vehicle be sent to a distant field and start work from code? (R§3.10) | One reliable end-to-end run, twice | Ship BRD-4 without BRD-10 |
| S11 | Which mouse buttons can be bound, and can the wheel be owned by a mode? (R§3.2, R§3.6) | List of bindable buttons on the player's mouse; wheel captured without also zooming the camera | Adjust default bindings |
| S12 | How fast can the edit–run loop be? (R§4) | Documented one-command loop: pack → deploy → launch into a test save → tail log | Accept manual save selection |

S9 and S10 belong to M5 and are listed there.

### M1 — Command core and one-handed driving

Command registry, engine adapters for vehicle and input, Drive mode, speed by wheel, Look latch, mode indicator, settings page, diagnostics. First build the player can use: drive anywhere with one hand.

### M2 — On foot, Action Wheel, work sequences

Walk latch, Action Wheel with fixed positions, sequences ("Start work", "Stop work"), Tool mode, optional Smart click. The player can do a full field job, including getting out and attaching a tool, with one hand.

### M3 — Farm Board (MVP complete)

Attention model fed by AI job events and thresholds, Working now, Next up with field advice, toasts with sound cues, pause while open.

### M4 — Fleet organisation

Tags, favourites, crews, vehicle picker, resume card, activity log, UI scale, restore defaults, and BRD-10 if S8 passed.

### M5 — Bridge, companion and text-to-speech

Protocol document, bridge in the mod, Python companion skeleton, spoken toasts and confirmations, "Read this", "Say again".

| Spike | Question | Pass condition | If it fails |
|---|---|---|---|
| S9 | Do the pipe and file transports behave on the target PC as in R§6? | 30 minutes at 4 Hz, companion restarted twice, no silent stall | File transport only |
| S10 | Can the text of a focused or hovered base-game menu element be read from Lua? | Shop, contracts and help text readable on request | Companion reads the screen region near the pointer instead |

### M6 — Voice commands and polish

Voice through the existing speech hub, intent matching, low-confidence picker, clip capture, Irish option, Courseplay/AutoDrive awareness, TestRunner clean, FS22 backport assessment written up.

---

## 8. Acceptance criteria

Each milestone needs all four: CI green; self-test block clean in `log.txt`; the in-game checklist below run by the product owner; the play test passed by the primary user.

**M0**
- The mod ZIP loads in the installed game with no `Error:` or `Warning:` lines attributable to it.
- `tools/dev.ps1` packs, deploys, launches and tails the log in one command.
- CI runs `busted` and a StyLua check on every push.
- Every spike S1–S8, S11, S12 has a written result and a pass/fail; each failure has a chosen fallback recorded in this file.
- `CLAUDE.md` exists and restates §5 and §12.

**M1**
- With the keyboard untouched, the product owner drives a tractor from the farm to a named field and back using the mouse only.
- Wheel up and down moves through reverse, stop and forward; the vehicle holds each setpoint with no input.
- One click enters Look; the camera moves freely; the wheels hold their angle; one click returns to Drive.
- The mode indicator always matches the actual mode, and is readable in greyscale.
- The stop key stops the vehicle within the game's normal braking distance from any mode.
- With steering assist on, mouse movement does not disturb the line.
- Loading a save puts the player straight into Drive mode with no extra input.
- Every command in the Vehicle and Assists groups runs from the console and reads back the expected state.
- Leaving to the menu and reloading the save twice leaves exactly one set of hooks (checked in the self-test block).
- *Play test:* the primary user drives a lap of the farm and parks, one-handed, and says the mouse feel is comfortable or names what to change.

**M2**
- On foot, the product owner walks from the farmhouse to a parked tractor and enters it using the mouse only.
- The Action Wheel opens with one click; each slice is selectable by direction alone; clicks do not reach the game.
- The same command appears in the same slice across ten openings in the same context.
- "Start work" on a tractor with a folding seeder ends with the tool unfolded, lowered and on, cruise at work speed and steering assist engaged. "Stop work" reverses it.
- Forcing a failure (no seed) stops the sequence and names the failed step in plain words.
- Tool mode moves a front loader arm and bucket with no button held, and all axes stop on leaving the mode.
- *Play test:* the primary user attaches a plough and ploughs one pass with one hand, start to finish.

**M3**
- Stopping a worker by emptying its seeder produces a toast and a "Needs attention" card naming the vehicle and the reason within 2 seconds.
- A finished job produces a different, non-urgent notice.
- "Working now" matches the game's own worker list for three simultaneous jobs; "Stop" stops the right one.
- "Next up" shows a correct suggestion for a field at each of: ready to harvest, harvested, needs lime (when the save requires it), growing.
- Clicking a card's button puts the player in the right vehicle.
- No column ever shows more than 5 cards; nothing on the board needs typing.
- Opening the board during field work does not produce a visible stutter; measurements meet D13.
- *Play test:* from a cold load, the primary user finds out what needs doing and gets into the right vehicle without help.

**M4**
- A vehicle is tagged and nicknamed using pick-lists only, and the tag survives save and reload.
- Favourites lead the vehicle picker; a crew's vehicles show together.
- The resume card after reload names the last vehicle and last three activities correctly.
- UI scale 160% keeps every control on screen at 1080p.
- If S8 passed: "Send worker" from a Next up card starts the job, and the job appears in "Working now".
- *Play test:* the primary user tags three vehicles and switches between them using the picker.

**M5**
- `docs/PROTOCOL.md` exists before client code.
- With the companion running, every toast is spoken once, in order, without overlap.
- "Say again" repeats the last utterance; "Read this" speaks the Taca element under the pointer.
- Closing the companion mid-session changes nothing in the mod's behaviour; restarting it reconnects without reloading the save.
- A network capture shows no traffic from either program beyond loopback.
- *Play test:* the primary user plays a session with speech on and says whether it helps or gets in the way.

**M6**
- Twenty spoken commands from the recorded vocabulary are tried in-game; the right command runs, or the two-option picker appears, in every case. No wrong command runs.
- Frame rate with the speech hub active stays within an agreed margin of the baseline.
- Switching to Irish changes every Taca string without restarting the game.
- The mod passes the GIANTS TestRunner.
- An FS22 backport note lists which adapters would need rewriting and an effort estimate.

---

## 9. Risks and mitigations

| Risk | Mitigation |
|---|---|
| A game patch changes a hooked function | Adapters isolate engine calls (D6); the self-test names any missing function at load (DIA-1); pin the tested game version in the README |
| The mouse feel is wrong for the player | Feel is settings-driven (CTL-11); M1's play test is a gate; trackball or joystick support is an open question (§11) |
| Claude Code invents an API | D7; each adapter cites its source; the spike gate in M0 |
| GPL or unlicensed code leaks in | D8; reviewer check before each merge; no copy-paste from R§9's "ideas only" rows |
| Conflict with other control mods | CMP-1 detects and warns |
| The overlay swallows or leaks clicks | S5; ACT-6; mark mouse events as used (R§3.13) |
| Field scanning stutters | S7; D13; scan on demand |
| Remote worker start is unreliable | BRD-10 is conditional on S8 |
| Hooks stack across reloads | D10; M1 acceptance checks hook count |
| The speech hub and the game compete for one GPU | Measure in M6; fall back to CPU or a smaller model |
| Docs with personal details end up public | D17 |

---

## 10. Out of scope / future

- FS22 backport (assessed in M6).
- Multiplayer and dedicated-server support.
- Tablet or second-screen touch panel on the same bridge.
- Switch-scanning input for the Action Wheel.
- Conversational questions answered by a local language model over the bridge state.
- Head or eye tracking integration.
- ModHub release.

---

## 11. Open questions for the product owner

1. **Name.** Resolved 2026-11-28: Taca, mod id `FS25_Taca`.
2. **Input device.** Is the mouse comfortable for long sessions, and which hand uses it? Would a trackball, a joystick or a mouse with a thumb-button grid suit better? This sets the default bindings.
3. **Licence and repository.** Resolved 2026-11-28: MIT; a private repository under the company account first, made public only after a check against D17. The owner made it public on 2026-11-30; the check was done that day, after the fact (`TECHNICAL_DEBT.md`, TD-001).
4. **Game build.** Steam, GIANTS or Microsoft Store? This decides whether readable game Lua is on disk (S1). As of 2026-11-28 the game is not yet installed on the dev PC; it will be installed there before M0's spikes.
5. **Other mods in the player's saves.** Does the player use Courseplay, AutoDrive, Mouse Steering or Vehicle Control Addon today?
6. **GPU.** Does the game run on the same card as the speech hub?
7. **Third-party Claude skills.** Install the FS25 modding skill after review, or work from `RESEARCH.md` and local sources only (R§4)?
8. **Pause on board open.** Acceptable as the default, or does the player prefer the game to keep running?

Defaults if unanswered: mouse in the stronger hand with middle click for the wheel and right click for Look (both subject to S2 and S11); assume no readable game source; assume no other control mods; assume a shared GPU; no third-party skill; pause on.

---

## 12. Working rules for Claude Code

1. Read `RESEARCH.md` first. Follow the lookup order at its top before writing any engine call.
2. Do the milestones in order. A milestone is *accepted* only when it meets §8, including its play test. Under D18 the next milestone may be *built* on one that is built but not yet accepted; never describe a built milestone as done.
3. If a spike fails in the game, stop, write the result, and propose the fallback from the table. Do not improvise a third route silently. A spike that cannot run yet is recorded as provisional (D18).
4. Keep `src/core/` free of engine globals; add a spec for every core module.
5. One change per commit. No commented-out code. No copied code from GPL-3.0, all-rights-reserved or unlicensed mods.
6. After every in-game run, read `log.txt` and report every line with the `[Taca]` prefix at warning level or above, plus any `Error:` or `LUA call stack:` line.
7. You cannot see the game. Say plainly what you verified by test or log and what still needs a person to look at.
8. Never add a hold, chord, double-click, timed press or drag to a default interaction (D4).
9. Never put the player's name, age or medical details in code, comments, commits or docs (D17).
10. When this file and the code disagree, this file wins; change the file first if the decision should change.
