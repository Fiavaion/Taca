# TODOs

Single source of truth for tasks. Milestone detail and acceptance criteria live in
`docs/PRD.md` §7 and §8; this file tracks only what is next.

## Backlog

### Owner
- Install Farming Simulator 25 on the dev PC; note the build (Steam / GIANTS / Microsoft Store).
- Answer the remaining open questions in `docs/PRD.md` §11 (input device and hand, other mods
  in his saves, shared GPU, third-party FS25 skill, pause on board open).

### M0 — foundation
- Install Lua 5.1, LuaRocks, `busted` and StyLua; confirm the commands in `CLAUDE.md` → Build & Test.
- Empty `FS25_Taca` mod: `modDesc.xml`, icon, `l10n`, `src/main.lua` with the self-test block (DIA-1, DIA-5).
- `tools/dev.ps1`: pack → deploy → launch → tail log.
- CI: `busted` and a StyLua check on every push (needs approval — `.github/` is a change boundary).
- `README.md` with the pinned tested game version.

### M0 — spikes (each: throwaway code in `spikes/`, result in `docs/spikes/`, ADR for the decision)
- S1 descVersion and readable game source.
- S2 mouse X to steering and back on one click.
- S3 walk latch on foot.
- S4 raising the game's own actions from code.
- S5 overlay takes the mouse cleanly.
- S6 AI job messages with typed reasons.
- S7 cost of scanning owned fields.
- S8 send a parked vehicle to a distant field.
- S11 bindable mouse buttons and wheel ownership.
- S12 speed of the edit–run loop.

## In Progress

## Ready for Review

## Done (recent, rolling)
- 2026-11-28 Bootstrap: git, private GitHub repo, `CLAUDE.md`, accessibility rule, notes, docs renamed to Taca.
