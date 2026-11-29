-- The one file the game loads (modDesc.xml extraSourceFiles). It creates `Taca`, loads every
-- other file in manifest order and hands over to the mod event listener. Only the game runs
-- this file, so it reads game globals at load time; nothing else in the mod does.

Taca = {}

-- shell-ui.md: g_currentModDirectory, g_currentModName (captured now: later they name
-- whichever mod loaded last)
local modDirectory = g_currentModDirectory
local modName = g_currentModName

Taca.MOD_DIRECTORY = modDirectory
Taca.MOD_NAME = modName

-- shell-ui.md: Detecting other mods (g_modManager:getModByName(name).version)
local modEntry = g_modManager ~= nil and g_modManager:getModByName(modName) or nil
Taca.MOD_VERSION = modEntry ~= nil and modEntry.version or nil

-- shell-ui.md: source(path, environment?)
source(modDirectory .. "src/manifest.lua")
for _, group in ipairs(Taca.MANIFEST_ORDER) do
    local files = Taca.MANIFEST[group]
    for index = 1, #files do
        source(modDirectory .. files[index])
    end
end

Taca.Mod.register()
