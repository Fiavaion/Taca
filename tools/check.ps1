<#
.SYNOPSIS
    The local gate: format check, Luau syntax check, the mod's unit tests, the companion's tests.
.DESCRIPTION
    Run from anywhere. Exits non-zero if any step fails.
      tools\check.ps1                 all four steps
      tools\check.ps1 -Spec spec\core run only matching specs (path or file); skips the companion
      tools\check.ps1 -Fix            reformat with StyLua first
    The tools are looked for under one folder: TACA_TOOLS if set, else D:\Tools on a PC with
    a fixed D: drive, else C:\Tools. tools\setup.ps1 installs them there.
#>
param(
    [string]$Spec = "",
    [switch]$Fix
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
Set-Location $repo

. (Join-Path $PSScriptRoot "paths.ps1")
$tools = Get-TacaTools
$luaBin = $tools.LuaBin
$stylua = $tools.StyLua
$luauCompile = $tools.LuauCompile
foreach ($tool in @($tools.Busted, $stylua, $luauCompile)) {
    if (-not (Test-Path -LiteralPath $tool)) {
        Write-Error "check: $tool is missing. Run tools\setup.ps1 (it installs the toolchain under $($tools.Root))."
        exit 1
    }
}

# From here on only tools run, each judged by its exit code. Windows PowerShell 5.1 would
# otherwise stop the script at a tool's first error line whenever the caller redirects it.
$ErrorActionPreference = "Continue"
$failed = @()

Write-Host "== StyLua =="
if ($Fix) { & $stylua FS25_Taca spec }
& $stylua --check FS25_Taca spec
if ($LASTEXITCODE -ne 0) { $failed += "stylua" }

Write-Host "== Luau syntax (the game's dialect) =="
$luaFiles = Get-ChildItem -Path FS25_Taca -Recurse -Filter *.lua
$luauBad = 0
foreach ($file in $luaFiles) {
    # Only the "Compiled ..." line is dropped; the compiler's error names the file and line.
    & $luauCompile --null $file.FullName | Out-Null
    if ($LASTEXITCODE -ne 0) { $luauBad++ }
}
Write-Host "$($luaFiles.Count) files, $luauBad failed"
if ($luauBad -gt 0) { $failed += "luau" }

Write-Host "== busted (Lua 5.1) =="
$env:PATH = "$luaBin;$env:PATH"
if ($Spec) { & $tools.Busted $Spec } else { & $tools.Busted }
if ($LASTEXITCODE -ne 0) { $failed += "busted" }

if (-not $Spec) {
    Write-Host "== companion (pytest) =="
    $python = Get-TacaPython
    if ($python) { & $python.Exe -m pytest companion -q } else { Write-Host "no Python 3.11 or newer: run tools\setup.ps1" }
    if (-not $python -or $LASTEXITCODE -ne 0) { $failed += "pytest" }
}

if ($failed.Count -gt 0) {
    Write-Host "GATE FAILED: $($failed -join ', ')"
    exit 1
}
Write-Host "GATE PASSED"
