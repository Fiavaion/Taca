<#
.SYNOPSIS
    Gets a Windows PC ready for Taca: installs the toolchain the gate needs, then reports what
    the gate and the in-game loop will find.
.DESCRIPTION
      tools\setup.ps1                  install what is missing, then report
      tools\setup.ps1 -CheckOnly       report only; changes nothing
      tools\setup.ps1 -EnableConsole   switch the game's developer console on, then report
    The toolchain goes under one folder: TACA_TOOLS if set, else D:\Tools on a PC with a fixed
    D: drive, else C:\Tools. tools\check.ps1 looks in the same place. A tool already there is
    left alone.
    Fixed versions: Lua 5.1.5 (built from source by hererocks 0.25.1, which needs gcc),
    LuaRocks 3.11.1, busted 2.3.0, StyLua 2.6.0, Luau 0.748, pytest 8.4.2; from winget when
    missing, Python 3.12 and gcc 16.2 (WinLibs).
    Checked against a SHA-256 written in this file: the StyLua, Luau and LuaRocks downloads and
    hererocks. hererocks checks the Lua source itself. Not checked here: what LuaRocks fetches
    for busted (busted itself is at a fixed version, the rocks it needs are the newest), what
    pip fetches for pytest, and what winget installs.
    Writes under the tool folder and a temporary folder it removes, plus what pip (pytest) and
    winget (Python, gcc) install and the download cache LuaRocks keeps in the user profile.
    -EnableConsole sets <development><controls> to true in the game's game.xml, after copying
    the file to game.xml.taca-backup. The game must be closed.
    Exits non-zero when a tool the gate needs is still missing.
#>
param(
    [switch]$CheckOnly,
    [switch]$EnableConsole
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "paths.ps1")
if ($CheckOnly -and $EnableConsole) { throw "setup: -CheckOnly changes nothing and -EnableConsole edits game.xml; give one of them" }
$tools = Get-TacaTools

$downloads = @{
    StyLua   = @{
        Url    = "https://github.com/JohnnyMorganz/StyLua/releases/download/v2.6.0/stylua-windows-x86_64.zip"
        Sha256 = "fd13b4014e3b779c244bbc03f2c282e357f15bc526de6a6fa5ecbc447538313c"
    }
    Luau     = @{
        Url    = "https://github.com/luau-lang/luau/releases/download/0.748/luau-windows.zip"
        Sha256 = "072b06454fb0fa5c355a6aaae361a01c4d35d120a37d0fe4fd1a880a9ffebeab"
    }
    LuaRocks = @{
        Url    = "https://luarocks.github.io/luarocks/releases/luarocks-3.11.1-windows-64.zip"
        Sha256 = "c71dba3d03e12305e9ccd022c621c8869aba3d124d9249e214aed5c16f3682a3"
    }
}
$hererocksPin = "hererocks==0.25.1 --hash=sha256:43d5e9283588f83aeb703d6d9bc74249d2fa75126638699ca5fdfd1782f47909"
$bustedVersion = "2.3.0-1"
$pytestPin = "pytest==8.4.2"
$gccPackage = "BrechtSanders.WinLibs.POSIX.UCRT"
$gccVersion = "16.2.0-14.0.0-r3"
# The development block of game.xml up to the value of its <controls> entry, never past the
# block's end: other blocks have a <controls> entry of their own.
$consolePattern = '(<development>(?:(?!</development>)[\s\S])*?<controls>)\s*(true|false)\s*(</controls>)'

function Invoke-Step([string]$What, [scriptblock]$Run) {
    Write-Host "-- $What"
    # A step is judged by its exit code alone. Windows PowerShell 5.1 would otherwise stop at a
    # tool's first warning whenever the caller redirects error text. -1 stays if nothing ran.
    $ErrorActionPreference = "Continue"
    $global:LASTEXITCODE = -1
    # Out-Host: what the tool prints must not become part of a function's return value.
    & $Run | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "setup: '$What' failed (exit code $LASTEXITCODE)" }
}

function Get-PytestVersion($Python) {
    $text = ""
    try { $text = "$(& $Python.Exe -m pytest --version 2>$null)" } catch { return $null }
    if ($text -match 'pytest (\S+)') { return $Matches[1] }
    return $null
}

function Get-Download([hashtable]$Item, [string]$Target) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = "SilentlyContinue"
    Write-Host "-- download $($Item.Url)"
    Invoke-WebRequest -Uri $Item.Url -OutFile $Target -UseBasicParsing
    $actual = (Get-FileHash -LiteralPath $Target -Algorithm SHA256).Hash
    if ($actual -ne $Item.Sha256) {
        throw "setup: $($Item.Url) has SHA-256 $actual, expected $($Item.Sha256)"
    }
}

