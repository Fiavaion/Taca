-- Every icon the mod can ask for must be a file in the package: a missing one draws as an
-- outlined square in the game, and the player would have only the word to go on. The files
-- are written by tools/make_icons.py.

local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

local ICON_DIR = Load.ROOT .. "icons/"

local function header(path)
    local file = io.open(path, "rb")
    if file == nil then
        return nil
    end
    local bytes = file:read(128)
    file:close()
    return bytes
end

-- Little-endian unsigned 32-bit value at a 0-based byte offset.
local function u32(bytes, offset)
    local a, b, c, d = string.byte(bytes, offset + 1, offset + 4)
    return a + b * 256 + c * 65536 + d * 16777216
end

local function dds(path)
    local bytes = header(path)
    if bytes == nil or #bytes < 128 or string.sub(bytes, 1, 4) ~= "DDS " then
        return nil
    end
    return {
        height = u32(bytes, 12),
        width = u32(bytes, 16),
        mipmaps = u32(bytes, 28),
        format = string.sub(bytes, 85, 88),
    }
end

local function sourceFiles()
    local files = {}
    for _, group in ipairs(Taca.MANIFEST_ORDER) do
        for _, file in ipairs(Taca.MANIFEST[group]) do
            files[#files + 1] = Load.ROOT .. file
        end
    end
    return files
end

local function readAll(path)
    local file = assert(io.open(path, "r"))
    local text = file:read("*a")
    file:close()
    return text
end

describe("icon files", function()
    local wanted

    local function want(id, from)
        assert.equals("string", type(id), "icon id from " .. from)
        wanted[id] = wanted[id] or from
    end

    before_each(function()
        Load.upTo("app")
        Taca.Log.setSink(function() end)
        wanted = {}
    end)

    local function assertAllPresent()
        local missing = {}
        for id, from in pairs(wanted) do
            if dds(ICON_DIR .. id .. ".dds") == nil then
                missing[#missing + 1] = id .. " (" .. from .. ")"
            end
        end
        table.sort(missing)
        assert.same({}, missing)
    end

    it("exist for every command", function()
        local app = Taca.App.new((FakePorts.new()), { version = "0" })
        app:start()
        local commands = app.services.registry:list()
        assert.is_true(#commands > 40)
        for _, def in ipairs(commands) do
            want(def.icon, "command " .. def.id)
        end
        assertAllPresent()
    end)

    it("exist for every state mark, tag, badge shape and mouse mode", function()
        for name, id in pairs(Taca.Theme.STATE_MARKS) do
            want(id, "mark " .. name)
        end
        for _, id in ipairs(Taca.FleetModel.ICONS) do
            want(id, "tag")
        end
        for _, shape in ipairs(Taca.FleetModel.SHAPES) do
            want("badge_" .. shape, "badge")
        end
        local modes = Taca.ModeMachine.new()
        want(modes:describe().icon, "mode on foot")
        modes:setContext("vehicle")
        want(modes:describe().icon, "mode drive")
        modes:toggleLook()
        want(modes:describe().icon, "mode look")
        modes:toggleTool()
        want(modes:describe().icon, "mode tool")
        assert.is_not_nil(wanted.mode_walk)
        assert.is_not_nil(wanted.mode_drive)
        assert.is_not_nil(wanted.mode_look)
        assert.is_not_nil(wanted.mode_tool)
        assertAllPresent()
    end)

    it("exist for every attention item and notice", function()
        local model = Taca.AttentionModel.new()
        model:onNew(function(item)
            want(item.icon, "attention " .. item.key)
        end)
        model:onNotice(function(notice)
            want(notice.icon, "notice " .. notice.key)
        end)
        model:observeVehicles({
            {
                id = "v1",
                name = "Tractor",
                fuelPct = 1,
                damagePct = 99,
                fills = {
                    { kind = "seed", pct = 1 },
                    { kind = "spray", pct = 1 },
                    { kind = "fertiliser", pct = 1 },
                    { kind = "grain", pct = 99 },
                },
            },
        }, 1000)
        model:observeAnimals({ { id = "a1", name = "Cows", foodPct = 1, waterPct = 1 } }, 1000)
        model:workerStopped(
            { vehicleId = "v2", vehicleName = "Combine", reasonClass = "blocked" },
            1000
        )
        model:workerStopped(
            { vehicleId = "v3", vehicleName = "Seeder", reasonClass = "finished" },
            1000
        )
        for _, item in ipairs(model:items()) do
            want(item.icon, "attention " .. item.key)
        end
        for _, id in ipairs({
            "attn_fuel",
            "attn_damage",
            "attn_fill_seed",
            "attn_fill_spray",
            "attn_fill_fertiliser",
            "attn_full",
            "attn_food",
            "attn_water",
            "attn_worker",
            "attn_done",
        }) do
            assert.is_not_nil(wanted[id], id .. " was not raised by the model")
        end
        assertAllPresent()
    end)

    it("exist for every field step and job kind", function()
        for action in pairs(Taca.FieldAdvice.TOOL_FOR) do
            want("field_" .. action, "field step")
        end
        want("field_wait", "field step")
        local jobs = Taca.JobsModel.new()
        for index, kind in ipairs({ "fieldwork", "goto", "deliver", "conveyor", "other" }) do
            jobs:started({ jobId = "j" .. index, kind = kind, vehicleId = "v" .. index }, 0)
        end
        local cards = jobs:list()
        assert.equals(5, #cards)
        for _, card in ipairs(cards) do
            want(card.icon, "job " .. card.kind)
        end
        assertAllPresent()
    end)

    it("exist for every icon id written out in the source", function()
        for _, path in ipairs(sourceFiles()) do
            local text = readAll(path)
            for id in string.gmatch(text, 'icon%s*=%s*"([%l_]+)"') do
                -- A trailing underscore is a family prefix, completed by a model at run time.
                if string.sub(id, -1) ~= "_" then
                    want(id, path)
                end
            end
            for block in string.gmatch(text, "ICONS%s*=%s*(%b{})") do
                -- A quoted table key (["goto"] = ...) is a kind, not an icon.
                for id, after in string.gmatch(block, '"([%l_]+)"()') do
                    if string.sub(block, after, after) ~= "]" then
                        want(id, path)
                    end
                end
            end
            for id in string.gmatch(text, 'or%s+"([%l_]+)",?%s*\n') do
                if string.find(text, 'icon%s*=[^\n]*or%s+"' .. id .. '"') then
                    want(id, path)
                end
            end
        end
        assert.is_not_nil(wanted.cancel)
        assert.is_not_nil(wanted.info)
        assert.is_not_nil(wanted.enter)
        assertAllPresent()
    end)

    it("are square power-of-two DXT5 textures with a full mipmap chain", function()
        local app = Taca.App.new((FakePorts.new()), { version = "0" })
        app:start()
        for _, def in ipairs(app.services.registry:list()) do
            local info = dds(ICON_DIR .. def.icon .. ".dds")
            assert.is_not_nil(info, def.icon)
            assert.equals(128, info.width, def.icon)
            assert.equals(128, info.height, def.icon)
            assert.equals("DXT5", info.format, def.icon)
            assert.equals(8, info.mipmaps, def.icon)
        end
    end)

    it("include the mod icon the game demands of a packed mod", function()
        local info = dds(Load.ROOT .. "icon_Taca.dds")
        assert.is_not_nil(info)
        assert.equals(512, info.width)
        assert.equals(512, info.height)
        assert.equals("DXT1", info.format)
        assert.equals(10, info.mipmaps)
    end)
end)
