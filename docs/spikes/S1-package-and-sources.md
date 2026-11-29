# S1 — Package and sources

**Question.** Which `descVersion` does the installed game accept, and which game Lua sources
are readable locally?

**Pass condition.** The mod loads from a ZIP with its icon; the self-test block appears in
`log.txt`; the source location is recorded.

**Status: PROVISIONAL — not run in the game.**

## Answer so far

- `descVersion="114"`, the highest any reference mod uses (Additional Inputs, VDTelemetry).
- `modDesc.xml` uses only elements and attributes seen in shipped mods. The package is
  checked by `spec/engine/package_spec.lua` (well-formed XML, every manifest file present,
  every action declared, bindings single buttons).
- The icon `icon_Taca.dds` is 512 × 512 DXT1 with mipmaps, written by `tools/make_icons.py`.
- No game Lua is on this PC. The API sources are the community LUADOC, a decompiled source
  index and the reference mods, all under `.scratch/reference/`.

Evidence: `docs/engine/shell-ui.md` section A and "Packing and deploy".

## In-game check

1. Install the game. Record its build (Steam, GIANTS or Microsoft Store) and version in
   `CLAUDE.local.md`.
2. Run `tools\dev.ps1 -Launch`. In the mod list Taca appears with its icon and can be switched on.
3. Load the test save. `log.txt` must contain `[Taca]` lines from `self-test begin` to
   `self-test end: OK`, with no `Error:` or `LUA call stack:` line.
4. Note the game version the log prints at the top; put it in `README.md` as the tested version.
5. Look for readable game Lua in the install folder (`dataS/scripts`); record the path or
   that there is none.

## If it fails

- The log names the `descVersion` it wants: set it and repack.
- No readable game source: keep using the LUADOC and reference mods (PRD fallback).

## Result

Not run yet.
