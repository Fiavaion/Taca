-- A strict JSON reader for specs, so bridge frames are checked as a client would read them.
-- Objects become tables, arrays become 1-based tables, `null` becomes nil. Anything that is
-- not valid JSON is an error.

local ESCAPES = {
    ['"'] = '"',
    ["\\"] = "\\",
    ["/"] = "/",
    b = "\b",
    f = "\f",
    n = "\n",
    r = "\r",
    t = "\t",
}

local function fail(text, at, what)
    error(string.format("json: %s at %d in %s", what, at, string.sub(text, 1, 200)), 0)
end

local function skipSpace(text, at)
    return string.find(text, "[^ \t\r\n]", at) or #text + 1
end

local readValue

local function readString(text, at)
    local parts = {}
    local index = at + 1
    while true do
        local char = string.sub(text, index, index)
        if char == "" then
            fail(text, index, "unterminated string")
        elseif char == '"' then
            return table.concat(parts), index + 1
        elseif char == "\\" then
            local code = string.sub(text, index + 1, index + 1)
            if code == "u" then
                local hex = string.match(text, "^%x%x%x%x", index + 2)
                if hex == nil then
                    fail(text, index, "bad \\u escape")
                end
                local value = tonumber(hex, 16)
                if value > 127 then
                    fail(text, index, "\\u escape above ASCII is not expected from the mod")
                end
                parts[#parts + 1] = string.char(value)
                index = index + 6
            elseif ESCAPES[code] ~= nil then
                parts[#parts + 1] = ESCAPES[code]
                index = index + 2
            else
                fail(text, index, "bad escape")
            end
        elseif string.byte(char) < 32 then
            fail(text, index, "raw control character in string")
        else
            parts[#parts + 1] = char
            index = index + 1
        end
    end
end

local function readArray(text, at)
    local list = {}
    local index = skipSpace(text, at + 1)
    if string.sub(text, index, index) == "]" then
        return list, index + 1
    end
    while true do
        local value
        value, index = readValue(text, index)
        list[#list + 1] = value
        index = skipSpace(text, index)
        local char = string.sub(text, index, index)
        if char == "]" then
            return list, index + 1
        elseif char ~= "," then
            fail(text, index, "expected , or ]")
        end
        index = skipSpace(text, index + 1)
    end
end

local function readObject(text, at)
    local map = {}
    local index = skipSpace(text, at + 1)
    if string.sub(text, index, index) == "}" then
        return map, index + 1
    end
    while true do
        if string.sub(text, index, index) ~= '"' then
            fail(text, index, "expected a key")
        end
        local key
        key, index = readString(text, index)
        index = skipSpace(text, index)
        if string.sub(text, index, index) ~= ":" then
            fail(text, index, "expected :")
        end
        local value
        value, index = readValue(text, skipSpace(text, index + 1))
        map[key] = value
        index = skipSpace(text, index)
        local char = string.sub(text, index, index)
        if char == "}" then
            return map, index + 1
        elseif char ~= "," then
            fail(text, index, "expected , or }")
        end
        index = skipSpace(text, index + 1)
    end
end

readValue = function(text, at)
    local char = string.sub(text, at, at)
    if char == "{" then
        return readObject(text, at)
    elseif char == "[" then
        return readArray(text, at)
    elseif char == '"' then
        return readString(text, at)
    end
    for word, value in pairs({ ["true"] = true, ["false"] = false }) do
        if string.sub(text, at, at + #word - 1) == word then
            return value, at + #word
        end
    end
    if string.sub(text, at, at + 3) == "null" then
        return nil, at + 4
    end
    local number = string.match(text, "^-?%d+%.?%d*[eE]?[+-]?%d*", at)
    if number == nil or tonumber(number) == nil then
        fail(text, at, "unexpected character")
    end
    return tonumber(number), at + #number
end

-- Returns the decoded value; errors on anything after it but white space.
return function(text)
    local value, index = readValue(text, skipSpace(text, 1))
    if skipSpace(text, index) <= #text then
        fail(text, index, "text after the value")
    end
    return value
end
