# S9 — The bridge transport

**Question.** Do the pipe and file transports behave on the target PC as the research says?

**Pass condition.** 30 minutes at 4 state frames a second, the companion restarted twice, no
silent stall.

**Status: PROVISIONAL — not run in the game.**

## Answer so far

- The mod writes to a named pipe the companion hosts (`io.open(path, "w")`, write, flush),
  and reads two small XML files the companion writes, through the game's XML reader. This is
  the design a shipped MIT mod uses, which reports thousands of frames at 4 a second with no
  measurable cost.
- A write to a pipe whose reader has gone does not reliably fail on Windows. So the mod does
  not rely on write errors: the companion changes its session file every second, and the
  mod treats a new session id as a restart and opens the pipe again.
- Every state frame is also written to `state.json`, and events stay in the frame's `recent`
  list, so the companion can work from the files alone if the pipe never opens.
- With no companion the mod does one file-existence check every two seconds and nothing else.
- A pipe write waits while the pipe is full, and the mod writes on the game's own thread.
  The companion therefore reads the pipe on a thread that does nothing else (PROTOCOL.md
  §2). Step 8 below checks that a companion which stops anyway does not stop the game.
- Not known: whether the game's `io.open` accepts a pipe path on this PC and build, and
  connects to a pipe the companion opened in byte mode; what a state frame costs per frame
  here; whether the game's file write and the companion's read of the same file ever collide
  in a way a retry does not cover; whether the game's XML reader accepts the session and
  command files as the companion writes them (no XML declaration, and names with accented
  letters); whether the mod's update runs while the game's own menu is open.

Evidence: `docs/engine/shell-ui.md` section F; `docs/PROTOCOL.md`. Unit specs cover both
ends against stand-ins (`spec/bridge/`, `companion/tests/`).

## In-game check

1. Start the companion (`companion/README.md`), then load the test save. The companion's
   window says the mod connected. Switch "Speak aloud" on in Taca's settings.
2. Play for 30 minutes. Every notice is spoken once, in order, never two at once.
3. Close the companion mid-session: the game carries on exactly as before and `log.txt`
   gains no `[Taca]` warning. Start it again: within about five seconds notices are spoken
   again, without reloading the save. Do this twice.
4. Run `python -m taca_companion send vehicle.lights` in a second window while sitting in a
   tractor: the lights change and the command prints an "ok" answer. Run it on foot: it
   prints the refusal in words.
5. With `tacaOverlay` on, note whether the bridge line says "pipe" or "files". If it says
   "files" the pipe did not open on this PC: speech must still work (it then comes from
   `state.json`), and that result is recorded here.
6. With `tacaOverlay` on, compare the frame rate with the companion running and not running.
7. Run a network capture (for example Windows Resource Monitor, Network tab) for both
   programs for a few minutes: neither shows any connection.
8. Stall the companion while the game runs: select some text in its console window with the
   mouse and leave the selection for a minute, then press Esc; after that, suspend the
   process from Resource Monitor for a minute and resume it. The game must not freeze or
   stutter either time. If it does, the pipe is switched off (see "If it fails").
9. Open the game's own menu (Esc) for 20 seconds with the companion running, then close it.
   The companion's window must not report the mod gone and back; if it does, note it here:
   presence then needs a longer limit while a menu is open.
10. Run `python -m taca_companion send fleet.enter id=Móinéar`. There is no such vehicle, so
    the answer is a refusal in words; any answer at all shows that the game read a command
    file with an accented letter in it. No answer within a few seconds is the failure.

## If it fails

PRD fallback: file transport only. The mod already writes every frame to `state.json`; the
pipe is then switched off in the mod and the companion reads the file alone.

## Result

Not run yet.
