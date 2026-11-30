# Technical Debt Tracker

> Zero-tolerance project: this file should normally be near-empty. It exists to make any
> accepted deferral **visible and costed**, not to make debt routine. Core/foundation
> work is never deferred — it compounds 4–7× to fix later. `/start` reads this file and
> halts new feature work if any critical item is open.

## Active debt

| ID | Item | Deferred | Est. cost to fix | Impact | Critical path? |
|----|------|----------|------------------|--------|----------------|

## Deferral decision (fill in before accepting any deferral)

- **Item:** <what>
- **Is it core / user-facing / a foundation others build on?** If yes → **do not defer.**
- **Features that will be built on top:** <0–1 low risk · 2–5 document · 5+ high risk>
- **Cost now vs later:** <Nh now> vs <~Nh × (1 + 0.5 × phases_on_top) later>
- **Justification & mitigation:** <why, and how the risk is contained>

## Resolved debt (evidence required — never "tests pass" alone)

| ID | Resolved | Evidence (fix + verified-working check + no TODO left) |
|----|----------|--------------------------------------------------------|
| TD-001 | 2026-11-30 | The check against PRD D17 was done on the day the owner made the repository public, after the fact. Removed from `docs/PRD.md` and `docs/RESEARCH.md`: the age band, the family relationship, the owner's background, the speech project's name and its model figures, the PC's graphics card; the player is no longer referred to by gender in any tracked file. Check: `git grep` for each removed term finds nothing in the tracked files. Not undone: earlier commits still hold the old wording; rewriting history is the owner's decision (`notes/TODOs.md`). |
| TD-002 | 2026-11-30 | CI ran for the first time and passed: run 46504017353 on commit `27316c1`, a clean `windows-2025` runner. `tools\setup.ps1` built the toolchain (SETUP OK), `tools\check.ps1` passed (busted 2382 pass / 0 fail; Luau 114 files, 0 failed; pytest 190 passed, 1 skipped: the runner has no microphone), `tools\pack.ps1` packed 223 files and the ZIP was kept. GitHub had started no job while the repository was private; it started this one after the repository became public. |

<!-- A debt item is RESOLVED only with: the fix, a verified-working check (seen running
or user-confirmed), and no TODO/FIXME left in the area. Green tests are not sufficient —
across past projects tests passed while the real feature was broken. -->
