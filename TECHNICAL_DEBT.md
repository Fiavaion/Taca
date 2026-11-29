# Technical Debt Tracker

> Zero-tolerance project: this file should normally be near-empty. It exists to make any
> accepted deferral **visible and costed**, not to make debt routine. Core/foundation
> work is never deferred — it compounds 4–7× to fix later. `/start` reads this file and
> halts new feature work if any critical item is open.

## Active debt

| ID | Item | Deferred | Est. cost to fix | Impact | Critical path? |
|----|------|----------|------------------|--------|----------------|
| TD-001 | `docs/RESEARCH.md` needs a pass against PRD D17 before the repo is made public: §1 gives an age band for the primary user, §7.2 names a private repository and describes his hardware and speech model. | 2026-11-28 | 30 min | None while the repo is private; blocks going public | No |
| TD-002 | No CI. PRD §8 asks for "CI green" on every milestone, and `.github/` may not be created without the owner's approval. Until it exists the gate is `tools\check.ps1` run by hand on the dev PC; its result is recorded with the commit it ran on. The workflow would run the same four steps (StyLua, Luau syntax, `busted`, the companion's `pytest`) on every push. | 2026-11-29 | 1–2 h once approved | A push that breaks the gate is not caught until someone runs the script. No milestone can be called accepted without it. | Yes, for acceptance; not for building |

## Deferral decision (fill in before accepting any deferral)

- **Item:** <what>
- **Is it core / user-facing / a foundation others build on?** If yes → **do not defer.**
- **Features that will be built on top:** <0–1 low risk · 2–5 document · 5+ high risk>
- **Cost now vs later:** <Nh now> vs <~Nh × (1 + 0.5 × phases_on_top) later>
- **Justification & mitigation:** <why, and how the risk is contained>

## Resolved debt (evidence required — never "tests pass" alone)

| ID | Resolved | Evidence (fix + verified-working check + no TODO left) |
|----|----------|--------------------------------------------------------|
| | | |

<!-- A debt item is RESOLVED only with: the fix, a verified-working check (seen running
or user-confirmed), and no TODO/FIXME left in the area. Green tests are not sufficient —
across past projects tests passed while the real feature was broken. -->
