# Rule #0 — This file is the source of truth
Read this file first, every session. Hierarchy of truth (highest → lowest):
(1) this file, (2) the user's direct instructions, (3) `docs/PRD.md` and `docs/RESEARCH.md`,
(4) config files and code, (5) conversation summaries. On any conflict the higher wins. If the
user says you're wrong, re-read this file before arguing. If genuinely unsure, ask — never
guess, never assume. A design decision changes in `docs/PRD.md` first, then in code.

# Success Metric
- **The M3 primary scenario, seen working in the game with one hand:** from a cold load of the
  save, the primary user opens the Farm Board with one click, sees what needs doing, clicks a
  card to be put in the right vehicle, and does the field job (drive, look, "Start work")
  without ever using both hands at once and without typing.
- **Foundation gate before anything is built on it (M1):** drive a tractor from the farm to a
  field and back with the mouse only, keyboard untouched, and the primary user's play test passes.
- This is the gate — not feature count, not coverage %. Per-milestone checklists: `docs/PRD.md` §8.

# Project Overview
- Taca (mod id `FS25_Taca`) is a pure-Lua script mod for Farming Simulator 25 on Windows,
  single-player. It gives one-handed control (mouse steers, a click switches mouse mode), an
  Action Wheel of context-valid commands, and a Farm Board that keeps fields and AI workers on
  one glanceable screen. Speech and voice commands run in an optional companion program (`companion/`).
- Stack: Lua 5.1-compatible Luau inside the game sandbox; `busted` for core unit tests;
  StyLua for formatting; PowerShell for the dev loop.
- Requirements and binding decisions: `docs/PRD.md`. Background research: `docs/RESEARCH.md`.
  Module contracts: `docs/ARCHITECTURE.md`. Verified engine calls: `docs/engine/*.md`. All are
  large — read the section you need, not the whole file.

# Binding rules for this mod (digest of PRD §5 and §12 — the PRD holds the full wording)
1. **Never invent an engine function.** Lookup order, stop at the first hit: the game's own Lua
   on this PC → GDN LUADOC → the community LUADOC → a reference mod in RESEARCH §10. If none has
   it, write a spike. The verified calls, with evidence, are in `docs/engine/*.md`; an engine
   call with no entry there is not written.
2. **One command registry.** Every input (mouse, wheel, board, console, later the bridge)
   dispatches through it. UI and input code never call the game directly.
3. **Engine access through adapters only.** `src/core/` is plain Lua with no engine globals and
   has a spec for every module. Only `src/engine/` touches game globals, and each adapter
   function carries a comment naming where the call was verified.
4. **No holds, chords, double-clicks, timed presses or drags** in any default interaction. A
   feature that cannot meet this is redesigned, not shipped with an exception.
5. **Milestones in order; "built" is not "accepted" (PRD D18).** A milestone is *built* when
   its code, specs, cited engine calls and review are in place, and *accepted* only when its
   PRD §8 checklist and play test pass in the game. The next milestone may be built on a
   built one. Never call a built milestone done.
6. **A failed spike stops the work.** Write the result, propose the fallback from the PRD's
   table, and wait. Never improvise a third route silently. A spike that cannot run yet is
   written up as provisional, with the in-game check that settles it.
7. **You cannot see the game.** Say plainly what was verified by test or log and what still
   needs a person to look at. After every in-game run, read `log.txt` and report every
   `[Taca]` line at warning level or above, plus any `Error:` or `LUA call stack:` line.
8. **Hook hygiene.** Every hook is recorded and restored on unload; every message-centre
   subscription is removed; start-up is idempotent.
9. **Licence hygiene.** The project is MIT. Code may be adapted from MIT sources with
   attribution. GPL-3.0, all-rights-reserved and unlicensed mods are read for technique only —
   no code is copied (RESEARCH §9).
10. **Safe by scope, local only.** No command spends money, sells, deletes or resets. No
    network code, no telemetry.
11. **No personal details.** Never put the player's name, age or medical details in code,
    comments, commits, notes or docs. Describe functional constraints only. The repository
    is public: every tracked file and commit message is published. Family relationships,
    the PC's hardware and the speech project's name and figures are personal details too.
12. All user-facing text comes from the string table; every UI string has a `speak` variant.

