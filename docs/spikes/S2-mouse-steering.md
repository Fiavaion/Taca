# S2 — Mouse steering and look

**Question.** Can mouse X be diverted from camera look to steering, and back, on one click,
without fighting the game's own mouse tool control or steering assist?

**Pass condition.** Steer, look, steer again in three vehicle types; no stuck input; the
assist engages and releases cleanly.

**Status: PROVISIONAL — not run in the game.**

## Answer so far

- **Steering needs no hook.** Taca calls `setSteeringInput(axis, true, <wheel device>)` once
  a frame, the same call the game uses for its own gyroscope steering. The game zeroes the
  input every frame, so stopping the calls hands steering back at once.
- **Look is gated, not replaced.** The camera's look callbacks and `zoomSmoothly` are
  wrapped; while Taca's flags say "the mouse steers", mouse look and wheel zoom are ignored,
  and controller look still works. In Look mode the wrappers pass straight through.
- **Steering assist.** While the assist steers, Taca sends no steering at all (CTL-13). The
  game cancels the assist on a jump of more than 0.1 in steering input after 2.5 s, which
  Taca never produces while the assist is on.
- **Mouse movement** is read from the game's four look axes (mouse only).

Evidence: `docs/engine/control.md` sections A, C and E, and "Relative mouse movement".

## Uncertain

- The scale of the mouse movement and the sign of the vertical axis.
- A camera that is already active when the mod starts keeps the game's own callback until
  the next camera switch.

## In-game check

In a tractor, a combine and a truck or car, with `tacaOverlay` on:

1. Move the mouse left and right: the wheels follow and hold when the mouse stops. The view
   does not turn. Rolling the wheel changes the speed setpoint and does not zoom.
2. Click Look (right button): the mouse turns the view, the steering angle holds. Leave the
   mouse still: after the set time Taca returns to Drive. Click Look again while looking:
   back to Drive at once.
3. Switch the steering assist on (`tacaRun assist.steer`): the mouse no longer steers, the
   assist holds its line. Switch it off: the mouse steers again.
4. Leave the vehicle: on foot the mouse looks around as usual; nothing keeps turning.
5. If the steering feels too quick or slow at default settings, note the value that feels
   right (Settings → steering).

## If it fails

PRD fallback: an on-screen steering target, and a decision by the product owner.

## Result

Not run yet.
