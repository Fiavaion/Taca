<#
.SYNOPSIS
    The in-game loop: pack -> copy to the game's mods folder -> launch -> tail log.txt.
.DESCRIPTION
      tools\dev.ps1                                  pack, deploy, tail the current log
      tools\dev.ps1 -GameExe "<path>\FarmingSimulator2025.exe" -Savegame 1
    -GameExe   launches the game after deploying. No install path is assumed.
    -Savegame  passes "-autoStartSavegameId N" so the game loads that savegame on start.
               The flag is seen only as a restart argument in two mods
               (docs/engine/shell-ui.md "Restart into a savegame", PARTIAL): check that it
               works on a cold launch, or pick the save by hand.
    -AllowMissingIcon  passes through to tools\pack.ps1.
    The log tail shows only "[Taca]", "Error:" and "LUA call stack:" lines (CLAUDE.md rule 7).
    Writes only into the repo's .scratch folder and the game's mods folder.
#>
param(
    [string]$GameExe = "",
    [int]$Savegame = 0,
    [switch]$AllowMissingIcon
)

$ErrorActionPreference = "Stop"
$gameUserDir = Join-Path $env:USERPROFILE "Documents\My Games\FarmingSimulator2025"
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
if ($Savegame -gt 0 -and -not $GameExe) {
    Write-Error "dev: -Savegame needs -GameExe"
    exit 1
}

& (Join-Path $PSScriptRoot "pack.ps1") -AllowMissingIcon:$AllowMissingIcon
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
