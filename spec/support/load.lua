-- Loads the mod's source files for specs, from the same manifest the game uses.
-- Run busted from the repository root.

local Load = {}

Load.ROOT = "FS25_Taca/"

local function loadGroup(name)
    local files = Taca.MANIFEST[name]
    assert(files ~= nil, "unknown manifest group: " .. tostring(name))
    for index = 1, #files do
        dofile(Load.ROOT .. files[index])
    end
end

-- Start from an empty `Taca` table so module-level state never leaks between specs.
function Load.fresh()
    _G.Taca = {}
    dofile(Load.ROOT .. "src/manifest.lua")
    return _G.Taca
end

-- Load every group up to and including `last`, in manifest order. The "engine" group needs
-- the fake engine installed first (spec/support/fake_engine.lua).
function Load.upTo(last)
    Load.fresh()
    for index = 1, #Taca.MANIFEST_ORDER do
        local name = Taca.MANIFEST_ORDER[index]
        loadGroup(name)
        if name == last then
            return _G.Taca
        end
    end
    error("unknown manifest group: " .. tostring(last))
end

-- Load only the named groups, in the order given. Engine specs use { "core", "engine" }: the
-- adapters depend on nothing in between.
function Load.groups(names)
    Load.fresh()
    for index = 1, #names do
        loadGroup(names[index])
    end
    return _G.Taca
end

function Load.core()
    return Load.upTo("core")
end

-- Capture log lines: returns a list that fills as the mod logs.
function Load.captureLog(level)
    local lines = {}
    Taca.Log.setSink(function(line)
        lines[#lines + 1] = line
    end)
    Taca.Log.setLevel(level or "debug")
    return lines
end

return Load
