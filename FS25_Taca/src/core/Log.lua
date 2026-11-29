-- Leveled logging with the "[Taca]" prefix (DIA-5). Core never prints: the engine layer
-- installs the sink. With no sink, lines are dropped.

local Log = {}

Log.LEVELS = { error = 1, warn = 2, info = 3, debug = 4 }

local NAMES = { "ERROR", "WARN", "INFO", "DEBUG" }
local level = Log.LEVELS.warn
local sink = nil

function Log.setSink(fn)
    sink = fn
end

function Log.setLevel(name)
    local value = Log.LEVELS[name]
    if value == nil then
        return false
    end
    level = value
    return true
end

function Log.level()
    return NAMES[level]
end

local function emit(lineLevel, fmt, ...)
    if sink == nil or lineLevel > level then
        return
    end
    local message = tostring(fmt)
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, message, ...)
        if ok then
            message = formatted
        end
    end
    sink("[Taca] " .. NAMES[lineLevel] .. " " .. message)
end

function Log.error(fmt, ...)
    emit(1, fmt, ...)
end

function Log.warn(fmt, ...)
    emit(2, fmt, ...)
end

function Log.info(fmt, ...)
    emit(3, fmt, ...)
end

function Log.debug(fmt, ...)
    emit(4, fmt, ...)
end

-- A line that is always written, whatever the level: the load-time self-test block (DIA-1).
function Log.always(fmt, ...)
    local saved = level
    level = Log.LEVELS.info
    emit(3, fmt, ...)
    level = saved
end

Taca.Log = Log
