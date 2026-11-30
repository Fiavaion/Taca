# Current Status

**Last updated:** 2026-11-30 (session end: repository made public, personal details removed, CI green)
**Phase / focus:** M0 to M6 are *built*. None is *accepted*: nothing has run in the game (PRD D18).
The build is finished on the PC it was written on. Next is the game PC: `000_start.md` is the
arrival sheet.
**The repository is public** (owner, 2026-11-30): every tracked file and commit message is published.
**Build:** `tools\pack.ps1` → `.scratch\FS25_Taca.zip` (223 files)
**Gate:** `tools\check.ps1` (Windows PowerShell 5.1) `| uncommitted on 1ad96de, committed unchanged as 27316c1; only notes, TECHNICAL_DEBT.md and 000_start.md changed since | busted 2382 pass / 0 fail / 0 pending; StyLua clean; Luau 114 files, 0 failed; pytest 191 passed`
**CI:** `run 46504017353 (clean windows-2025 runner: setup, gate, pack) | 27316c1 | busted 2382 pass / 0 fail; Luau 114 files, 0 failed; pytest 190 passed, 1 skipped (no microphone); 223 files packed`. Run 46504840146 on `09a22cd` also passed.

## What exists
- [x] The mod: one-handed control, Action Wheel, Farm Board, fleet tags and favourites,
      settings, diagnostics, the bridge, speech lines, voice commands, Irish strings.
- [x] The companion program (`companion/`): speaks the mod's lines, records and matches
      voice commands through the local speech hub, keeps opt-in clips.
- [x] Every game call cited in `docs/engine/` (about 250 entries); every pure module has specs.
- [x] Independent reviews of M5, M6 and the new-PC scripts, each with its findings fixed in
      one pass.
- [x] Scripts for a new PC: `tools\setup.ps1` (toolchain, and a report of what the game loop
      will find), `tools\reference.ps1` (the cited reference repositories), `tools\log.ps1`
      (the report after a run), `tools\dev.ps1 -Launch` (finds the game by itself).
- [x] The order of work at the game: `docs/FIRST-SESSION.md`.
- [x] CI: runs on every push to `main` and every pull request; first green run 2026-11-30.
- [x] The check against PRD D17: no tracked file holds the player's age band, family
      relationship, gender, hardware or the speech project's name and figures.
- [ ] **Seen working in the game: nothing.** The Success Metric scenario has not been tried.

## Defects and gaps
- No known defect. The debt list (`TECHNICAL_DEBT.md`) is empty.
- Commits before `27316c1` still hold the wording the D17 pass removed, and earlier notes
  about the account. Rewriting history needs a force-push: the owner's decision.

## What is known to be unproven
- The twelve spikes in `docs/spikes/README.md` are all provisional. S2 (mouse steering) and
  S5 (overlay takes the mouse) decide whether the foundation holds.
- Voice has never met a real hub; the microphone was opened once, for under half a second.
- The Irish wording has not been read by a fluent speaker.
- In the new scripts: the two winget installs (Python, gcc) have never run; finding the game
  program, the developer-console switch and the log report have never met an installed
  game. Tried: the whole of `tools\setup.ps1` from nothing on a PC that had Python and gcc,
  on a GitHub runner, and the build with the gcc 16.2 that winget would bring.

## Next 3 tasks (in order)
1. On the game PC: clone, then "Read 000_start.md and get this project running" (toolchain,
   gate, reference repositories). Record the game's build and path in `CLAUDE.local.md`.
   Stop and report before the first run of the game.
2. `docs/FIRST-SESSION.md`: the test save in an empty slot, the first load, then the spikes
   in its order (S11, S2, S5, S3 first). Each failed check stops the work: write the result,
   propose the PRD fallback, wait.
3. Owner: decide whether to rewrite the git history, and go through the 25 decisions in
   `docs/spikes/README.md` ("Decisions taken while building").

## Blockers
- Nothing has run in the game, so no milestone can be accepted.

## Reference links
- Success metric / definition of done: @CLAUDE.md#success-metric
- Tasks: @notes/TODOs.md   ·   Lessons: @notes/lessons.md   ·   Debt: @TECHNICAL_DEBT.md
- Requirements: `docs/PRD.md` (milestones §7, acceptance §8)   ·   Contracts: `docs/ARCHITECTURE.md`
- Mod–companion contract: `docs/PROTOCOL.md`   ·   In-game checks: `docs/spikes/README.md`
- At the game: `docs/FIRST-SESSION.md`   ·   A new PC: `000_start.md`
- Personal details: `CLAUDE.md` rule 11, `docs/PRD.md` D17

<!-- Rewrite this whole file at /end. It is the restart package: the next session reads
this, not the chat history. Keep it to one page. -->
