# Current Status

**Last updated:** 2026-11-28
**Phase / focus:** Bootstrap complete — M0 (foundation and spikes) not started
**Build:** none yet (no code)   **Tests:** none yet (no harness)

## What works right now
- [x] Repository, `CLAUDE.md`, accessibility rule and continuity notes are in place.
- [x] `docs/PRD.md` and `docs/RESEARCH.md` renamed to Taca / `FS25_Taca`.
- [ ] No mod code, no test harness, no CI, no dev-loop script.

## What's broken
- Nothing — there is nothing to break yet.

## Next 3 tasks (in order)
1. Install Farming Simulator 25 on this PC (owner) and record the build and install path.
2. M0 tooling: Lua 5.1 + `busted` + StyLua, empty `FS25_Taca` mod with icon and self-test
   block, `tools/dev.ps1`, CI.
3. M0 spikes, S1 first (descVersion and readable game source), then S2 (mouse X to steering) —
   S2 gates the most downstream work.

## Blockers
- The game is not installed on this PC. Every M0 spike needs it. Tooling, CI and
  `src/core/` work can start without it.

## Reference links
- Success metric / definition of done: @CLAUDE.md#success-metric
- Tasks: @notes/TODOs.md   ·   Lessons: @notes/lessons.md
- Requirements: `docs/PRD.md` (milestones §7, acceptance §8)   ·   Engine facts: `docs/RESEARCH.md`

<!-- Rewrite this whole file at /end. It is the restart package: the next session reads
this, not the chat history. Keep it to one page. -->
