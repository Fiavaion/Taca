# Technical Debt Tracker

> Zero-tolerance project: this file should normally be near-empty. It exists to make any
> accepted deferral **visible and costed**, not to make debt routine. Core/foundation
> work is never deferred — it compounds 4–7× to fix later. `/start` reads this file and
> halts new feature work if any critical item is open.

## Active debt

| ID | Item | Deferred | Est. cost to fix | Impact | Critical path? |
|----|------|----------|------------------|--------|----------------|
| TD-002 | CI has never run. The workflow (`.github/workflows/ci.yml`, approved by the owner 2026-11-29) runs `tools\setup.ps1`, `tools\check.ps1` and `tools\pack.ps1` on a clean Windows runner, but GitHub starts no job for this account: "recent account payments have failed or your spending limit needs to be increased" (run 46283170655). Correction: an earlier workflow file had been in the repository since commit `fedc632` and was refused the same way; this entry used to say there was none. Until a run passes, the gate is `tools\check.ps1` run by hand, its result recorded with the commit it ran on. | 2026-11-29 | Owner: settle the account's Actions billing. Then one push; allow up to 1 h for differences between the runner and a PC (the runner's compiler and its sound devices have not been met) | A push that breaks the gate is not caught until someone runs the script. No milestone can be called accepted without a green run. | Yes, for acceptance; not for building |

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

<!-- A debt item is RESOLVED only with: the fix, a verified-working check (seen running
or user-confirmed), and no TODO/FIXME left in the area. Green tests are not sufficient —
across past projects tests passed while the real feature was broken. -->
