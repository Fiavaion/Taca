<#
.SYNOPSIS
    The in-game loop: pack -> copy to the game's mods folder -> launch -> tail log.txt.
.DESCRIPTION
      tools\dev.ps1                       pack, deploy, tail the current log
      tools\dev.ps1 -Launch               also start the game
      tools\dev.ps1 -Launch -Savegame 1   start it and ask it to load savegame 1
    -Launch    starts the game after deploying. The program is looked for in TACA_GAME_EXE,
               the Windows uninstall entries and the Steam libraries (tools\paths.ps1).
    -GameExe   starts this program instead of looking for one.
    -Savegame  passes "-autoStartSavegameId N" so the game loads that savegame on start.
               The flag is seen only as a restart argument in two mods
               (docs/engine/shell-ui.md "Restart into a savegame", PARTIAL): check that it
               works on a cold launch, or pick the save by hand.
    -NoTail    stops once the mod is deployed and the game started, without following the
               log: for a caller that cannot press Ctrl+C. tools\log.ps1 reads the log after.
    The log tail shows only "[Taca]", "Error:" and "LUA call stack:" lines (CLAUDE.md rule 7).
    Writes only into the repo's .scratch folder and the game's mods folder.
#>
param(
    [switch]$Launch,
    [string]$GameExe = "",
    [int]$Savegame = 0,
    [switch]$NoTail
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "paths.ps1")
$gameUserDir = Get-TacaGameUserDir
$modsDir = Join-Path $gameUserDir "mods"
$logPath = Join-Path $gameUserDir "log.txt"
$filter = '\[Taca\]|Error:|LUA call stack:'

if (-not (Test-Path -LiteralPath $gameUserDir)) {
    Write-Error "dev: $gameUserDir does not exist. Install Farming Simulator 25 and start it once, then run this again."
    exit 1
}
if ($GameExe -and -not (Test-Path -LiteralPath $GameExe)) {
    Write-Error "dev: game executable not found: $GameExe"
    exit 1
}
if ($Launch -and -not $GameExe) {
    $GameExe = Get-TacaGameExe
    if (-not $GameExe) {
        Write-Error "dev: FarmingSimulator2025.exe was not found. Pass -GameExe <path>, or set TACA_GAME_EXE."
        exit 1
    }
}
if ($Savegame -gt 0 -and -not $GameExe) {
    Write-Error "dev: -Savegame needs -Launch or -GameExe"
    exit 1
}

& (Join-Path $PSScriptRoot "pack.ps1")
if ($LASTEXITCODE -ne 0 -and $null -ne $LASTEXITCODE) { exit 1 }
$zipPath = Join-Path (Split-Path -Parent $PSScriptRoot) ".scratch\FS25_Taca.zip"

New-Item -ItemType Directory -Force -Path $modsDir | Out-Null
Copy-Item -LiteralPath $zipPath -Destination (Join-Path $modsDir "FS25_Taca.zip") -Force
Write-Host "deployed to $modsDir"

$launchedAt = $null
if ($GameExe) {
    $arguments = @()
    if ($Savegame -gt 0) { $arguments += @("-autoStartSavegameId", "$Savegame") }
    $launchedAt = Get-Date
    if ($arguments.Count -gt 0) {
        Start-Process -FilePath $GameExe -ArgumentList $arguments | Out-Null
    } else {
        Start-Process -FilePath $GameExe | Out-Null
    }
    Write-Host "launched $GameExe $($arguments -join ' ')"
}
if ($NoTail) { exit 0 }
if ($GameExe) {
    # The game overwrites log.txt on start: wait for the new one.
    $deadline = (Get-Date).AddMinutes(3)
    while (-not ((Test-Path -LiteralPath $logPath) -and (Get-Item -LiteralPath $logPath).LastWriteTime -gt $launchedAt)) {
        if ((Get-Date) -gt $deadline) {
            Write-Error "dev: no new log.txt within 3 minutes of launch"
            exit 1
        }
        Start-Sleep -Seconds 2
    }
}

if (-not (Test-Path -LiteralPath $logPath)) {
    Write-Error "dev: $logPath does not exist yet; start the game once"
    exit 1
}
Write-Host "tailing $logPath (Ctrl+C to stop)"
Get-Content -LiteralPath $logPath -Wait | Where-Object { $_ -match $filter }
