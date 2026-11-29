-- The storage port: settings in modSettings/FS25_Taca/settings.xml, per-savegame data in
-- <savegame folder>/taca.xml, diagnostics files under modSettings/FS25_Taca/diag/
-- (docs/engine/state.md section E).
--
-- Both XML files use one layout, written by `encodeTree` and read by `decodeTree` over a
-- tiny interface (a writer with set(path, string), a reader with get(path) -> string|nil):
--
--   <root version="1" type="t|a">                 root = "taca" or "settings"
--     <node key="..." kt="n" type="s|n|b|t|a" value="..."> <node .../> ... </node>
--
-- Every value is an attribute string (setString / getString), so no typed XML getter is
-- relied on. `type`: s string, n number, b boolean, t map table, a array table. Array nodes
-- have no `key`; `kt="n"` marks a number key. Only scalars carry `value`. Nodes are read by
-- counting `node(0)`, `node(1)`, ... until one has no `type` (xml:iterate is unverified).
-- These element and attribute names are saved-data identifiers once a build ships.

local StorageAdapter = {}

StorageAdapter.FORMAT_VERSION = 1
StorageAdapter.SAVE_ROOT = "taca"
StorageAdapter.SETTINGS_ROOT = "settings"

-- Deepest nesting written or read; a cyclic table must not run away.
local MAX_DEPTH = 24

local function isArray(tbl)
    local count = #tbl
    if count == 0 then
        return false
    end
    for index = 1, count do
        if tbl[index] == nil then
            return false
        end
    end
    local total = 0
    for _ in pairs(tbl) do
        total = total + 1
    end
    return total == count
end

-- Numbers first (by value), then everything else by its text, so output is stable.
local function keyLess(a, b)
    local aNum, bNum = type(a) == "number", type(b) == "number"
    if aNum and bNum then
        return a < b
    end
    if aNum ~= bNum then
        return aNum
    end
    return tostring(a) < tostring(b)
end

