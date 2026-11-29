-- Small pure helpers shared by every layer.

local Util = {}

function Util.clamp(value, low, high)
    if value < low then
        return low
    end
    if value > high then
        return high
    end
    return value
end

function Util.sign(value)
    if value > 0 then
        return 1
    end
    if value < 0 then
        return -1
    end
    return 0
end

function Util.round(value, decimals)
    local factor = 10 ^ (decimals or 0)
    return math.floor(value * factor + 0.5) / factor
end

function Util.lerp(a, b, t)
    return a + (b - a) * t
end

function Util.copy(source)
    local out = {}
    for key, value in pairs(source) do
        out[key] = value
    end
    return out
end

function Util.deepCopy(source)
    if type(source) ~= "table" then
        return source
    end
    local out = {}
    for key, value in pairs(source) do
        out[key] = Util.deepCopy(value)
    end
    return out
end

function Util.indexOf(list, value)
    for index = 1, #list do
        if list[index] == value then
            return index
        end
    end
    return nil
end

function Util.wordCount(text)
    local count = 0
    for _ in string.gmatch(text, "%S+") do
        count = count + 1
    end
    return count
end

-- The first `maxWords` words of a name, so a long vehicle name fits a card (BRD-5).
function Util.shortName(name, maxWords)
    local words = {}
    for word in string.gmatch(name, "%S+") do
        if #words == maxWords then
            break
        end
        words[#words + 1] = word
    end
    return table.concat(words, " ")
end

-- Keys of a table as a sorted list, for stable iteration (pairs order is not stable).
function Util.sortedKeys(source)
    local keys = {}
    for key in pairs(source) do
        keys[#keys + 1] = key
    end
    table.sort(keys, function(a, b)
        return tostring(a) < tostring(b)
    end)
    return keys
end

Taca.Util = Util