# Build & Test
- Toolchain: Lua 5.1 + LuaRocks + `busted` (`lua51\`), StyLua (`stylua\`) and the Luau
  compiler, the game's dialect (`luau\`), under one folder: `TACA_TOOLS` if set, else
  `D:\Tools` on a PC with a fixed D: drive, else `C:\Tools`. `tools\setup.ps1` installs what
  is missing at pinned versions; `tools\setup.ps1 -CheckOnly` reports the toolchain and what
  the game loop will find (game program, game folder, developer console).
- **The gate, one command:** `tools\check.ps1` — StyLua check, Luau syntax check of every mod
  file, `busted`, then the companion's `pytest` (`python -m pytest companion -q` on its own). `tools\check.ps1 -Fix` reformats first. Scope a run with
  `tools\check.ps1 -Spec spec\core\Sequencer_spec.lua`.
- In-game loop: `tools\dev.ps1 -Launch` (pack → deploy → launch → tail log), then
  `tools\log.ps1` for the rule 7 report. The order of work at the game: `docs/FIRST-SESSION.md`.
- `tools\reference.ps1` fetches the reference repositories into `.scratch\reference\` at the
  commits `docs/engine/*.md` cites; they are not in git.
- CI (`.github/workflows/ci.yml`) runs `tools\setup.ps1`, `tools\check.ps1` and
  `tools\pack.ps1` on every push to `main` and every pull request.
- Mod code must be valid in both Lua 5.1 and Luau; `docs/ARCHITECTURE.md` §1 lists the rules.
- Game log: `My Games\FarmingSimulator2025\log.txt` in the Documents folder (which may be
  inside OneDrive; `tools\paths.ps1` asks Windows), overwritten on each launch.

# Testing
- Three layers: `busted` specs for `src/core/` (run by Claude); the self-test block and
  `[Taca]` log lines after an in-game run (read by Claude); the PRD §8 checklist and play test
  (run by people). Green specs alone never close a milestone.
- The release gate is the Success Metric scenario run in the game.

# Workflow Conventions
- Default posture: balanced risk — a clear plan and checkpoints for anything larger than a
  small diff; autonomous inside a phase, stop and report at each phase or milestone end.
- One change per commit, on `main` or a short-lived branch. No commented-out code.
- Spikes are throwaway: code in `spikes/`, the written result in `docs/spikes/`, the decision in
  an ADR. Spike code never becomes foundation.
- Scratch output (packed ZIPs, copied logs) goes in `.scratch/`, which is gitignored.

# Coding Guidelines (LLM-aware)
- Karpathy core (summary): Think before coding · Simplicity first · Surgical changes ·
  Goal-driven execution. Verification is the binding constraint — wire "done" to a runnable
  check, not a feeling.
- **Minimalism ladder — before writing code, walk it in order:** (1) does this need to exist? —
  if not, skip it (YAGNI); (2) does the stdlib do it? (3) a native platform feature — here, the
  game's own assists and actions? (4) an already-installed dependency? (5) can it be one line?
  (6) only then, the minimum that works. Never cut validation, error handling, security, or
  accessibility to be "minimal."
- **Reviewer mode** — after writing code, re-read your own diff as a senior reviewer who
  intends to reject it (bugs, over-engineering, scope creep, missing tests, AI-slop); fix
  what you find, *then* declare done. For risky or fan-out changes, escalate to a
  **fresh-context verifier sub-agent** that grades the diff against the acceptance criteria.
- Repo-specific: sandbox limits apply (no `os.time`, `goto`, `table.move`, sockets; file reads
  only through the engine XML API — RESEARCH §3.3). `run` never throws into the game loop;
  failures return a reason code. Log lines carry the `[Taca]` prefix and a level.

# Zero Technical Debt (non-negotiable)
- Delete old code; never comment it out. No dead code, no "just in case" branches, no
  parallel/duplicate code paths. Git is the backup.
- Fix debt the moment it appears; a deferred fix is still debt. An unresolved TODO in shipped
  code is debt. Red-flag phrases in core paths — "DEFERRED", "TODO Phase X", "TEMPORARY",
  "refactor later" — mean stop and fix, not build on top.
- Core/foundation work is never deferred (it compounds 4–7×). Any accepted deferral of a
  non-critical item is logged and costed in TECHNICAL_DEBT.md.
- Refactors leave the tree cleaner and remove the old path in the same change.
- If hitting a deadline would require taking on debt, say so and get a decision — never
  slip it in silently.

# Done means verified working
- A feature is done only when its real behaviour has been seen working in the game or
  user-confirmed, not because tests are green. Tests can pass while the feature is broken.
- Never build on a foundation feature that hasn't been verified working. Don't optimise
  for "% complete" or task count over verified behaviour.
- **Acceptance criteria up front.** Before building anything non-trivial, write the *checkable*
  criteria that define done and fix them before, not after. PRD §8 already holds them per
  milestone; a slice inside a milestone gets its own.
- **Grounded progress.** Before reporting progress, audit each claim against a tool result from
  this session; if it isn't verified, say so — never report work you can't point to.

# Scope & Dependencies
- In scope (product owner, 2026-11-29): M0–M6, built in order under PRD D18. Deferred:
  everything in PRD §10.
- Add a dependency only when it's needed right now for an in-scope feature. The mod itself
  requires no other mod.
- Anything user-facing: validate the UI with dummy data before building the model behind it.

# Change Boundaries
- **Never edit without explicit approval:** `.github/` (CI, once M0 creates it); `LICENSE`;
  the mod id `FS25_Taca` and the saved-data identifiers (`modSettings/FS25_Taca/`,
  `<savegame>/taca.xml` and their XML keys) once a build has shipped to the player; the
  binding decisions in `docs/PRD.md` §5.
- **Never do without asking:** change the repository's visibility; install a third-party
  Claude skill or mod tool; write files outside this repo, the game's `mods/` folder and
  `modSettings/FS25_Taca/`; touch the player's real savegames (use a dedicated test save).
- **Surgical scope:** for a change to one command, adapter or screen, edit only that file and
  its direct spec — do not touch shared code unless a *failing test* proves you must.
- Never commit secrets/credentials or personal details.

# Architecture Decision Records
- Every hard-to-reverse decision gets a short ADR in `docs/adr/` written before
  implementation. A decision a spike could overturn is marked "proposed — pending Spike S<n>".

# Model Selection Policy
- Not a project setting. Project specialists: none. Project exceptions: none.

# Dev & Bug-Fix Discipline
- **Build → test → commit, one change at a time.** One feature or fix per commit; no `wip`
  commits on main. Targeted specs while editing; the full suite once per phase gate. Full loop:
  Explore → Plan → Implement → reviewer mode → verify working → checkpoint.
- **Bug-fixing:** reproduce first; add a `[Taca]` log line or a state dump *before* reading
  lots of code. If you can't diagnose it in ~5 minutes, change strategy. Test the fix, then
  remove the scaffolding logging — no debt left behind.
- **"Completely broken" = assume multiple root causes.** Audit the whole chain (input →
  command → adapter → game state → read-back → UI), count expected vs actual at each step, fix
  all of them before declaring success.
- **Test the user workflow, not just classes.** The Success Metric path matters more than
  coverage %.
- **Refactors leave the tree cleaner**, with the old path deleted in the same change.
- **Isolate parallel/background agent work in a git worktree** — `main` stays clean and every
  change stays reversible.

# Token & Context Rules
- `@`-mention specific files/paths; read one PRD or RESEARCH section, not the whole file.
- `/context` to inspect · `/compact` (focused) after milestones · `/cost` before
  expensive phases.
- Don't paste `log.txt` — filter it for `[Taca]`, `Error:` and `LUA call stack:` first.
- Plan in plan mode, implement in small diffs, compact at each checkpoint.

# Scoped Rules
- `.claude/rules/accessibility.md` → `FS25_Taca/src/ui/**`, `FS25_Taca/src/control/**`,
  `FS25_Taca/l10n/**`: the one-handed, low-reading interaction rules every UI or input change
  must meet.

# Project Skills
- None.

# Slash Commands
- No project commands. Lifecycle and quality commands are global (`/start`, `/end`,
  `/release`).

# Session continuity, TODOs & lessons
- Fixed layout: ./notes/CURRENT_STATUS.md · ./notes/TODOs.md · ./notes/lessons.md ·
  TECHNICAL_DEBT.md · docs/adr/.
- Restart package: ./notes/CURRENT_STATUS.md (rewritten at every session end) is how the
  next session reloads context in one page — not the chat history. `/start` and `/end`.
- TODOs: single source of truth ./notes/TODOs.md. Tag inline `TODO[cl]:`. `/end` syncs.
- Lessons: tag insights inline as `LESSON-{CAT}-NNN:`; `/end` extracts them to
  ./notes/lessons.md. Capture as they happen, not retrospectively.
- **Fix the process, not the output:** when I make a mistake, write the correction into this
  file / a rule / a skill so it can't recur — never settle for a one-off fix.
