# Current Status

**Last updated:** 2026-11-29
**Phase / focus:** M0 to M6 are *built*. None is *accepted*: nothing has run in the game (PRD D18).
**Build:** `tools\pack.ps1` → `.scratch\FS25_Taca.zip` (223 files)
**Gate:** `tools\check.ps1 | 73d1f8a (run before a wording-only edit of docs/PROTOCOL.md) | busted 2382 pass / 0 fail / 0 pending; StyLua clean; Luau 114 files, 0 failed; pytest 191 passed`

## What exists
- [x] The mod: one-handed control, Action Wheel, Farm Board, fleet tags and favourites,
      settings, diagnostics, the bridge, speech lines, voice commands, Irish strings.
- [x] The companion program (`companion/`): speaks the mod's lines, records and matches
      voice commands through the local speech hub, keeps opt-in clips.
- [x] Every game call cited in `docs/engine/` (about 250 entries); every pure module has specs.
- [x] Independent reviews of M5 and M6, each with its findings fixed in one pass.
- [ ] **Seen working in the game: nothing.** The Success Metric scenario has not been tried.
- [ ] CI (TD-002: `.github/` needs the owner's approval).

## What is known to be unproven
- The twelve spikes in `docs/spikes/README.md` are all provisional. S2 (mouse steering) and
  S5 (overlay takes the mouse) decide whether the foundation holds.
- Voice has never met a real hub; the microphone was opened once, for under half a second.
- The Irish wording has not been read by a fluent speaker.

## Next 3 tasks (in order)
1. Owner: install Farming Simulator 25 on this PC and record the build and install path in
   `CLAUDE.local.md`.
2. Run `tools\dev.ps1`, load a test save, read the self-test block in `log.txt`, then work
   through the spikes in the order in `docs/spikes/README.md` (S1 first, then S2 and S5).
   Each failed spike stops the work: write the result, propose the PRD fallback, wait.
3. Owner: go through the 25 decisions in `docs/spikes/README.md` ("Decisions taken while
   building") and confirm or change each.

## Blockers
- The game is not installed, so no milestone can be accepted.
- `.github/` (CI) needs approval before it is created.

## Reference links
- Success metric / definition of done: @CLAUDE.md#success-metric
- Tasks: @notes/TODOs.md   ·   Lessons: @notes/lessons.md   ·   Debt: @TECHNICAL_DEBT.md
- Requirements: `docs/PRD.md` (milestones §7, acceptance §8)   ·   Contracts: `docs/ARCHITECTURE.md`
- Mod–companion contract: `docs/PROTOCOL.md`   ·   In-game checks: `docs/spikes/README.md`

<!-- Rewrite this whole file at /end. It is the restart package: the next session reads
this, not the chat history. Keep it to one page. -->