function Install-Python {
    Invoke-Step "install Python 3.12 (winget, for this user)" {
        winget install --exact --id Python.Python.3.12 --accept-source-agreements --accept-package-agreements --override "/quiet InstallAllUsers=0 PrependPath=1"
    }
    $python = Get-TacaPython
    if (-not $python) { throw "setup: Python was installed but cannot be found; open a new window and run this again" }
    return $python
}

# The folder of a gcc.exe, or $null. The folder winget unpacks WinLibs into comes first: it
# holds the real program, and it is not on the PATH of a window opened before the install.
function Find-Gcc {
    foreach ($packageRoot in @([IO.Path]::Combine($env:LOCALAPPDATA, "Microsoft\WinGet\Packages"), [IO.Path]::Combine($env:ProgramFiles, "WinGet\Packages"))) {
        $found = Get-ChildItem -Path ([IO.Path]::Combine($packageRoot, "$gccPackage*")) -Recurse -Filter gcc.exe -ErrorAction SilentlyContinue |
            Where-Object { $_.DirectoryName -like "*\mingw64\bin" } | Select-Object -First 1
        if ($found) { return $found.DirectoryName }
    }
    $onPath = Get-Command gcc -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($onPath) { return (Split-Path -Parent $onPath.Source) }
    return $null
}

function Install-Zip([hashtable]$Item, [string]$Folder, [string]$Work) {
    $zip = Join-Path $Work ([System.IO.Path]::GetFileName($Item.Url))
    Get-Download $Item $zip
    New-Item -ItemType Directory -Force -Path $Folder | Out-Null
    Expand-Archive -LiteralPath $zip -DestinationPath $Folder -Force
}

function Install-Lua($Python, [string]$Work) {
    $gccDir = Find-Gcc
    if (-not $gccDir) {
        Invoke-Step "install gcc $gccVersion (WinLibs, winget)" {
            winget install --exact --id $gccPackage --version $gccVersion --accept-source-agreements --accept-package-agreements
        }
        $gccDir = Find-Gcc
        if (-not $gccDir) { throw "setup: gcc was installed but cannot be found; open a new window and run this again" }
    }
    $env:PATH = "$gccDir;$env:PATH"

    $pins = Join-Path $Work "hererocks.txt"
    Set-Content -LiteralPath $pins -Value $hererocksPin -Encoding ASCII
    $hererocksDir = Join-Path $Work "hererocks"
    Invoke-Step "fetch hererocks" {
        & $Python.Exe -m pip install --quiet --disable-pip-version-check --no-deps --require-hashes --target $hererocksDir -r $pins
    }
    Invoke-Step "build Lua 5.1.5 into $($tools.LuaDir)" {
        & $Python.Exe (Join-Path $hererocksDir "hererocks.py") $tools.LuaDir --lua 5.1.5 --target mingw --downloads (Join-Path $Work "lua-source")
    }

    $rocksDir = Join-Path $Work "luarocks"
    Install-Zip $downloads.LuaRocks $rocksDir $Work
    Copy-Item -Path (Join-Path $rocksDir "luarocks-3.11.1-windows-64\*.exe") -Destination $tools.LuaBin -Force
    Invoke-Step "install busted $bustedVersion" {
        & (Join-Path $tools.LuaBin "luarocks.exe") --lua-dir $tools.LuaDir --tree $tools.LuaDir install busted $bustedVersion CC=gcc LD=gcc
    }
}

