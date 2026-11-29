# ADR 0001 — Build ahead of in-game acceptance

- Status: accepted (product owner, 2026-11-29)
- Recorded in: `docs/PRD.md` D18

## Context

The PRD gates every milestone on an in-game checklist and a play test (D16), and puts ten
spikes at the front of M0 because the design rests on engine behaviour nobody had verified.
Farming Simulator 25 is not yet installed on the development PC, so none of that can run. The
product owner asked for all of M0–M6 to be built now.

## Decision

Build the milestones in order without waiting for the game, and separate two states that the
PRD treated as one: a milestone is **built** when its code, unit tests, cited engine calls and
independent review are in place, and **accepted** only when its PRD §8 checklist and play test
pass in the game.

To make blind building as safe as it can be:

1. Every engine call is looked up in the reference sources first and recorded with evidence
   in `docs/engine/`. Code may call only what is recorded there.
2. All logic lives in pure Lua behind a ports interface (`docs/ARCHITECTURE.md`), so it is
   unit-tested without the game.
3. The engine adapters are exercised against a stand-in engine built from the same ledger.
   That proves the adapters match the ledger, not that the ledger matches the game.
4. The mod carries its own in-game checks (`tacaCheck`) and a load-time self-test block, so
   the first real run produces a log that says precisely what works.
5. Spikes are answered provisionally from the references and marked as such.

## Consequences

- A wrong assumption about the engine surfaces late, at first run, and may force rework of
  everything built on it. The riskiest are S2 (mouse steering), S3 (walk latch) and S5
  (overlay input capture); each has its PRD fallback noted in `docs/spikes/`.
- Nothing may be reported as done, working or verified on the strength of unit tests alone.
- When the game is installed, acceptance runs in order from S1 and a failure stops new work.
