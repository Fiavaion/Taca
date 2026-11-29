-- The one string table (CFG-4). Every user-facing text has a short `label` and a `speak`
-- variant (D12). The mod's language is switched here, independently of the game's (CFG-5).

local Strings = {}

Strings.TABLES = {}
Strings.DEFAULT = "en"
-- Ids registered twice, as "lang:id". A spec asserts this stays empty for the shipped tables.
Strings.DUPLICATES = {}

local language = Strings.DEFAULT
local warned = {}

-- Merge entries into a language table. Each area of the mod ships its own file, so the
-- tables build up as files load. A duplicate id is a programming error and is logged.
function Strings.add(lang, entries)
    local target = Strings.TABLES[lang]
    if target == nil then
        target = {}
        Strings.TABLES[lang] = target
    end
    for id, entry in pairs(entries) do
        if target[id] ~= nil then
            Strings.DUPLICATES[#Strings.DUPLICATES + 1] = lang .. ":" .. id
            Taca.Log.error("Strings: duplicate id %s (%s)", id, lang)
        end
        target[id] = entry
    end
end

function Strings.setLanguage(lang)
    if Strings.TABLES[lang] == nil then
        return false
    end
    language = lang
    return true
end

function Strings.language()
    return language
end

function Strings.languages()
    return Taca.Util.sortedKeys(Strings.TABLES)
end

local function lookup(id)
    local current = Strings.TABLES[language]
    local entry = current and current[id]
    if entry == nil and language ~= Strings.DEFAULT then
        local fallback = Strings.TABLES[Strings.DEFAULT]
        entry = fallback and fallback[id]
    end
    return entry
end

local function fill(text, args)
    return (
        string.gsub(text, "{(%w+)}", function(key)
            local value = args and args[key]
            if value == nil then
                return "{" .. key .. "}"
            end
            return tostring(value)
        end)
    )
end

local function resolve(id, field, args)
    local entry = lookup(id)
    if entry == nil or entry[field] == nil then
        if not warned[id] then
            warned[id] = true
            Taca.Log.warn("Strings: missing id %s", tostring(id))
        end
        return tostring(id)
    end
    return fill(entry[field], args)
end

function Strings.has(id)
    return lookup(id) ~= nil
end

function Strings.label(id, args)
    return resolve(id, "label", args)
end

function Strings.speak(id, args)
    return resolve(id, "speak", args)
end

Taca.Strings = Strings
