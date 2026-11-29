<#
.SYNOPSIS
    Shared by the tools scripts: where the toolchain, Python, the game and the game's folders are.
.DESCRIPTION
    Dot-source it. It defines functions only and changes nothing.
    Paths are joined with [IO.Path]::Combine, not Join-Path, which stops the script when the
    drive in a path is not connected (a Steam library on an unplugged disk, for example).
#>

# The folder that holds lua51\, stylua\ and luau\: TACA_TOOLS if set, else D:\Tools on a PC
# with a fixed D: drive, else C:\Tools.
function Get-TacaToolRoot {
    if ($env:TACA_TOOLS) { return $env:TACA_TOOLS }
    $driveD = [System.IO.DriveInfo]::new("D")
    if ($driveD.IsReady -and $driveD.DriveType -eq [System.IO.DriveType]::Fixed) { return "D:\Tools" }
    return "C:\Tools"
}

function Get-TacaTools {
    $root = Get-TacaToolRoot
    return @{
        Root        = $root
        LuaDir      = [IO.Path]::Combine($root, "lua51")
        LuaBin      = [IO.Path]::Combine($root, "lua51\bin")
        Busted      = [IO.Path]::Combine($root, "lua51\bin\busted.bat")
        StyLua      = [IO.Path]::Combine($root, "stylua\stylua.exe")
        LuauCompile = [IO.Path]::Combine($root, "luau\luau-compile.exe")
    }
}

# @{ Exe; Version } for a Python 3.11 or newer, or $null. A window opened before Python was
# installed does not have it on its PATH, so the PATH in the registry and the folder a
# per-user install goes to are looked in as well. Without Python, "python" is a Windows stub
# that only points at the Store; it prints no version and is passed over.
function Get-TacaPython {
    $folders = @($env:PATH -split ";")
    foreach ($scope in @("User", "Machine")) {
        $folders += @([Environment]::GetEnvironmentVariable("PATH", $scope) -split ";")
    }
    $folders += [IO.Path]::Combine($env:LOCALAPPDATA, "Programs\Python\Python312")
    foreach ($folder in $folders) {
        if (-not $folder) { continue }
        $text = ""
        try {
            $exe = [IO.Path]::Combine($folder.Trim('"'), "python.exe")
            if (-not (Test-Path -LiteralPath $exe)) { continue }
            $text = "$(& $exe --version 2>$null)"
        } catch {
            continue
        }
        if ($text -match '^Python (3\.(\d+)\.\d+)' -and [int]$Matches[2] -ge 11) {
            return @{ Exe = $exe; Version = $Matches[1] }
        }
    }
    return $null
}

# The game's folder in Documents (mods, log.txt, game.xml, savegames). Documents may be moved,
# for example into OneDrive, so Windows is asked where it is, as the companion does (paths.py).
function Get-TacaGameUserDir {
    return [IO.Path]::Combine([Environment]::GetFolderPath("MyDocuments"), "My Games\FarmingSimulator2025")
}

# The full path of FarmingSimulator2025.exe, or $null. Looked for in TACA_GAME_EXE, the Windows
# uninstall entries and the Steam libraries. The folder and file names are from fsTools
# src/fstools/config.py:91-101; none of it has met an installed game yet (docs/spikes S12).
function Get-TacaGameExe {
    $exeName = "FarmingSimulator2025.exe"
    $candidates = @()
    if ($env:TACA_GAME_EXE) { $candidates += $env:TACA_GAME_EXE }

    $uninstall = "Microsoft\Windows\CurrentVersion\Uninstall\*"
    $keys = @("HKLM:\SOFTWARE\$uninstall", "HKLM:\SOFTWARE\WOW6432Node\$uninstall", "HKCU:\SOFTWARE\$uninstall")
    foreach ($entry in (Get-ItemProperty -Path $keys -ErrorAction SilentlyContinue)) {
        if ($entry.DisplayName -like "Farming Simulator 25*" -and $entry.InstallLocation) {
            $candidates += [IO.Path]::Combine($entry.InstallLocation.Trim('"'), $exeName)
        }
    }

    $steam = (Get-ItemProperty -Path "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
    if ($steam) {
        $libraries = @($steam)
        $libraryList = [IO.Path]::Combine($steam, "steamapps\libraryfolders.vdf")
        if (Test-Path -LiteralPath $libraryList) {
            foreach ($line in (Get-Content -LiteralPath $libraryList)) {
                if ($line -match '^\s*"path"\s+"(.+)"\s*$') { $libraries += $Matches[1].Replace("\\", "\") }
            }
        }
        foreach ($library in $libraries) {
            $candidates += [IO.Path]::Combine($library, "steamapps\common\Farming Simulator 25\$exeName")
        }
    }

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) { return (Resolve-Path -LiteralPath $candidate).Path }
    }
    return $null
}
