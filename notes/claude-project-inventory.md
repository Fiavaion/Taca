# Document inventory — swept 2026-11-28

The folder held two documents and nothing else (no code, no git, no `.claude/`).

| File | Type | Feeds | Key points |
|---|---|---|---|
| `docs/PRD.md` (was `PRD (4).md` in the root) | Requirements | Success metric, scope freeze, milestones, acceptance criteria | Three parts built in order: one-handed control, Action Wheel, Farm Board. Seventeen binding decisions (§5). Milestones M0–M6 with M3 as the MVP. Ten M0 spikes with pass conditions and fallbacks. Ten working rules for Claude Code (§12). Eight open questions (§11), two now resolved. |
| `docs/RESEARCH.md` (was `RESEARCH (3).md` in the root) | Research / prior art | Project context, engine facts, licence limits | Every technical claim is marked `[SRC]`, `[WEB]` or `[OPEN]`. Verified FS25 modding facts (§3), dev loop and tooling (§4), prior art and its gaps (§5), the external bridge design (§6), speech (§7), licences per source (§9), source list (§10). |

## Machine findings (read-only checks)

- Present: git, GitHub CLI (signed in), Python 3.11.
- Absent: Lua, LuaJIT, LuaRocks, `busted`, StyLua.
- Farming Simulator 25: no install found in the Steam libraries and no profile folder under
  Documents.
- Existing Claude setup in this folder: none, so no audit was needed.
