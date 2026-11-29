# S3 — Walking from a latch

**Question.** Can the player be walked from a latch with no key held?

**Pass condition.** Walk, turn, change pace and stop on foot for 60 s with one hand.

**Status: PROVISIONAL — not run in the game. This is the least certain control spike.**

## Answer so far

- While the walk latch is on, a function prepended to `PlayerInputComponent.update` calls the
  game's own handlers each frame: `onInputMoveForward(nil, -forward)` and, for the fastest
  pace, `onInputRun(nil, 1)`.
- The body of `update` is not in the sources on disk, so where the handlers' values are
  consumed, and the sign of "forward", are inferred from how the handlers store them.
- Entering the vehicle in range calls the game's own `onInputEnter()`.

Evidence: `docs/engine/control.md` section F.

## In-game check

On foot in the test save, with `tacaOverlay` on:

1. `tacaRun mode.walk`: the player walks forward with nothing held. If the player walks
   backwards, the sign is wrong: record it.
2. Turn with the mouse while walking.
3. Roll the wheel up twice: faster, then running. Roll down: slower, then standing.
4. Press Stop while walking: the player stands.
5. Walk for 60 s. Open and close the Farm Board while walking: the player stands while it
   is open.
6. Stand next to a tractor and click: the player gets in.

## If it fails

PRD fallback: walk toward a clicked point, or leave on-foot movement to the game and move
on-foot control to M4.

## Result

Not run yet.
