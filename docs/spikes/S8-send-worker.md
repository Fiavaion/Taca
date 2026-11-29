# S8 — Sending a parked vehicle to a field

**Question.** Can a parked vehicle be sent to a distant field and start work from code?

**Pass condition.** One reliable end-to-end run, twice.

**Status: PROVISIONAL — not run in the game. The feature is switched off.**

## Answer so far

The sources show that a field-work job can be created, validated and started from code.
Three things are not shown:

1. that the job builds its course around an arbitrary point inside the field;
2. that the vehicle drives itself to a distant field (a reference mod only starts field
   work when the vehicle is already on the field);
3. that the tools unfold, lower and switch on when it gets there.

So `ports.ai.canSendToField` is false, `worker.send` answers `not_supported`, and a "Next
up" card has no "Send worker" button (BRD-10 ships only if this spike passes). Starting a job
also starts the worker's wages.

Evidence: `docs/engine/state.md`, "Send a vehicle to a field point" (it holds the scripted
console run).

## In-game check

Run the console script from that ledger entry twice, on a tractor with a cultivator parked
at the farm and a field at least 500 m away: the job starts, the tractor reaches the field,
and the cultivator works it.

## If it fails

PRD fallback, as built: ship "Next up" without "Send worker".

## Result

Not run yet.
