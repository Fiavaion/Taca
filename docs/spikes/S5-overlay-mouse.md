# S5 — An overlay that takes the mouse

**Question.** Can a custom overlay take the mouse cleanly?

**Pass condition.** The cursor shows; clicks hit the overlay only; closing restores the
previous mode.

**Status: PROVISIONAL — not run in the game.**

## Answer so far

- The cursor is shown and hidden with `g_inputBinding:setShowMouseCursor`. Closing a Taca
  screen hides it; the state found before Taca first touched it is restored on unload. When
  one of the game's own menus opens over a Taca screen, the screen closes and the cursor is
  left alone, on the expectation that the game hides it again when its menu closes.
- The pointer position and the left click come from the mod listener's `mouseEvent`, in the
  game's 0..1 units, converted to Taca's 1920-wide space.
- **Nothing found stops a click from also reaching the game.** While the cursor is shown the
  game does not use the mouse for looking, but a left click may still fire whatever the game
  binds to it.
- The Action Wheel does not show the cursor: it selects by the direction the mouse moves and
  the vehicle keeps its steering angle and speed while it is open (ACT-6).
- Whether `update`, `draw` and `mouseEvent` still arrive while the game is paused is not
  known. Taca's screens are written to work from `draw` and `mouseEvent` alone, and the
  board does not pause the game by default.

Evidence: `docs/engine/shell-ui.md` sections B, C and "Click capture".

## In-game check

1. In a tractor, open the Farm Board (side button or `tacaRun game.board`): the cursor
   appears; the mouse neither steers nor turns the view.
2. Click a card button: the action happens and **nothing else** does (no light, horn, tool
   or camera change in the game). Click empty space: nothing happens.
3. Close with the Close button, then again with the Look button: the cursor goes and the
   mouse mode is what it was before.
4. Open the game's own menu (Esc) while the board is open: the board closes and the game's
   menu works normally, with its cursor. Close the menu: no cursor is left on screen and the
   mouse steers again. Do the same with the Action Wheel open.
5. Open the Action Wheel while driving at speed: steering angle and speed hold, selecting
   by direction and clicking runs one command, and the click does nothing else.
6. Switch "Pause while the board is open" on in Taca's settings, open the board: it still
   fills in, buttons still work, and a notice still times out.

## If it fails

PRD fallback: build the board as a page in the game's own menu.

## Result

Not run yet.