function Install-Toolchain {
    Write-Host "== Installing what is missing under $($tools.Root) =="
    $work = Join-Path ([System.IO.Path]::GetTempPath()) ("taca-setup-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    try {
        $python = Get-TacaPython
        if (-not $python) { $python = Install-Python }
        if (-not (Get-PytestVersion $python)) {
            Invoke-Step "install $pytestPin" { & $python.Exe -m pip install --quiet --disable-pip-version-check $pytestPin }
        }
        if (-not (Test-Path -LiteralPath $tools.StyLua)) {
            Install-Zip $downloads.StyLua (Split-Path -Parent $tools.StyLua) $work
        }
        if (-not (Test-Path -LiteralPath $tools.LuauCompile)) {
            Install-Zip $downloads.Luau (Split-Path -Parent $tools.LuauCompile) $work
        }
        if (-not (Test-Path -LiteralPath $tools.Busted)) { Install-Lua $python $work }
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Enable-Console([string]$GameXml) {
    if (-not (Test-Path -LiteralPath $GameXml)) { throw "setup: $GameXml does not exist; start the game once first" }
    if (Get-Process -Name "FarmingSimulator2025*" -ErrorAction SilentlyContinue) {
        throw "setup: close the game first; it rewrites game.xml when it exits"
    }
    $bytes = [System.IO.File]::ReadAllBytes($GameXml)
    $hasMark = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $encoding = New-Object System.Text.UTF8Encoding($hasMark)
    $text = [System.IO.File]::ReadAllText($GameXml, $encoding)
    if ($text -notmatch $consolePattern -or $Matches[2] -ne "false") {
        Write-Host "game.xml: no <development><controls>false</controls> found; nothing changed"
        return
    }
    $backup = "$GameXml.taca-backup"
    if (-not (Test-Path -LiteralPath $backup)) { Copy-Item -LiteralPath $GameXml -Destination $backup }
    [System.IO.File]::WriteAllText($GameXml, ([regex]$consolePattern).Replace($text, '${1}true${3}', 1), $encoding)
    Write-Host "game.xml: developer console switched on (the copy from before is $backup)"
}

function Get-ConsoleState([string]$GameXml) {
    if (-not (Test-Path -LiteralPath $GameXml)) { return "game.xml not found" }
    if ([System.IO.File]::ReadAllText($GameXml) -match $consolePattern) {
        if ($Matches[2] -eq "true") { return "on" }
        return "OFF: run tools\setup.ps1 -EnableConsole with the game closed"
    }
    return "no <development><controls> entry in game.xml"
}

function Test-Hub {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        return $client.ConnectAsync("127.0.0.1", 8231).Wait(500) -and $client.Connected
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

function Write-Row([string]$Name, [string]$Value) {
    Write-Host ("  {0,-18} {1}" -f $Name, $Value)
}

# Prints both tables. Returns the names of the gate's tools that are missing.
function Write-Report {
    $missing = @()
    Write-Host "== The gate (tools\check.ps1) =="
    Write-Row "tool folder" $tools.Root
    foreach ($item in @(@("busted", $tools.Busted), @("StyLua", $tools.StyLua), @("Luau", $tools.LuauCompile))) {
        if (Test-Path -LiteralPath $item[1]) {
            Write-Row $item[0] $item[1]
        } else {
            Write-Row $item[0] "MISSING ($($item[1]))"
            $missing += $item[0]
        }
    }
    $python = Get-TacaPython
    if ($python) { Write-Row "Python" "$($python.Version) ($($python.Exe))" } else { Write-Row "Python" "MISSING (3.11 or newer)"; $missing += "Python" }
    $pytest = if ($python) { Get-PytestVersion $python } else { $null }
    if ($pytest) { Write-Row "pytest" $pytest } else { Write-Row "pytest" "MISSING"; $missing += "pytest" }

    Write-Host "== The game (tools\dev.ps1) =="
    $userDir = Get-TacaGameUserDir
    $exe = Get-TacaGameExe
    $hasUserDir = Test-Path -LiteralPath $userDir
    Write-Row "game program" $(if ($exe) { $exe } else { "not found: pass -GameExe to tools\dev.ps1, or set TACA_GAME_EXE" })
    Write-Row "game folder" $(if ($hasUserDir) { $userDir } else { "not found ($userDir): start the game once" })
    if ($hasUserDir) {
        Write-Row "developer console" (Get-ConsoleState ([IO.Path]::Combine($userDir, "game.xml")))
        $deployed = [IO.Path]::Combine($userDir, "mods\FS25_Taca.zip")
        Write-Row "Taca in mods" $(if (Test-Path -LiteralPath $deployed) { (Get-Item -LiteralPath $deployed).LastWriteTime.ToString("yyyy-MM-dd HH:mm") } else { "not deployed yet (tools\dev.ps1 does it)" })
    }
    Write-Row "speech hub" $(if (Test-Hub) { "answering on 127.0.0.1:8231" } else { "not running (voice commands need it; nothing else does)" })
    return $missing
}

if ($EnableConsole) {
    Enable-Console ([IO.Path]::Combine((Get-TacaGameUserDir), "game.xml"))
} elseif (-not $CheckOnly) {
    Install-Toolchain
}
$missing = @(Write-Report)
if ($missing.Count -gt 0) {
    Write-Host "SETUP INCOMPLETE: $($missing -join ', ')"
    exit 1
}
Write-Host "SETUP OK"
