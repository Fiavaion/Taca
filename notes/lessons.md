# Lessons ledger

Captured as they happen, never retrospectively. Tag the insight inline where it occurs
(`-- LESSON-{ARCH|BUG|PERF|API|UI|TEST|BUILD}-NNN: one-line summary`), and put the fuller entry
here.

Entry format:

```markdown
#### LESSON-BUG-001: <title>
**Problem:** observable symptom
**Root cause:** the real reason
**Fix:** what resolved it
**Prevention:** how to avoid it next time
**Location:** file:line · **Impact:** high/med/low
```

## Lessons

#### LESSON-API-001: A pipe write on the game's thread waits for the reader
**Problem:** Review of the bridge found the game could freeze if the companion stopped reading its pipe.
**Root cause:** The mod writes the pipe from the game's main thread, and a write waits while the pipe's buffer is full. The companion's reader thread also took a lock and wrote log lines, so a frozen console window stopped it reading.
**Fix:** The reader thread only reads and queues; another thread handles the lines. Each bridge step in the mod is guarded on its own.
**Prevention:** Any thread that drains something the game writes to does nothing else. PROTOCOL.md §2 states the rule; spike S9 step 8 checks it in the game.
**Location:** companion/taca_companion/pipe.py, FS25_Taca/src/bridge/Bridge.lua · **Impact:** high

#### LESSON-TEST-001: A test of "no network code" that only reads import lines proves little
**Problem:** The test passed for `importlib.import_module("socket")` and `ctypes.WinDLL("ws2_32")`, while the README claimed the program had no network code.
**Root cause:** A deny-list of import statements; every other way of loading a module went unseen.
**Fix:** An allow-list of modules per file and of library names, with a second test that feeds the checker the ways round it.
**Prevention:** For a safety claim, test with an allow-list and test the checker itself; word the claim as what the test really shows.
**Location:** companion/tests/test_no_network.py · **Impact:** high

#### LESSON-BUG-001: "nan", "inf" and "1e999" are numbers to tonumber
**Problem:** A bridge command could set the speed setpoint to NaN.
**Root cause:** `tonumber` accepts them, and `kph < 0` is false for NaN, so the range check let it through.
**Fix:** The bridge refuses a number that is not finite; the command checks `not (kph >= 0 and kph < math.huge)`.
**Prevention:** Write range checks in the positive form (`not (low <= x and x < high)`), which fails closed for NaN.
**Location:** FS25_Taca/src/bridge/Bridge.lua, FS25_Taca/src/commands/VehicleCommands.lua · **Impact:** med

#### LESSON-ARCH-001: An answer that was taken is not a command that ran
**Problem:** The protocol said a voice clip is kept "when the ack is ok", but the ack of `voice.heard` is ok even when the command it names is refused.
**Root cause:** One command wraps another, and the outer result was used as if it were the inner one. It surfaced only when the second side of the protocol was built.
**Fix:** A separate `confirmed` event names the command once it ran or was clicked.
**Prevention:** When a command carries another, give the inner outcome its own message. Build both ends of a protocol before calling either done.
**Location:** docs/PROTOCOL.md §6, FS25_Taca/src/bridge/Voice.lua · **Impact:** med

#### LESSON-BUILD-001: Shell heredocs change backslashes in patch scripts
**Problem:** A Lua pattern `"[^\128-\191]"` written through a Bash heredoc arrived as control characters and broke the file.
**Root cause:** The heredoc halved the backslashes before Python saw them.
**Fix:** Scripts that contain a backslash are written to the scratchpad as files, never passed through a heredoc.
**Prevention:** Same rule for any generated code with escapes; run the formatter and the syntax check straight after a patch.
**Location:** spec/support/fake_ports.lua · **Impact:** low

#### LESSON-PROC-001: "There is no such file" was said from a listing that hides dot-folders
**Problem:** The debt log and the status notes said the repository had no CI workflow. One had been committed in `fedc632` and GitHub had been refusing its runs.
**Root cause:** The claim was made from `ls`, which does not show `.github`, and nobody looked at the Actions tab after the first push.
**Fix:** The workflow was replaced with the approved one and the debt entry corrected.
**Prevention:** Before writing that something does not exist, ask git (`git ls-files <path>`), and after a first push look at `gh run list`.
**Location:** TECHNICAL_DEBT.md TD-002, .github/workflows/ci.yml · **Impact:** med

#### LESSON-BUILD-002: Windows PowerShell 5.1 stops a script when a tool's error text is redirected
**Problem:** `tools\setup.ps1` died at pip's first warning, and `tools\check.ps1` would have died at the first Lua syntax error instead of reporting it.
**Root cause:** With `$ErrorActionPreference = "Stop"`, 5.1 turns every redirected stderr line of a program into a terminating error, also when it is the caller that redirects. PowerShell 7 does not, so it passed there.
**Fix:** Tools are judged by exit code only, with the preference set to "Continue" around them and the exit code preset so that "nothing ran" is a failure.
**Prevention:** Try every script in `powershell` (5.1) as well as `pwsh`, once with `2>&1` on the call and once with a tool that fails.
**Location:** tools/setup.ps1 `Invoke-Step`, tools/check.ps1 · **Impact:** med

#### LESSON-TEST-002: Windows refuses a read while another thread renames over the file
**Problem:** A heartbeat test failed now and then with PermissionError.
**Root cause:** The test read `session.xml` at the instant the 10 ms heartbeat replaced it.
**Fix:** The test's read treats that error as "not yet" and tries again.
**Prevention:** Any reader of a file that is replaced by rename retries; the mod and the companion already do (PROTOCOL.md §3, §4).
**Location:** companion/tests/test_fsutil_session.py · **Impact:** low

#### LESSON-PROC-002: A "before going public" check that lives only in a debt log does not stop the repository going public
**Problem:** The repository was made public while `docs/PRD.md` and `docs/RESEARCH.md` still held personal details, and the notes held a private detail about the account. The check that should have come first (TD-001) was a line in a list.
**Root cause:** Visibility is changed on GitHub by a person, outside any session, so nothing reads the debt log at that moment. The debt was also allowed to wait "while the repo is private", though the profile said tracked files are written as if public.
**Fix:** The check was done the same day and rule 11 in `CLAUDE.md` now says the repository is public and what else counts as a personal detail. The old wording is still in the history.
**Prevention:** Do a publication check when the text is written, not before a later event. In a repository that may open, nothing private goes into a tracked file or a commit message, and no debt item may read "fine while private".
**Location:** TECHNICAL_DEBT.md TD-001, CLAUDE.md rule 11 · **Impact:** high

#### LESSON-PROC-003: The no-reply commit address is set per clone, so another clone published a personal address
**Problem:** Commit `d4c598d`, made in another clone during a sweep of several repositories, carries a personal email address as its author in a public repository.
**Root cause:** The no-reply address lives in this clone's local git config, which a clone does not copy. The other clone used whatever identity it had.
**Fix:** None yet: removing the address means rewriting history, which is the owner's decision (`notes/TODOs.md`).
**Prevention:** Set the identity in every new clone before the first commit (`000_start.md` §4), and have GitHub refuse the push: "Keep my email addresses private" with "Block command line pushes that expose my email" in the account's email settings.
**Location:** commit d4c598d, 000_start.md §4 · **Impact:** med
