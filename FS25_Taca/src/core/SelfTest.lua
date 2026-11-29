-- The block written to the game log at load (DIA-1). One item per line and sorted lists, so
-- a person reading log.txt can diff two runs, and a spec can read the verdict.

local SelfTest = {}

local OK_LINE = "self-test end: OK"
local CHECK_LINE = "self-test end: CHECK"

local function text(value, fallback)
    if value == nil or value == "" then
        return fallback
    end
    return tostring(value)
end

local function sortedCopy(list)
    local out = {}
    for index = 1, #(list or {}) do
        out[index] = tostring(list[index])
    end
    table.sort(out)
    return out
end

-- "name (count): a, b" or "name (0): none".
local function listLine(name, list)
    local items = sortedCopy(list)
    local body = #items > 0 and table.concat(items, ", ") or "none"
    return string.format("%s (%d): %s", name, #items, body)
end

function SelfTest.build(info)
    info = info or {}
    local failures = info.failures or {}
    local conflicts = info.conflicts or {}
    local lines = {
        "self-test begin",
        "mod version: " .. text(info.modVersion, "unknown"),
        "game version: " .. text(info.gameVersion, "unknown"),
        "desc version: " .. text(info.descVersion, "unknown"),
        listLine("hooks", info.hooks),
        listLine("actions", info.actions),
        listLine("specializations", info.specializations),
        "commands: " .. tostring(info.commandCount or 0),
        string.format(
            "strings: %s (%s)",
            tostring(info.stringCount or 0),
            text(info.language, "unknown")
        ),
        "settings path: " .. text(info.settingsPath, "unknown"),
        listLine("failures", failures),
        listLine("conflicts", conflicts),
        listLine("open items", info.openItems),
    }
    local clean = #failures == 0 and #conflicts == 0
    lines[#lines + 1] = clean and OK_LINE or CHECK_LINE
    return lines
end

-- "%s" keeps a '%' inside a line from being read as a format code.
function SelfTest.write(lines)
    for index = 1, #lines do
        Taca.Log.always("%s", lines[index])
    end
end

-- The verdict is the last line, so the in-game check and the specs read what the log shows.
function SelfTest.passed(lines)
    return lines[#lines] == OK_LINE
end

Taca.SelfTest = SelfTest
