<#
.SYNOPSIS
    The report to read after every in-game run (CLAUDE.md rule 7), from the game's log.txt.
.DESCRIPTION
      tools\log.ps1         the report
      tools\log.ps1 -All    also every other [Taca] line
      tools\log.ps1 -Path <file>   the same report for a kept copy
    Prints the game's version lines, the self-test block, every [Taca] line at warning level
    or above, every "Error:" line, every "LUA call stack:" with the lines under it, and every
    "Warning" line that names the mod. The game overwrites log.txt on each start, so a copy is
    kept in .scratch\logs\. Writes only there.
#>
param(
    [switch]$All,
    [string]$Path = ""
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "paths.ps1")
$logPath = if ($Path) { $Path } else { Join-Path (Get-TacaGameUserDir) "log.txt" }
if (-not (Test-Path -LiteralPath $logPath)) {
    Write-Error "log: $logPath does not exist"
    exit 1
}

$written = (Get-Item -LiteralPath $logPath).LastWriteTime
$kept = $logPath
if (-not $Path) {
    $keepDir = Join-Path (Split-Path -Parent $PSScriptRoot) ".scratch\logs"
    New-Item -ItemType Directory -Force -Path $keepDir | Out-Null
    $kept = Join-Path $keepDir ("log-" + $written.ToString("yyyyMMdd-HHmmss") + ".txt")
    Copy-Item -LiteralPath $logPath -Destination $kept -Force
}
$lines = @(Get-Content -LiteralPath $kept)

function Write-Section([string]$Title, $Found) {
    $Found = @($Found | Where-Object { $null -ne $_ })
    Write-Host "== $Title ($($Found.Count)) =="
    $Found | ForEach-Object { Write-Host $_ }
}

Write-Host "$kept, written $($written.ToString('yyyy-MM-dd HH:mm:ss')), $($lines.Count) lines"
Write-Section "Game version" ($lines | Select-Object -First 40 | Where-Object { $_ -match 'Version|Farming Simulator' -and $_ -notmatch '\[Taca\]' })

$selfTest = @()
$inBlock = $false
foreach ($line in $lines) {
    if ($line -match '\[Taca\].*self-test begin') { $inBlock = $true }
    if ($inBlock) { $selfTest += $line }
    if ($line -match '\[Taca\].*self-test end') { $inBlock = $false }
}
Write-Section "Self-test block" $selfTest
Write-Section "[Taca] warnings and errors" ($lines | Where-Object { $_ -match '\[Taca\] (ERROR|WARN)' })
Write-Section "Error: lines" ($lines | Where-Object { $_ -match 'Error:' -and $_ -notmatch '\[Taca\]' })

$stacks = @()
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match 'LUA call stack:') {
        $stacks += $lines[$i..([Math]::Min($i + 12, $lines.Count - 1))]
        $stacks += "--"
    }
}
Write-Section "LUA call stacks, with the 12 lines under each" $stacks
Write-Section "Warning lines that name the mod" ($lines | Where-Object { $_ -match 'Warning' -and $_ -match 'FS25_Taca' })
if ($All) {
    Write-Section "Every other [Taca] line" ($lines | Where-Object { $_ -match '\[Taca\]' -and $_ -notmatch '\[Taca\] (ERROR|WARN)' })
}
