# TODOs

Single source of truth for tasks. Milestone detail and acceptance criteria live in
`docs/PRD.md` §7 and §8; this file tracks only what is next.

## Backlog

### Owner
- On the game PC: clone the repository and tell Claude "Read 000_start.md and get this
  project running". Note the game's build (Steam / GIANTS / Microsoft Store) and install path
  in `CLAUDE.local.md` there.
- Confirm or change the 25 decisions in `docs/spikes/README.md`.
- Answer the remaining open questions in `docs/PRD.md` §11 (input device and hand, other mods
  in the saves, shared GPU, third-party FS25 skill, pause on board open).
- Have a fluent speaker read the Irish strings (`FS25_Taca/src/core/strings/Ga*.lua`).
- Run the GIANTS TestRunner on `.scratch\FS25_Taca.zip` (needs a GDN account).
- Decide whether to rewrite the git history: the repository is public since 2026-11-30 and
  commits before the D17 pass still hold the wording it removed (TD-001, resolved). Commit
  `d4c598d` also carries a personal email address as its author. To stop that happening
  again from any clone, switch on "Keep my email addresses private" and "Block command line
  pushes that expose my email" in the GitHub account's email settings.
- Say whether "personalised speech model" (`docs/PRD.md` §1, `companion/README.md`) may stay
  in a public repository; the D17 pass kept it because the companion's design depends on it.

### In the game, in this order (each needs a person at the game)
The order, the set-up and what the test save needs are in `docs/FIRST-SESSION.md`.
- First load: `tools\dev.ps1 -Launch`, then `tools\log.ps1`: the self-test block and every
  `[Taca]` warning.
- Spikes S1 to S12, as listed in `docs/spikes/README.md`. S11, S2 and S5 first after S1.
- M0 and M1 checklists (PRD §8), then the M1 play test: farm to field and back, mouse only.
- M2 to M4 checklists; the M3 primary scenario is the Success Metric.
- M5: the companion with the game (S9 steps 1 to 10, S10).
- M6: twenty spoken commands, frame rate with the hub running, switching to Irish in a
  running game; the items under "M6: what still needs a person" in `docs/spikes/README.md`.

### After the first in-game results
- Fix what the spikes find, one spike at a time, with the PRD fallback where a spike fails.
- Tune from real use: steering sensitivity, the matcher's thresholds, the loudness that
  counts as speech, what is spoken and what is not.

## In Progress

## Ready for Review

## Done (recent, rolling)
- 2026-11-30 Repository made public by the owner; D17 pass done (TD-001); CI green for the
  first time (TD-002).
- 2026-11-29 Ready for the game PC: CI workflow replaced, `tools\setup.ps1`, `reference.ps1`,
  `log.ps1`, `dev.ps1 -Launch`, `docs/FIRST-SESSION.md`, `000_start.md`.
- 2026-11-29 M6 built: voice commands, Irish strings, FS22 backport note, root README.
- 2026-11-29 M5 built: bridge, companion program, speech; review findings fixed.
- 2026-11-29 M1 to M4 built: one-handed control, Action Wheel, Farm Board, fleet.
- 2026-11-29 M0 built: toolchain, gate script, loader, logging, strings, command registry.
- 2026-11-28 Bootstrap: git, private GitHub repo, `CLAUDE.md`, accessibility rule, notes, docs renamed to Taca.