local function sortedKeys(tbl)
    local keys = {}
    for key in pairs(tbl) do
        keys[#keys + 1] = key
    end
    table.sort(keys, keyLess)
    return keys
end

local function formatNumber(value)
    local short = string.format("%.14g", value)
    if tonumber(short) == value then
        return short
    end
    return string.format("%.17g", value)
end

-- Returns the type letter and the value text of a storable scalar, or nil.
local function scalar(value)
    local kind = type(value)
    if kind == "string" then
        return "s", value
    elseif kind == "boolean" then
        return "b", tostring(value)
    elseif kind == "number" and value == value and value ~= math.huge and value ~= -math.huge then
        return "n", formatNumber(value)
    end
    return nil
end

local function storable(value, depth)
    return scalar(value) ~= nil or (type(value) == "table" and depth < MAX_DEPTH)
end

local encodeTable

local function encodeNode(writer, parent, index, key, value, depth)
    local path = parent .. ".node(" .. index .. ")"
    if key ~= nil then
        writer.set(path .. "#key", tostring(key))
        if type(key) == "number" then
            writer.set(path .. "#kt", "n")
        end
    end
    local kind, text = scalar(value)
    if kind ~= nil then
        writer.set(path .. "#type", kind)
        writer.set(path .. "#value", text)
    else
        encodeTable(writer, path, value, depth + 1)
    end
end

encodeTable = function(writer, path, tbl, depth)
    local array = isArray(tbl)
    writer.set(path .. "#type", array and "a" or "t")
    local index = 0
    if array then
        for position = 1, #tbl do
            if storable(tbl[position], depth) then
                encodeNode(writer, path, index, nil, tbl[position], depth)
                index = index + 1
            end
        end
        return
    end
    local keys = sortedKeys(tbl)
    for position = 1, #keys do
        local key = keys[position]
        local kind = type(key)
        if (kind == "string" or kind == "number") and storable(tbl[key], depth) then
            encodeNode(writer, path, index, key, tbl[key], depth)
            index = index + 1
        end
    end
end

-- Writes `tbl` under `base` (default "taca"). Values that cannot be stored (functions,
-- NaN, infinity, keys that are not strings or numbers) are left out.
function StorageAdapter.encodeTree(writer, tbl, base)
    if type(tbl) ~= "table" then
        return false
    end
    encodeTable(writer, base or StorageAdapter.SAVE_ROOT, tbl, 0)
    return true
end

local decodeTable

local function decodeValue(reader, path, kind, depth)
    if kind == "a" or kind == "t" then
        return decodeTable(reader, path, depth + 1)
    end
    local text = reader.get(path .. "#value")
    if kind == "s" then
        return text or ""
    elseif kind == "n" then
        return tonumber(text)
    elseif kind == "b" then
        if text == "true" then
            return true
        elseif text == "false" then
            return false
        end
    end
    return nil
end

decodeTable = function(reader, path, depth)
    local kind = reader.get(path .. "#type")
    if (kind ~= "a" and kind ~= "t") or depth > MAX_DEPTH then
        return nil
    end
    local out = {}
    local index = 0
    while true do
        local nodePath = path .. ".node(" .. index .. ")"
        local nodeKind = reader.get(nodePath .. "#type")
        if nodeKind == nil then
            break
        end
        local value = decodeValue(reader, nodePath, nodeKind, depth)
        if value ~= nil then
            if kind == "a" then
                out[#out + 1] = value
            else
                local key = reader.get(nodePath .. "#key")
                if key ~= nil and reader.get(nodePath .. "#kt") == "n" then
                    key = tonumber(key)
                end
                if key ~= nil then
                    out[key] = value
                end
            end
        end
        index = index + 1
    end
    return out
end

-- The table stored under `base` (default "taca"), or nil when nothing is stored there.
function StorageAdapter.decodeTree(reader, base)
    return decodeTable(reader, base or StorageAdapter.SAVE_ROOT, 0)
end

local function trimSlash(path)
    return (string.gsub(path, "[/\\]+$", ""))
end

-- DIA-3: a diagnostics file name is letters, digits, dot, dash and underscore only, never
-- starting with a dot, so it cannot leave the diag folder.
function StorageAdapter.safeName(name)
    if type(name) ~= "string" then
        return nil
    end
    local clean = string.gsub(name, "[^A-Za-z0-9._-]", "_")
    clean = string.gsub(clean, "^%.+", "")
    clean = string.sub(clean, 1, 80)
    if clean == "" then
        return nil
    end
    return clean
end

-- `deps.open(path, mode)` stands in for io.open in specs.
function StorageAdapter.new(engine, deps)
    local open = deps and deps.open
    local listeners = {}
    local hooked = false

    local storage = {}

    -- modSettings/FS25_Taca/, or nil when the profile path is unknown.
    function storage.settingsPath()
        return engine:settingsDir()
    end

    -- state.md: Savegame directory (missionInfo.savegameDirectory, else the profile path plus
    -- "savegame" .. savegameIndex). Only the server writes or reads it (state.md: saveSavegame).
    local function savegameFile()
        local mission = engine:mission()
        if mission == nil then
            return nil, "not_supported"
        end
        local ok, isServer = engine:call(mission, "getIsServer")
        if not ok then
            return nil, isServer
        end
        if not isServer then
            return nil, "not_supported"
        end
        local info = mission.missionInfo
        local dir = type(info) == "table" and info.savegameDirectory or nil
        if type(dir) ~= "string" or dir == "" then
            local profile = engine:profilePath()
            if profile == nil or type(info) ~= "table" or type(info.savegameIndex) ~= "number" then
                return nil, "not_found"
            end
            dir = profile .. "savegame" .. info.savegameIndex
        end
        return trimSlash(dir) .. "/taca.xml"
    end

    -- state.md: XMLFile class (create, setString, save, delete). The file is replaced only
    -- when every value was written, because `save` runs last.
    local function writeFile(path, root, data)
        if type(XMLFile) ~= "table" or type(XMLFile.create) ~= "function" then
            return false, "not_supported"
        end
        local created, xml =
            Taca.Safe.call("XMLFile.create", XMLFile.create, "tacaWrite", path, root)
        if not created or xml == nil then
            return false, "engine_error"
        end
        local writer = {
            set = function(key, value)
                xml:setString(key, value)
            end,
        }
        local ok = Taca.Safe.call("storage.write", function()
            writer.set(root .. "#version", tostring(StorageAdapter.FORMAT_VERSION))
            StorageAdapter.encodeTree(writer, data, root)
            xml:save()
        end)
        engine:call(xml, "delete")
        if not ok then
            return false, "engine_error"
        end
        return true
    end

    -- state.md: XMLFile class (loadIfExists, getString, delete). Nil when there is no file,
    -- it cannot be read, or it was written by a newer format.
    local function readFile(path, root)
        if type(XMLFile) ~= "table" or type(XMLFile.loadIfExists) ~= "function" then
            return nil
        end
        local loaded, xml =
            Taca.Safe.call("XMLFile.loadIfExists", XMLFile.loadIfExists, "tacaRead", path)
        if not loaded or xml == nil then
            return nil
        end
        local reader = {
            get = function(key)
                return xml:getString(key)
            end,
        }
        local ok, data = Taca.Safe.call("storage.read", function()
            local version = tonumber(reader.get(root .. "#version"))
            if version == nil or version > StorageAdapter.FORMAT_VERSION then
                Taca.Log.warn("storage: %s has an unsupported format version", path)
                return nil
            end
            return StorageAdapter.decodeTree(reader, root)
        end)
        engine:call(xml, "delete")
        if ok then
            return data
        end
        return nil
    end

    -- CFG-2: a flat { key = value } table; a missing or unreadable file gives the defaults.
    function storage.loadSettings()
        local dir = storage.settingsPath()
        local stored = nil
        if dir ~= nil then
            stored = readFile(dir .. "settings.xml", StorageAdapter.SETTINGS_ROOT)
        end
        return Taca.SettingsSchema.coerce(stored)
    end

    function storage.saveSettings(values)
        local dir = storage.settingsPath()
        if dir == nil then
            return false, "not_supported"
        end
        return writeFile(
            dir .. "settings.xml",
            StorageAdapter.SETTINGS_ROOT,
            Taca.SettingsSchema.coerce(values)
        )
    end

    function storage.loadSave()
        local path = savegameFile()
        if path == nil then
            return nil
        end
        return readFile(path, StorageAdapter.SAVE_ROOT)
    end

    function storage.saveSave(data)
        local path, reason = savegameFile()
        if path == nil then
            return false, reason
        end
        return writeFile(path, StorageAdapter.SAVE_ROOT, data)
    end

    -- DIA-3. io.open(path, "w") is the one write the sandbox allows (state.md: Writable
    -- locations and the Lua sandbox).
    function storage.writeDiag(name, text)
        local clean = StorageAdapter.safeName(name)
        local dir = storage.settingsPath()
        if clean == nil or dir == nil then
            return false, "failed"
        end
        local opener = open
        if opener == nil and type(io) == "table" then
            opener = io.open
        end
        if opener == nil then
            return false, "not_supported"
        end
        engine:ensureFolder(dir .. "diag/")
        local ok, handle = Taca.Safe.call("storage.diag", opener, dir .. "diag/" .. clean, "w")
        if not ok or handle == nil then
            return false, "failed"
        end
        local wrote = Taca.Safe.call("storage.diag.write", function()
            handle:write(tostring(text))
            handle:close()
        end)
        if not wrote then
            return false, "failed"
        end
        return true
    end

    -- state.md: FSBaseMission.saveSavegame hook (primary). It runs after the game's own save,
    -- on the server only. The ItemSystem.save prepend is the in-game alternative if this one
    -- never fires; installing both would run the callbacks twice per save.
    local function fire(mission)
        local ok, isServer = engine:call(mission, "getIsServer")
        if not ok or not isServer then
            return
        end
        for index = 1, #listeners do
            Taca.Safe.call("storage.onGameSave", listeners[index])
        end
    end

    function storage.onGameSave(fn)
        if type(fn) ~= "function" then
            return false, "failed"
        end
        if not hooked then
            if type(FSBaseMission) ~= "table" then
                return false, "not_supported"
            end
            if
                not engine.hooks:append(
                    FSBaseMission,
                    "saveSavegame",
                    "FSBaseMission.saveSavegame",
                    fire
                )
            then
                return false, "not_supported"
            end
            hooked = true
        end
        listeners[#listeners + 1] = fn
        return true
    end

    return { storage = storage }
end

Taca.StorageAdapter = StorageAdapter
