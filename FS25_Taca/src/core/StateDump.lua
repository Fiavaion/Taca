-- A table as readable, diffable text for a diagnostics file (DIA-3): sorted keys, two-space
-- indentation, one entry per line.

local StateDump = {}

local DEFAULT_MAX_DEPTH = 8

local function formatNumber(value)
    if value ~= value then
        return "nan"
    end
    if value == math.huge then
        return "inf"
    end
    if value == -math.huge then
        return "-inf"
    end
    local text = string.format("%.3f", value)
    text = string.gsub(text, "0+$", "")
    text = string.gsub(text, "%.$", "")
    if text == "-0" then
        return "0"
    end
    return text
end

local function formatScalar(value)
    local kind = type(value)
    if kind == "string" then
        return Taca.Json.encode(value)
    elseif kind == "number" then
        return formatNumber(value)
    elseif kind == "boolean" then
        return tostring(value)
    elseif kind == "nil" then
        return "nil"
    end
    return "<" .. kind .. ">"
end

-- An array is shown in index order; any other table by its keys sorted as text.
local function orderedKeys(tbl)
    local total = 0
    for _ in pairs(tbl) do
        total = total + 1
    end
    local keys = {}
    for index = 1, total do
        if rawget(tbl, index) == nil then
            return Taca.Util.sortedKeys(tbl)
        end
        keys[index] = index
    end
    return keys
end

local function keyLabel(key)
    if type(key) == "string" then
        return key
    end
    return "[" .. tostring(key) .. "]"
end

local function emit(lines, tbl, indent, depth, options, path)
    local keys = orderedKeys(tbl)
    for index = 1, #keys do
        local key = keys[index]
        local value = tbl[key]
        local prefix = indent .. keyLabel(key) .. ":"
        if type(value) ~= "table" then
            lines[#lines + 1] = prefix .. " " .. formatScalar(value)
        elseif path[value] then
            lines[#lines + 1] = prefix .. " <cycle>"
        elseif depth + 1 > options.maxDepth then
            lines[#lines + 1] = prefix .. " <...>"
        elseif next(value) == nil then
            lines[#lines + 1] = prefix .. " {}"
        else
            lines[#lines + 1] = prefix
            path[value] = true
            emit(lines, value, indent .. "  ", depth + 1, options, path)
            path[value] = nil
        end
    end
end

-- `options = { maxDepth, title }`. The root table is depth 1; a table deeper than maxDepth is
-- shown as <...>. The text has no trailing newline.
function StateDump.render(value, options)
    local settings = { maxDepth = (options and options.maxDepth) or DEFAULT_MAX_DEPTH }
    local lines = {}
    if options and options.title ~= nil then
        lines[1] = "# " .. tostring(options.title)
    end
    if type(value) ~= "table" then
        lines[#lines + 1] = formatScalar(value)
    elseif settings.maxDepth < 1 then
        lines[#lines + 1] = "<...>"
    elseif next(value) == nil then
        lines[#lines + 1] = "{}"
    else
        emit(lines, value, "", 1, settings, { [value] = true })
    end
    return table.concat(lines, "\n")
end

-- `list` is { { title, value }, ... }; each pair becomes a titled block, blank line between.
function StateDump.sections(list)
    local blocks = {}
    for index = 1, #list do
        blocks[index] = StateDump.render(list[index][2], { title = list[index][1] })
    end
    return table.concat(blocks, "\n\n")
end

Taca.StateDump = StateDump
