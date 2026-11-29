# Spikes

A spike answers one question the design depends on (PRD §7, M0). Each file here holds the
question, the pass condition, the answer so far, the evidence, the check a person runs in
the game, and what happens if it fails.

**Status of every spike below: PROVISIONAL.** Farming Simulator 25 is not installed on the
development PC, so none has been run. The answers come from the game's decompiled Lua, the
LUADOC and reference mods (`docs/engine/*.md` gives file and line for each call). The code
was built on these answers under PRD D18 and ADR 0001; a milestone is *built*, not
*accepted*, until its spikes pass in the game. The mod's self-test block in `log.txt` lists
the spikes still pending.

| Spike | Question | Provisional answer | File |
|---|---|---|---|
| S1 | Which `descVersion`, which sources? | 114; no game Lua on disk yet | [S1](S1-package-and-sources.md) |
| S2 | Mouse steering and look on one click? | Yes, without a steering hook | [S2](S2-mouse-steering.md) |
| S3 | Walk from a latch? | Probably; the sign is inferred | [S3](S3-walk-latch.md) |
| S4 | Run the game's actions from code? | Mostly by direct calls instead | [S4](S4-commands.md) |
| S5 | Overlay takes the mouse cleanly? | Cursor and clicks yes; blocking the click from the game unknown | [S5](S5-overlay-mouse.md) |
| S6 | Worker stop reasons arrive typed? | Yes, by message class | [S6](S6-worker-messages.md) |
| S7 | Cost of scanning all fields? | One sample per field per call; real cost unknown | [S7](S7-field-scan-cost.md) |
| S8 | Send a parked vehicle to a field? | Not shown; "Send worker" stays off | [S8](S8-send-worker.md) |
| S9 | Do the pipe and the files work on the target PC? | Both are in a shipped MIT mod; untested here | [S9](S9-bridge-transport.md) |
| S10 | Can the game's own menus be read aloud? | Unknown; "Read this" covers Taca's screens only | [S10](S10-read-game-menus.md) |
| S11 | Which buttons, and who owns the wheel? | Right, middle and one side button; wheel by mouse events | [S11](S11-mouse-buttons.md) |
| S12 | How fast is the edit–run loop? | One command; auto-loading a save unconfirmed | [S12](S12-dev-loop.md) |

## How to run a check

1. `tools\dev.ps1` packs the mod, copies it to the game's `mods` folder, starts the game and
   follows the log. Load a **test save**, never a real one.
2. Open the developer console and use the Taca commands: `tacaCheck` (runs the built-in
   checks and logs PASS / FAIL / SKIP per item), `tacaList` (every command and whether it can
   run now), `tacaRun <id> [key=value]`, `tacaOverlay` (mode, mouse, steering axis, speed
   setpoint on screen), `tacaDump` (writes the state to `modSettings/FS25_Taca/diag/state.txt`).
3. Write the result into the spike's file under "Result": the date, the game version, PASS
   or FAIL, and what was seen. On a FAIL, stop and choose the fallback (CLAUDE.md rule 6).

## Decisions taken while building that the product owner should confirm

These follow from the evidence but change something the PRD says or leaves open.

1. **Attach, detach, tip, pipe, cover and camera use direct game functions, not raised
   input actions** (PRD §4.1 says "raised as the game's own input actions"). A reference mod
   found in the game that raising the tip action does nothing. See S4.
2. **"Save game" is not available.** No reference shows how a mod triggers a save, so the
   command answers "not supported" until an in-game check finds the call. It is listed on
   the "All actions" screen, dimmed, with that reason. See S4.
3. **Starting an AI worker costs wages.** PRD D14 says no command spends money. Starting a
   worker is the game's own hired-help function, which PRD §4.1 requires; Taca adds no other
   spending. Recorded here as the reading taken of D14.
4. **Settings live on Taca's own settings screen**, not as a page in the game's settings menu
   (CFG-1): adding rows to the game's menu has no verified call.
5. **The Farm Board does not pause the game by default** (`board.pause` is off): whether Taca's
   screens still update while the game is paused is unconfirmed. See S5.
6. **Stop has no default key yet** (CTL-3 asks for one that does not clash with a game
   default; the game's default key list is not available). Stop is on the mouse wheel (speed
   to zero) and is the largest Action Wheel slice. The player binds a key once in the controls
   menu until S11 names a free one.
7. **Default mouse buttons:** right = Look, middle = Action Wheel, first side button = Farm
   Board. The left button and the wheel are read directly and are not rebindable.
8. **"Show field on map" is not offered**: only a candidate call chain was found. A "Next
   up" card for a field that no parked vehicle can work therefore has no button; it only
   says what the field needs (BRD-4 asks for "go to a suitable vehicle, or show the field").
9. **Worker stop reasons with no clear meaning are shown as a plain "stopped"** rather than
   guessed (pallets full, unloading station full, field not owned and a few others).
10. **A save made in Look mode loads in Look mode.** PRD §6 lists the mode state among the
    saved data, while the M1 checklist says a load goes "straight into Drive". Look returns
    to Drive by itself after its idle time; Tool mode is always saved as Drive.
11. **"Send worker" has no button on a "Next up" card** while S8 is open (BRD-10 ships only if
    S8 passes). The command exists and answers "not supported"; the S8 check is run with
    the game's own "send to field" job and the result decides whether the adapter gets the
    call.
12. **While the game's own menu is open, Taca ignores every input, Stop included**, so the
    mouse wheel can scroll a menu list without changing the speed. Stop works under all of
    Taca's own screens.
13. **An "All actions" screen was added, and two Action Wheel slices changed for it.** The
    PRD allows two rings of eight slices (ACT-5), which cannot hold every command, and G3
    asks that the mouse alone reaches everything. The screen lists, in a fixed order, every
    command with no slice or mouse button of its own (get out, tool mode, cruise, reverse,
    camera, beacon, steering assist, time, pause, settings and others). It opens from the
    wheel: in a vehicle it took the slice of "Tool on" on the second ring ("Start work"
    turns the tool on, and "Tool on" is now on the new screen); on foot it took the slice of
    "Save game".
14. **An ordinary left click says nothing.** With smart click off, or with nothing in reach,
    the click goes to the game and no "Turned off" or "Nothing near" line is shown.
15. **Lime, weeds and fertiliser pick different machines.** A tool that takes lime is a
    spreader, one that takes herbicide is a sprayer, and manure spreaders and slurry tankers
    only fertilise. Before, a lime card could offer a manure spreader.
16. **"Read this" and "Say again" have no default button.** Each is an action the player
    binds once in the game's controls menu (`Taca: read this aloud`, `Taca: say again`). The
    second side button of the mouse is the natural home for "Read this", but its binding
    name could not be found in any reference, so it is not guessed (S11 settles it). "Say
    again" is also on the "All actions" screen; "Read this" cannot be, because the pointer
    has to stay on what is read.
17. **What is spoken.** Every notice; the name of a command the player ran; the reason a
    command could not run, in the words the hint bar shows; each step of a work sequence;
    the three Farm Board counts when it opens. Not spoken: speed steps, Stop, screens
    opening and closing, and the steps a sequence runs by itself. If that is too much or too
    little, it is one table in `Speech.lua`.
18. **Speech needs the companion program and the "Speak aloud" setting.** With either
    missing, the two speech commands are dimmed and answer "Turned off".
19. **"Listen" (voice commands) is in its place on the "All actions" screen, dimmed**, until
    the voice milestone is built.
