<#
.SYNOPSIS
    Packs the FS25_Taca folder into .scratch\FS25_Taca.zip.
.DESCRIPTION
    modDesc.xml sits at the root of the zip and entry names use forward slashes
    (docs/engine/shell-ui.md "Packing and deploy"). Editor and doc files are left out, as
    fsTools' pack.py does. The game refuses a zip mod without its icon, so a missing icon
    fails the pack unless -AllowMissingIcon is given (for builds before the icon exists).
      tools\pack.ps1
      tools\pack.ps1 -AllowMissingIcon
    Prints the zip path and its entry list. Writes only into the repo's .scratch folder.
#>
param(
    [switch]$AllowMissingIcon
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$modDir = Join-Path $repo "FS25_Taca"
$scratch = Join-Path $repo ".scratch"
$zipPath = Join-Path $scratch "FS25_Taca.zip"

$modDescPath = Join-Path $modDir "modDesc.xml"
if (-not (Test-Path -LiteralPath $modDescPath)) {
    Write-Error "pack: $modDescPath is missing"
    exit 1
}
[xml]$modDesc = Get-Content -LiteralPath $modDescPath -Raw
$iconName = $modDesc.modDesc.iconFilename
if (-not $iconName) {
    Write-Error "pack: modDesc.xml names no iconFilename"
    exit 1
}
if (-not (Test-Path -LiteralPath (Join-Path $modDir $iconName))) {
    if ($AllowMissingIcon) {
        Write-Warning "pack: icon $iconName is missing; the game will refuse this zip until it exists"
    } else {
        Write-Error "pack: icon $iconName is missing (use -AllowMissingIcon for a test build)"
        exit 1
    }
}

# Same exclusions as fsTools src/fstools/pack.py (EXCLUDE_FILES, EXCLUDE_DIRS).
$excludeFiles = @("*.cmd", "*.sh", "*.py", "*.zip", "*.yml", "*.yaml", "*.blend", "*.obj", "*.fbx",
    "*.mel", "*.mb", "*.ma", "*.psd", "*.pdn", "*.ora", "*.xcf", "*.kra", "*.txt", "*.md",
    ".gitattributes", ".gitignore", ".editorconfig", ".DS_Store", "Thumbs.db", "LICENSE")
$excludeDirs = @(".git", ".svn", ".idea", ".vscode", ".mayaSwatches", "substance", "`$data")

$files = Get-ChildItem -LiteralPath $modDir -Recurse -File | Where-Object {
    $relative = $_.FullName.Substring($modDir.Length + 1)
    $parts = $relative -split "[\\/]"
    $skipDir = $false
    foreach ($part in $parts[0..($parts.Count - 2)]) { if ($excludeDirs -contains $part) { $skipDir = $true } }
    $skipFile = $false
    foreach ($pattern in $excludeFiles) { if ($_.Name -like $pattern) { $skipFile = $true } }
    -not $skipDir -and -not $skipFile
}

New-Item -ItemType Directory -Force -Path $scratch | Out-Null
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
$entries = @()
try {
    foreach ($file in ($files | Sort-Object FullName)) {
        $entryName = $file.FullName.Substring($modDir.Length + 1) -replace "\\", "/"
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file.FullName, $entryName) | Out-Null
        $entries += $entryName
    }
} finally {
    $zip.Dispose()
}

if ($entries -notcontains "modDesc.xml") {
    Write-Error "pack: modDesc.xml is not at the zip root"
    exit 1
}
Write-Host "packed $zipPath ($($entries.Count) files)"
$entries | ForEach-Object { Write-Host "  $_" }
