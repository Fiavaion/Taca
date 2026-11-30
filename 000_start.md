# Start here on a new PC

For Claude Code on the PC this project has moved to. The user types one sentence: "Read
000_start.md and get this project running." Do the steps yourself; stop only for sign-ins,
admin rights and the decisions in §9. Then read `CLAUDE.md` and `notes/CURRENT_STATUS.md`.

## 1. Where things stand (2026-11-29)

- One branch, `main`, pushed to `origin` (a public repository). The commit that added this
  file and everything before it is on the remote. Nothing is paused mid-task.
- Milestones M0 to M6 are **built, none accepted**: nothing has run in the game. This PC is
  where that starts.
- Last gate: `tools\check.ps1` in Windows PowerShell 5.1, with a toolchain built from nothing
  by `tools\setup.ps1`, on the tree this file was committed with: busted 2382 pass / 0 fail /
  0 pending; StyLua clean; Luau 114 files, 0 failed; pytest 191 passed. CI gave the same
  counts on a clean runner (190 passed, 1 skipped there: no microphone).

## 2. Toolchain

| Tool | Version on the old PC | How it gets here |
|---|---|---|
| Git | 2.46 | already here if the clone exists; otherwise `winget install --exact --id Git.Git` |
| GitHub CLI | 2.81 | optional (`gh run list`): `winget install --exact --id GitHub.cli`, then the user runs `gh auth login` |
| Windows PowerShell | 5.1 | built in; every script runs in 5.1 and in 7 |
| Python | 3.11.9 | `tools\setup.ps1` (winget, 3.12, for this user) |
| gcc | 13.2 (MinGW-w64, UCRT) | `tools\setup.ps1` (winget, WinLibs); only used to build Lua |
| Lua, LuaRocks, busted | 5.1.5, 3.11.1, 2.3.0 | `tools\setup.ps1` |
| StyLua, Luau, pytest | 2.6.0, 0.748, 8.4.2 | `tools\setup.ps1` |

No environment variable is needed. `TACA_TOOLS` moves the tool folder (default `D:\Tools` on
a PC with a fixed D: drive, else `C:\Tools`); `TACA_GAME_EXE` names the game program if the
search does not find it.

## 3. Commands, in order

Windows blocks scripts by default: run each as
`powershell -ExecutionPolicy Bypass -File tools\<name>.ps1`.

| Command | Expect |
|---|---|
| `tools\setup.ps1` | `SETUP OK`. Needs the internet and a few minutes. The two winget installs (Python, gcc) have never run, because the old PC had both: if one fails, install it by hand and run the script again. The gcc that winget would bring (16.2) was tried from an unpacked copy and builds Lua and busted. It creates the tool folder: tell the user where. |
| `tools\check.ps1` | `GATE PASSED` with the counts in §1, in about two minutes. One companion test opens the microphone for half a second and skips itself when there is none: 190 passed, 1 skipped is also a pass. No test is known to be flaky. |
| `tools\reference.ps1` | `REFERENCE OK`: eleven public repositories, about 170 MB, into `.scratch\reference\`. Rule 1 in `CLAUDE.md` cannot be followed without them. |
| `tools\setup.ps1 -CheckOnly` | the "game" table names the game program and the game folder, and says whether the developer console is on |

## 4. Claude's own setup

- **Global configuration.** The rules in `~/.claude/CLAUDE.md` and the named agents
  (implement, verify, research, chore, scan-sonnet) live in the user's private configuration
  repository. If `~/.claude` on this PC is not a clone of it, ask the user for it and follow
  its README, "First-time setup". Without it, work inline; never use the built-in
  `general-purpose` agent.
- **Project memory.** There was none to bring.
- **`CLAUDE.local.md`** is not in git. Create it here and record: the game's build (Steam,
  GIANTS or Microsoft Store), its version, its install path, the tool folder, and the number
  of the test save. Spike S1 asks for the first three.
- **Git identity.** Commits use the account's GitHub no-reply address.
  `git log -1 --format="%an <%ae>"` shows the name and address; set both in this clone with
  `git config user.name` and `git config user.email` before the first commit.

## 5. What stayed on the old PC

Nothing that matters: `.scratch\reference\` (`tools\reference.ps1` fetches it again),
`.scratch\FS25_Taca.zip` (`tools\pack.ps1` builds it again) and `CLAUDE.local.md` (§4). There
are no secrets, no `.env` and no data files.

## 6. Standing rules from the earlier sessions

Most are in `CLAUDE.md`. These are easy to miss on this PC in particular:

- **This PC has real savegames.** Never load, copy over or edit one. Before the first run,
  look at which save slots are in use and agree a free slot with the user for the test save.
- **Three things here write outside the repository**, all at the user's request or with
  their yes: `tools\setup.ps1` (the tool folder, Python, gcc), `tools\dev.ps1` (the mod ZIP
  into the game's `mods` folder) and `tools\setup.ps1 -EnableConsole` (one word in the game's
  `game.xml`, after a backup copy). Ask before the third.
- **The first deploy on this PC is a build shipped to the player.** From then on the mod id
  and the saved-data identifiers are frozen (Change Boundaries in `CLAUDE.md`).
- **No personal details**, which includes whose PC this is. Write "the game PC".
- **A failed check stops the work** (rule 6): write the result into the spike's file, name
  the fallback, wait.
- **The repository is public.** Every tracked file and commit message is published: read
  rule 11 in `CLAUDE.md` before each commit. Pushing `main` is the agreed way of working;
  never force-push.
- **CI runs on every push to `main`** and first passed on 2026-11-30. A red run is a real
  failure: read it with `gh run view --log-failed` before the next change.
- **Pace:** one fix, one commit; targeted specs while fixing; the whole gate once per phase;
  one independent review per phase; stop and report at the end of each phase.

## 7. Next work, in order

1. The commands in §3, then report: what was installed, the gate result against §1, anything
   blocked. **Stop there until the user says to go on.**
2. `docs/FIRST-SESSION.md` from "Start the game once" onwards. After every run of the game,
   `tools\log.ps1`, and report what it prints. When you start `tools\dev.ps1` yourself, add
   `-NoTail`: without it the script follows the log until someone presses Ctrl+C.

## 8. If the mod does not load at all

That is the likeliest first result, since no line of it has met the game. Read the whole of
`tools\log.ps1`'s output and start from the first `Error:` line. `descVersion` is the first
suspect (spike S1).

## 9. Open decisions for the user

Listed under "Owner" in `notes/TODOs.md`: the 25 decisions in `docs/spikes/README.md`, the
open questions in `docs/PRD.md` §11, whether to rewrite the git history (TD-001), a fluent
reader for the Irish strings, the GIANTS TestRunner.
