# S7 — Cost of scanning fields

**Question.** What does scanning all owned fields cost?

**Pass condition.** A full scan spread over frames stays inside PRD D13 on the target PC.

**Status: PROVISIONAL — not run in the game.**

## Answer so far

- One scan of one field is a fresh `FieldState` and one `update(x, z)` at the field's centre,
  the same pattern the game's own field manager uses, then the crop's own predicates
  (growing, ready, withered). It is one sample, not a walk over the field.
- `Taca.FieldScanner` scans a bounded number of fields per frame and refreshes the list on a
  slow timer, so opening the board never scans everything at once.
- The real cost of `FieldState:update` is not in the sources on disk.
- With Precision Farming loaded, lime and fertiliser advice is replaced by "see Precision
  Farming", because that mod keeps its own maps.

Evidence: `docs/engine/state.md` section B; `FS25_Taca/src/core/FieldScanner.lua`.

## In-game check

1. On a save with many owned fields (20 or more), show the frame rate and open the Farm
   Board: "Next up" fills in over a moment with no visible stutter.
2. Compare three fields' advice with the game's own field information panel: crop, growth
   stage, and whether lime, ploughing or weeding is asked for.
3. Switch the save's lime, ploughing and weed rules off in turn: the matching advice
   disappears.
4. A grass field ready to cut says "mow", not "harvest".

## If it fails

PRD fallback: scan only when the board opens, or lengthen the refresh time.

## Result

Not run yet.
