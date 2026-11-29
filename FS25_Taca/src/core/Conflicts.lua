-- CMP-1: spot other mods that fight Taca over steering and camera, so the player gets one
-- clear warning. Taca never tries to co-drive with them.

local Conflicts = {}

Conflicts.KNOWN = {
    { pattern = "mousesteering", stringId = "conflict.mousesteering" },
    { pattern = "vehiclecontroladdon", stringId = "conflict.vehiclecontroladdon" },
    { pattern = "mousedriving", stringId = "conflict.mousedriving" },
}

local OWN_NAME = "fs25_taca"

-- One result per loaded mod, sorted by name; the first matching pattern decides the text.
function Conflicts.check(loadedModNames)
    local found = {}
    local seen = {}
    if type(loadedModNames) ~= "table" then
        return found
    end
    for _, name in ipairs(loadedModNames) do
        local lowered = type(name) == "string" and string.lower(name) or nil
        if lowered ~= nil and lowered ~= OWN_NAME and not seen[name] then
            for index = 1, #Conflicts.KNOWN do
                local known = Conflicts.KNOWN[index]
                if string.find(lowered, known.pattern, 1, true) then
                    seen[name] = true
                    found[#found + 1] = { mod = name, stringId = known.stringId }
                    break
                end
            end
        end
    end
    table.sort(found, function(a, b)
        return a.mod < b.mod
    end)
    return found
end

Taca.Conflicts = Conflicts
