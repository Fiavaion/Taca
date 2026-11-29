<#
.SYNOPSIS
    The local gate: format check, Luau syntax check, the mod's unit tests, the companion's tests.
.DESCRIPTION
    Run from anywhere. Exits non-zero if any step fails.
      tools\check.ps1                 all four steps
      tools\check.ps1 -Spec spec\core run only matching specs (path or file); skips the companion
      tools\check.ps1 -Fix            reformat with StyLua first
    Tool locations default to D:\Tools and can be overridden with the environment variables
    TACA_LUA_BIN, TACA_STYLUA and TACA_LUAU_COMPILE.
#>
param(
    [string]$Spec = "",
    [switch]$Fix
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
Set-Location $repo

$luaBin = if ($env:TACA_LUA_BIN) { $env:TACA_LUA_BIN } else { "D:\Tools\lua51\bin" }
$stylua = if ($env:TACA_STYLUA) { $env:TACA_STYLUA } else { "D:\Tools\stylua\stylua.exe" }
$luauCompile = if ($env:TACA_LUAU_COMPILE) { $env:TACA_LUAU_COMPILE } else { "D:\Tools\luau\luau-compile.exe" }

$failed = @()

Write-Host "== StyLua =="
if ($Fix) { & $stylua FS25_Taca spec }
& $stylua --check FS25_Taca spec
if ($LASTEXITCODE -ne 0) { $failed += "stylua" }

Write-Host "== Luau syntax (the game's dialect) =="
$luaFiles = Get-ChildItem -Path FS25_Taca -Recurse -Filter *.lua
$luauBad = 0
foreach ($file in $luaFiles) {
    $out = & $luauCompile --null $file.FullName 2>&1
    if ($LASTEXITCODE -ne 0) {
        $luauBad++
        Write-Host $out
    }
}
Write-Host "$($luaFiles.Count) files, $luauBad failed"
if ($luauBad -gt 0) { $failed += "luau" }

Write-Host "== busted (Lua 5.1) =="
$env:PATH = "$luaBin;$env:PATH"
if ($Spec) { & "$luaBin\busted.bat" $Spec } else { & "$luaBin\busted.bat" }
if ($LASTEXITCODE -ne 0) { $failed += "busted" }

if (-not $Spec) {
    Write-Host "== companion (pytest) =="
    & python -m pytest companion -q
    if ($LASTEXITCODE -ne 0) { $failed += "pytest" }
}

if ($failed.Count -gt 0) {
    Write-Host "GATE FAILED: $($failed -join ', ')"
    exit 1
}
Write-Host "GATE PASSED"
