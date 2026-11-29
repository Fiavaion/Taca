# FS22 backport — assessment

Written for PRD §8 (M6): which parts of Taca would need rewriting to run in Farming Simulator
22, and roughly how much work that is. PRD N1 still stands: there is no FS22 version and none
is planned. This note is what a decision to change that would start from.

**How far to trust it.** No FS22 script source was read for this note: none is on this PC, and
the reference mods read for this project are their FS25 builds. What is said about Taca's own code
is measured from the repository. What is said about FS22 comes from RESEARCH §2 and from what
the FS25 evidence in `docs/engine/` shows to be new in FS25. Every FS22 statement below is
therefore a starting assumption to check, not a verified fact, and step 1 of any backport is
that check.

## What carries over unchanged

About 12,100 of the mod's 16,600 lines never touch the game: `src/core`, `src/commands`,
`src/control`, `src/ui`, `src/diag`, `src/bridge` and `src/app` reach it only through the ports
contract (`docs/ARCHITECTURE.md` §5). They are written to be valid Lua 5.1, which is what FS22
runs (RESEARCH §2), and the `busted` specs already run them on Lua 5.1. The companion program
and `docs/PROTOCOL.md` do not depend on the game version at all.

So a backport is a second `src/engine/` (about 4,500 lines in 18 files), a second
`modDesc.xml`, and a second set of in-game checks. Nothing above the ports would fork.

## The engine layer, file by file

"Carries" means the same calls are expected to exist, and each still has to be found in the
FS22 source before it is trusted. "Rewrite" means the FS25 evidence shows the code hangs on
something FS25 introduced or reorganised.

| File | Lines | Expectation for FS22 | Why |
|---|---|---|---|
| `AssistAdapter` | 163 | **Part has no counterpart** | The steering assist (GPS) and its guide lines are FS25 features; FS22 needs a mod for them (RESEARCH §2). The worker half is expected to carry. "Auto steer" and "Guide lines" would be dimmed with a reason, or would need another mod, which PRD CMP-3 rules out. |
| `PlayerAdapter` | 118 | **Rewrite** | The walk latch and "get in" run through `PlayerInputComponent`, part of FS25's player code. Spike S3 would be run again from nothing. |
| `InputAdapter` | 230 | **Rewrite the registration** | Taca's actions stay alive across the on-foot and vehicle contexts by appending to `registerGlobalPlayerActionEvents` on the same FS25 class. The actions and bindings in `modDesc.xml` are expected to carry; where to register them has to be found again. |
| `FieldsAdapter` | 188 | **Rewrite likely** | Field readings use the `FieldState` object and its maximum values. Whether FS22 has an equivalent single call is not known; if not, the scan is written against the density maps directly and spike S7 (cost) is measured again. |
| `FleetAdapter` | 270 | Carries, with checks | Vehicle list, fill units, damage and attached tools are long-standing vehicle code. How the mission holds its vehicle list has to be checked. |
| `VehicleAdapter` | 516 | Carries, with checks | Motor, lights, direction, cruise control and steering input are per-specialisation calls with a long history. Each of the calls in `docs/engine/control.md` is looked up again. |
| `ToolAdapter` | 784 | Carries, with checks | Lowering, folding, power take-off, pipes, covers, attach and detach. The largest file, and the one where a renamed function is most likely simply because it makes the most calls. |
| `CameraAdapter` | 101 | Carries, with checks | Mouse look and zoom go through `VehicleCamera`. |
| `AiAdapter` | 329 | Carries, with checks | The job system Taca reads was introduced with FS22, and Courseplay's own port notes say it moved to FS25 largely intact (RESEARCH §2). Stop reasons arrive as message classes, which are compared one by one. |
| `AnimalsAdapter` | 82 | Carries, with checks | Husbandry counts, food and water. |
| `GameAdapter` | 256 | Carries, with checks | Pause, time scale, game time, console commands, detecting other mods. |
| `RenderAdapter` | 199 | Carries, with checks | Filled rectangles, text and image overlays are engine drawing calls. |
| `SoundAdapter` | 51 | Carries, with checks | Menu sound cues; the cue names are checked. |
| `StorageAdapter` | 425 | Carries, with checks | Settings and the per-save file use the `XMLFile` class and the `modSettings` folder. |
| `BridgeAdapter` | 213 | **Unknown** | Needs `io.open` for writing inside the FS22 sandbox, on a file and on a pipe. Spike S9 is run again; the fallback (files only) is the same. |
| `Engine`, `EnginePorts`, `Mod` | 558 | Carries, with checks | Hooks, the message centre, the profile path and the mod's load and unload. `EnginePorts` is Taca's own table and does not change. |

Outside `src/engine/`: `modDesc.xml` gets FS22's `descVersion` and is otherwise expected to
carry; the icon and the string files carry.

## The work, in order

1. **Get the FS22 script source and build a second ledger.** The three files in
   `docs/engine/` hold about 250 entries. Each call Taca makes is looked up in the FS22
   source and marked found, renamed or missing. This is the step that turns the table above
   from expectation into fact, and it decides everything after it. *Two to three sessions.*
2. **Rewrite the four files marked above** (player, input registration, fields, and the
   assist decision), each behind the same port functions, with the engine stand-ins in
   `spec/support/engine/` given an FS22 variant. *Two to three sessions.*
3. **Adjust the files that carry** for whatever step 1 found renamed. *One to two sessions if
   the expectation holds; this is the figure most likely to grow.*
4. **Run every spike and every PRD §8 checklist again in FS22**, with a person at the game.
   This is the same in-game work the FS25 build still has ahead of it, done a second time.

That is five to eight working sessions of building, plus a full second round of in-game
acceptance. Step 1 can end the project early and cheaply: if the walk latch or the action
registration has no workable equivalent, the one-handed foundation (M1) does not hold in FS22
and nothing else is worth porting.

## What would be lost or changed

- No built-in steering assist or guide lines (see `AssistAdapter` above).
- Two trees to keep working. FS22's script interface is frozen, so its engine layer would
  need little upkeep once accepted, but every new Taca command that needs a new port function
  would be written and checked twice.

## Recommendation

Do not start before the FS25 build is accepted in the game: until then the ports contract
itself may still change, and a second engine layer would double the cost of each change. If
FS22 is wanted after that, do step 1 alone first and decide from its result.
