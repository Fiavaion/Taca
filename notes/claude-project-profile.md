# Project profile — bootstrap interview, 2026-11-28

Most answers were read from `docs/PRD.md` and `docs/RESEARCH.md`; four were asked directly.

| Tag | Answer | Source |
|---|---|---|
| Q-focus | Game script mod (closest: full-stack app / dev tool) | PRD §1 |
| Q-maturity | A — brand-new greenfield | Folder held only the two docs |
| Q-docs | A + B — PRD and research doc in repo | Sweep |
| Q-risk | B — balanced | Assumed from the owner's standing rules; stated at the plan gate, not objected to |
| Q-autonomy | C inside a phase, stop at each phase end | Same |
| Q-git | C — not configured; initialised at bootstrap | Checked |
| Q-done | The M3 primary scenario; M1 one-handed driving is the foundation gate | Asked |
| Q-tests | Deferred to M0: `busted` specs for `src/core/` plus CI are M0 deliverables; no code exists to test yet | PRD §7, §8 |
| Q-llm | D — no LLM in the mod. The later companion uses a local speech model, not an LLM | PRD §4.9 |

## Decisions from the grill

- **Name:** Taca, mod id `FS25_Taca` (the docs' working name "Giolla" was replaced throughout).
- **Game machine:** this PC; Farming Simulator 25 is not installed yet. It must be installed
  before any M0 spike.
- **Repository:** local git plus a private GitHub repo under the company account. Tracked
  files are written as if public, because the repo is meant to open later, after a check
  against PRD D17.
- **Success metric:** the M3 primary scenario (see `CLAUDE.md`).

## Scope chosen at the plan gate

Greenfield, docs-first: `CLAUDE.md`, one scoped rule (accessibility), continuity notes, git.
No project agents, skills, hooks, `.mcp.json` or commands — none met its criterion. Test
harness, CI and ADRs start in M0.

## Still open (PRD §11)

Input device and stronger hand; game build; other mods in the player's saves; shared GPU; third-party
FS25 Claude skill; pause on board open.
