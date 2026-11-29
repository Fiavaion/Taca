# S11 — Mouse buttons and the wheel

**Question.** Which mouse buttons can be bound, and can the wheel be owned by a mode?

**Pass condition.** A list of bindable buttons on the player's mouse; the wheel captured
without also zooming the camera.

**Status: PROVISIONAL — not run in the game.**

## Answer so far

| Input | Default | How |
|---|---|---|
| Main click | left button | read from mouse events; not rebindable |
| Speed up / down, pace on foot | mouse wheel | read from mouse events (buttons 4 and 5); also two unbound actions for keys |
| Look | right button | action `TACA_LOOK`, rebindable |
| Action Wheel | middle button | action `TACA_WHEEL`, rebindable |
| Farm Board | first side button | action `TACA_BOARD`, rebindable |
| Tool mode, Stop | none | actions `TACA_TOOL`, `TACA_STOP`; the player binds them once |

- The binding names for right, middle and the first side button are each used by a shipped
  mod. No name was found for a second side button.
- The game's default key list is not in any source on disk, so no key could be shown free.
  That is why Stop has no default key (CTL-3); it is always on the wheel and the Action Wheel.
- The camera's wheel zoom is switched off while the wheel sets speed (see S2).

Evidence: `docs/engine/control.md` section D; `docs/engine/shell-ui.md`, "Mouse button
numbers and wheel".

## In-game check

1. Controls menu: the seven Taca actions are listed with readable names; none shows a
   conflict marker. Note what the game already binds to the right, middle and side buttons.
2. Press each bound button on foot, in a vehicle, and on foot again: it works each time, once
   per press.
3. Roll the wheel in a vehicle: one speed step per notch, no zoom. In Look mode the wheel
   zooms as usual.
4. List the buttons on the player's mouse the game can bind (try each in the controls menu).
5. Pick a free key for Stop and record it here so it can become the default.

## If it fails

PRD fallback: adjust the default bindings.

## Result

Not run yet.
