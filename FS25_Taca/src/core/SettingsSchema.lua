-- The one list of settings (CFG-1, CFG-2, CFG-6). The settings page, the storage adapter and
-- "Restore defaults" all read it. Every option is a discrete choice, so the page needs no
-- typing and no sliders (G3). Numeric choices are listed in ascending order.

local SettingsSchema = {}

local BOOL_LABELS = { "settings.off", "settings.on" }

local function bool(key, group, default)
    return {
        key = key,
        group = group,
        kind = "bool",
        default = default,
        choices = { false, true },
        stringId = "settings." .. key,
        choiceStringIds = BOOL_LABELS,
    }
end

local function choice(key, group, default, choices, labelCount)
    local labels = nil
    if labelCount ~= nil then
        labels = {}
        for index = 1, labelCount do
            labels[index] = "settings." .. key .. "." .. index
        end
    end
    return {
        key = key,
        group = group,
        kind = "choice",
        default = default,
        choices = choices,
        stringId = "settings." .. key,
        choiceStringIds = labels,
    }
end

SettingsSchema.DEFS = {
    choice("steer.sensitivity", "steer", 2, { 0.5, 1, 1.5, 2, 3, 4, 6 }),
    choice("steer.deadZone", "steer", 0.0004, { 0, 0.0002, 0.0004, 0.0008, 0.0016 }, 5),
    choice("steer.speedReduce", "steer", 0.5, { 0, 0.25, 0.5, 0.75 }, 4),
    choice("steer.autoCentre", "steer", 0, { 0, 0.25, 0.5, 1 }, 4),
    choice("speed.stepKph", "speed", 5, { 1, 2, 5, 10 }),
    choice("look.returnSec", "speed", 4, { 0, 2, 4, 6, 10 }, 5),
    choice("look.slowPct", "speed", 50, { 25, 50, 75, 100 }),
    choice("input.minIntervalMs", "input", 250, { 0, 150, 250, 400, 600 }, 5),
    bool("input.smartClick", "input", false),
    -- BRD-7 asks for "on". It ships off until an in-game check confirms that clicks still
    -- reach an overlay while the game is paused (docs/engine/shell-ui.md, open items);
    -- otherwise a paused board could not be closed.
    bool("board.pause", "board", false),
    choice("board.fuelLowPct", "board", 15, { 5, 10, 15, 20, 30 }),
    choice("board.fillLowPct", "board", 10, { 5, 10, 15, 20, 30 }),
    choice("board.grainFullPct", "board", 90, { 70, 80, 90, 95 }),
    choice("board.animalLowPct", "board", 20, { 10, 20, 30, 40 }),
    choice("board.damagePct", "board", 80, { 50, 60, 70, 80, 90 }),
    bool("toast.sound", "board", true),
    choice("ui.scalePct", "display", 100, { 100, 110, 120, 130, 140, 150, 160 }),
    choice("ui.language", "display", "en", { "en", "ga" }, 2),
    choice("diag.logLevel", "display", "warn", { "error", "warn", "info", "debug" }, 4),
    bool("speech.enabled", "speech", false),
    choice("speech.ratePct", "speech", 100, { 70, 85, 100, 115, 130 }),
    choice("speech.volumePct", "speech", 100, { 25, 50, 75, 100 }),
    bool("voice.enabled", "speech", false),
    bool("voice.saveClips", "speech", false),
}

local BY_KEY = {}
local GROUPS = {}
do
    local seen = {}
    for index = 1, #SettingsSchema.DEFS do
        local def = SettingsSchema.DEFS[index]
        BY_KEY[def.key] = def
        if not seen[def.group] then
            seen[def.group] = true
            GROUPS[#GROUPS + 1] = def.group
        end
    end
end

function SettingsSchema.get(key)
    return BY_KEY[key]
end

function SettingsSchema.groups()
    return Taca.Util.copy(GROUPS)
end

function SettingsSchema.byGroup(group)
    local out = {}
    for index = 1, #SettingsSchema.DEFS do
        if SettingsSchema.DEFS[index].group == group then
            out[#out + 1] = SettingsSchema.DEFS[index]
        end
    end
    return out
end

function SettingsSchema.defaults()
    local out = {}
    for index = 1, #SettingsSchema.DEFS do
        local def = SettingsSchema.DEFS[index]
        out[def.key] = def.default
    end
    return out
end

local function isNumeric(def)
    return type(def.choices[1]) == "number"
end

-- Returns the valid value for `def` that a stored value stands for, or nil if it stands for
-- none. Storage is XML attributes, so strings are converted first (CFG-2).
local function interpret(def, raw)
    if def.kind == "bool" then
        if type(raw) == "boolean" then
            return raw
        end
        if raw == "true" then
            return true
        end
        if raw == "false" then
            return false
        end
        return nil
    end
    if not isNumeric(def) then
        if Taca.Util.indexOf(def.choices, raw) ~= nil then
            return raw
        end
        return nil
    end
    local number = raw
    if type(raw) == "string" then
        number = tonumber(raw)
    end
    if type(number) ~= "number" or number ~= number then
        return nil
    end
    -- An inexact number snaps to the nearest choice; a tie goes to the lower one.
    number = Taca.Util.clamp(number, def.choices[1], def.choices[#def.choices])
    local best = def.choices[1]
    for index = 2, #def.choices do
        if math.abs(def.choices[index] - number) < math.abs(best - number) then
            best = def.choices[index]
        end
    end
    return best
end

-- Unknown keys are dropped and bad values fall back to the default. Never throws.
function SettingsSchema.coerce(stored)
    local out = SettingsSchema.defaults()
    if type(stored) ~= "table" then
        return out
    end
    for index = 1, #SettingsSchema.DEFS do
        local def = SettingsSchema.DEFS[index]
        local value = interpret(def, stored[def.key])
        if value ~= nil then
            out[def.key] = value
        end
    end
    return out
end

-- Position of `value` in the setting's choices, for a multi-option control; nil when the
-- value is not one of them.
function SettingsSchema.choiceIndex(key, value)
    local def = BY_KEY[key]
    if def == nil then
        return nil
    end
    return Taca.Util.indexOf(def.choices, value)
end

function SettingsSchema.choiceValue(key, index)
    local def = BY_KEY[key]
    if def == nil then
        return nil
    end
    return def.choices[index]
end

-- nil means the page shows the raw value.
function SettingsSchema.choiceLabelId(key, index)
    local def = BY_KEY[key]
    if def == nil or def.choiceStringIds == nil then
        return nil
    end
    return def.choiceStringIds[index]
end

-- One step along the choices, stopping at the ends; a bool just flips. A value that is not
-- a choice gives the default, so the page always lands on something valid.
function SettingsSchema.next(key, value, direction)
    local def = BY_KEY[key]
    if def == nil then
        return nil
    end
    if def.kind == "bool" then
        return value ~= true
    end
    local index = Taca.Util.indexOf(def.choices, value)
    if index == nil then
        return def.default
    end
    local step = (type(direction) == "number" and direction < 0) and -1 or 1
    return def.choices[Taca.Util.clamp(index + step, 1, #def.choices)]
end

Taca.SettingsSchema = SettingsSchema
