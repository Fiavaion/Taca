-- JSON encoder only: diagnostics now (DIA-3) and the bridge later. The output is deterministic
-- (sorted keys) so two runs can be diffed.

local Json = {}

local MAX_DEPTH = 32

-- The marker is a metatable, so no field can leak into the encoded output.
local ARRAY = {}

local ESCAPES = {
    ['"'] = '\\"',
    ["\\"] = "\\\\",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
    ["\t"] = "\\t",
}

-- An empty table that encodes as `[]` instead of `{}`.
function Json.array()
    return setmetatable({}, ARRAY)
end

local function escapeChar(char)
    local byte = string.byte(char)
    -- %c also matches DEL (0x7f), which JSON allows unescaped; keep it as is.
    if byte == 127 then
        return nil
    end
    return ESCAPES[char] or string.format("\\u%04x", byte)
end

local function encodeString(text)
    return '"' .. string.gsub(text, '[%c"\\]', escapeChar) .. '"'
end

local function encodeNumber(value)
    if value ~= value or value == math.huge or value == -math.huge then
        return "null"
    end
    if value == math.floor(value) then
        if value == 0 then
            return "0"
        end
        return string.format("%.0f", value)
    end
    local text = string.format("%.6f", value)
    text = string.gsub(text, "0+$", "")
    text = string.gsub(text, "%.$", "")
    if text == "-0" then
        return "0"
    end
    return text
end

-- An array has exactly the keys 1..n with n >= 1. Returns n, or nil for an object.
local function arrayLength(tbl)
    local total = 0
    for _ in pairs(tbl) do
        total = total + 1
    end
    if total == 0 then
        return nil
    end
    for index = 1, total do
        if rawget(tbl, index) == nil then
            return nil
        end
    end
    return total
end

local encodeValue

local function encodeTable(tbl, depth, inside)
    if depth > MAX_DEPTH or inside[tbl] then
        return "null"
    end
    inside[tbl] = true
    local parts = {}
    local length = arrayLength(tbl)
    local text
    if length ~= nil then
        for index = 1, length do
            parts[index] = encodeValue(tbl[index], depth, inside)
        end
        text = "[" .. table.concat(parts, ",") .. "]"
    elseif next(tbl) == nil then
        text = rawequal(getmetatable(tbl), ARRAY) and "[]" or "{}"
    else
        local names = {}
        local byName = {}
        for key, value in pairs(tbl) do
            local name = tostring(key)
            names[#names + 1] = name
            byName[name] = value
        end
        table.sort(names)
        for index = 1, #names do
            parts[index] = encodeString(names[index])
                .. ":"
                .. encodeValue(byName[names[index]], depth, inside)
        end
        text = "{" .. table.concat(parts, ",") .. "}"
    end
    inside[tbl] = nil
    return text
end

-- `depth` is the level of the table that holds `value`; a table value sits one level deeper.
encodeValue = function(value, depth, inside)
    local kind = type(value)
    if kind == "string" then
        return encodeString(value)
    elseif kind == "number" then
        return encodeNumber(value)
    elseif kind == "boolean" then
        return value and "true" or "false"
    elseif kind == "table" then
        return encodeTable(value, depth + 1, inside)
    end
    return "null"
end

function Json.encode(value)
    return encodeValue(value, 0, {})
end

-- Newline-delimited JSON: one value per line.
function Json.encodeLine(value)
    return Json.encode(value) .. "\n"
end

Taca.Json = Json
