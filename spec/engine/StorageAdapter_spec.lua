local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Shellio = require("spec.support.engine.shellio")

describe("StorageAdapter", function()
    local engine, rec, storage, diagFiles

    local PROFILE = "C:/Profile/FarmingSimulator2025/"
    local SETTINGS_DIR = PROFILE .. "modSettings/FS25_Taca/"
    local SAVE_FILE = "C:/Profile/FarmingSimulator2025/savegame3/taca.xml"

    local function build()
        FakeEngine.install()
        rec = Shellio.install(FakeEngine, { profile = PROFILE })
        engine = Taca.Engine.new()
        diagFiles = {}
        storage = Taca.StorageAdapter.new(engine, { open = Shellio.memoryOpen(diagFiles) }).storage
    end

    before_each(function()
        Load.groups({ "core", "engine" })
        build()
    end)

    after_each(FakeEngine.uninstall)

    describe("tree codec", function()
        local function memory()
            local store = {}
            local writer = {
                set = function(path, value)
                    assert.equals("string", type(value))
                    store[path] = value
                end,
            }
            local reader = {
                get = function(path)
                    return store[path]
                end,
            }
            return writer, reader, store
        end

        local function roundTrip(value, base)
            local writer, reader = memory()
            assert.is_true(Taca.StorageAdapter.encodeTree(writer, value, base))
            return Taca.StorageAdapter.decodeTree(reader, base)
        end

        it("round-trips nested maps and arrays", function()
            local value = {
                name = "Hill field",
                list = { 1, 2, 3 },
                nested = { deep = { deeper = { "a", "b" } }, flag = true },
                rows = { { id = 1, ok = false }, { id = 2, ok = true } },
            }
            assert.same(value, roundTrip(value))
        end)

        it("keeps array order", function()
            local value = { "z", "a", "m", "b" }
            assert.same(value, roundTrip(value))
        end)

        it("round-trips empty tables at every level", function()
            assert.same({}, roundTrip({}))
            assert.same({ a = {}, b = { c = {} } }, roundTrip({ a = {}, b = { c = {} } }))
            assert.same({ {}, {} }, roundTrip({ {}, {} }))
        end)

        it("round-trips booleans", function()
            assert.same({ yes = true, no = false }, roundTrip({ yes = true, no = false }))
        end)

        it("round-trips negative, fractional and large numbers exactly", function()
            local value = {
                -5,
                0,
                -0.1,
                1 / 3,
                0.1 + 0.2,
                123456789012,
                2 ^ 53,
                1e-9,
                -1.5e300,
            }
            local back = roundTrip(value)
            for index = 1, #value do
                assert.equals(value[index], back[index])
            end
        end)

        it("round-trips strings with spaces, quotes, markup characters and non-ASCII", function()
            local value = {
                'say "hi"',
                "it's",
                "<tag attr='x'> & </tag>",
                "a & b &amp; c",
                "  padded  ",
                "Cr\195\169me br\195\187l\195\169e \226\128\148 \230\151\165\230\156\172",
                "",
            }
            assert.same(value, roundTrip(value))
        end)

        it("writes a table that mixes an array and a map part as a map", function()
            local value = { "x", "y", name = "mixed", [10] = "ten" }
            local writer, reader, store = memory()
            Taca.StorageAdapter.encodeTree(writer, value)
            assert.equals("t", store["taca#type"])
            assert.same(value, Taca.StorageAdapter.decodeTree(reader))
        end)

        it("keeps number keys as numbers and string keys as strings", function()
            local value = { [3] = "c", [7] = "g", ["3"] = "string three" }
            assert.same(value, roundTrip(value))
        end)

        it("uses the documented layout", function()
            local writer, _, store = memory()
            Taca.StorageAdapter.encodeTree(writer, { ["ui.scalePct"] = 130, list = { true } })
            assert.same({
                ["taca#type"] = "t",
                ["taca.node(0)#key"] = "list",
                ["taca.node(0)#type"] = "a",
                ["taca.node(0).node(0)#type"] = "b",
                ["taca.node(0).node(0)#value"] = "true",
                ["taca.node(1)#key"] = "ui.scalePct",
                ["taca.node(1)#type"] = "n",
                ["taca.node(1)#value"] = "130",
            }, store)
        end)

        it("is the same bytes every time", function()
            local value = { b = 1, a = 2, c = { z = 1, y = 2 }, [4] = 4, [2] = 2 }
            local first, _, one = memory()
            local second, _, two = memory()
            Taca.StorageAdapter.encodeTree(first, value)
            Taca.StorageAdapter.encodeTree(second, value)
            assert.same(one, two)
        end)

        it("leaves out what cannot be stored without leaving a gap", function()
            local value = {
                1,
                2,
                keep = "yes",
                fn = function() end,
                nan = 0 / 0,
                inf = math.huge,
                [true] = "bad key",
            }
            assert.same({ 1, 2, keep = "yes" }, roundTrip(value))
            assert.same({ "a", "b" }, roundTrip({ "a", function() end, "b" }))
        end)

        it("ends on a cyclic table instead of running away", function()
            local value = { name = "loop" }
            value.self = value
            assert.has_no.errors(function()
                roundTrip(value)
            end)
        end)

        it("reads nothing where nothing was written, and rejects non-tables", function()
            local _, reader = memory()
            assert.is_nil(Taca.StorageAdapter.decodeTree(reader))
            assert.is_false(Taca.StorageAdapter.encodeTree({ set = function() end }, "text"))
        end)

        it("treats a missing value attribute as an empty string and drops a bad number", function()
            local value = {
                ["taca#type"] = "a",
                ["taca.node(0)#type"] = "s",
                ["taca.node(1)#type"] = "n",
                ["taca.node(1)#value"] = "twelve",
                ["taca.node(2)#type"] = "n",
                ["taca.node(2)#value"] = "7",
            }
            local reader = {
                get = function(path)
                    return value[path]
                end,
            }
            assert.same({ "", 7 }, Taca.StorageAdapter.decodeTree(reader))
        end)

        it("uses another base for the settings file", function()
            assert.same({ a = 1 }, roundTrip({ a = 1 }, "settings"))
        end)
    end)

    describe("settingsPath", function()
        it("builds the folder from the profile path and creates it once", function()
            assert.equals(SETTINGS_DIR, storage.settingsPath())
            assert.equals(SETTINGS_DIR, storage.settingsPath())
            assert.same({ PROFILE .. "modSettings/", SETTINGS_DIR }, rec.folders)
        end)

        it("is nil when the profile path is unknown", function()
            FakeEngine.define("getUserProfileAppPath", nil)
            assert.is_nil(storage.settingsPath())
        end)
    end)

    describe("settings", function()
        local function node(file, key)
            for attr, value in pairs(file.attrs) do
                if value == key and string.match(attr, "#key$") then
                    return (string.gsub(attr, "#key$", ""))
                end
            end
            return nil
        end

        it("round-trips every setting including dotted keys", function()
            local values = Taca.SettingsSchema.defaults()
            values["ui.scalePct"] = 130
            values["toast.sound"] = false
            values["ui.language"] = "ga"
            values["steer.deadZone"] = 0.0008
            assert.same({ true }, { storage.saveSettings(values) })
            assert.same(values, storage.loadSettings())
            assert.equals(0, rec.liveXml)
            local file = rec.files[SETTINGS_DIR .. "settings.xml"]
            assert.equals("settings", file.root)
            assert.equals("1", file.attrs["settings#version"])
            assert.is_not_nil(node(file, "ui.scalePct"))
        end)

        it("drops unknown keys when saving", function()
            storage.saveSettings({ ["ui.scalePct"] = 120, junk = "x" })
            local file = rec.files[SETTINGS_DIR .. "settings.xml"]
            assert.is_nil(node(file, "junk"))
            assert.equals(120, storage.loadSettings()["ui.scalePct"])
        end)

        it("coerces wrong types and values to something valid", function()
            storage.saveSettings(Taca.SettingsSchema.defaults())
            local file = rec.files[SETTINGS_DIR .. "settings.xml"]
            local scale = node(file, "ui.scalePct")
            file.attrs[scale .. "#type"] = "s"
            file.attrs[scale .. "#value"] = "garbage"
            local sound = node(file, "toast.sound")
            file.attrs[sound .. "#type"] = "n"
            file.attrs[sound .. "#value"] = "5"
            local steer = node(file, "steer.sensitivity")
            file.attrs[steer .. "#type"] = "s"
            file.attrs[steer .. "#value"] = "3"
            local loaded = storage.loadSettings()
            local defaults = Taca.SettingsSchema.defaults()
            assert.equals(defaults["ui.scalePct"], loaded["ui.scalePct"])
            assert.equals(defaults["toast.sound"], loaded["toast.sound"])
            assert.equals(3, loaded["steer.sensitivity"])
        end)

        it("gives the defaults when there is no file", function()
            assert.same(Taca.SettingsSchema.defaults(), storage.loadSettings())
            assert.equals(0, rec.liveXml)
        end)

        it("gives the defaults, and says so, when the file is from a newer format", function()
            local lines = Load.captureLog("warn")
            storage.saveSettings(Taca.SettingsSchema.defaults())
            rec.files[SETTINGS_DIR .. "settings.xml"].attrs["settings#version"] = "99"
            assert.same(Taca.SettingsSchema.defaults(), storage.loadSettings())
            assert.equals(1, #lines)
            assert.equals(0, rec.liveXml)
        end)

        it("keeps the old file and frees the handle when a write fails", function()
            Load.captureLog("error")
            storage.saveSettings({ ["ui.scalePct"] = 120 })
            local before = rec.files[SETTINGS_DIR .. "settings.xml"]
            local create = XMLFile.create
            XMLFile.create = function(...)
                local xml = create(...)
                xml.setString = function()
                    error("disk full")
                end
                return xml
            end
            assert.same(
                { false, "engine_error" },
                { storage.saveSettings({ ["ui.scalePct"] = 160 }) }
            )
            assert.equals(before, rec.files[SETTINGS_DIR .. "settings.xml"])
            assert.equals(0, rec.liveXml)
        end)
    end)

    describe("save data", function()
        local function fleetAndLog()
            local fleet = Taca.FleetModel.new()
            fleet:setTag("v2", {
                icon = "tag_star",
                shape = "diamond",
                colour = "purple",
                nickFirst = 4,
                nickSecond = 14,
            })
            fleet:setTag("v1", { icon = "tag_car" })
            fleet:setFavourite("v2", true)
            local crew = fleet:createCrew(2)
            fleet:addToCrew(crew, "v2")
            local log = Taca.ActivityLog.new({ capacity = 5 })
            log:add({
                kind = "enter",
                stringId = "act.entered",
                args = { vehicle = 'Fendt 942 "Vario" <&>' },
                vehicleId = "v1",
            }, 3, 480)
            log:add(
                { kind = "work", stringId = "act.work.start", args = {}, vehicleId = "v2" },
                3,
                500
            )
            return fleet, log
        end

        it("is nil when there is no taca.xml", function()
            assert.is_nil(storage.loadSave())
            assert.equals(0, rec.liveXml)
        end)

        it("round-trips the real fleet and activity log through the savegame folder", function()
            local fleet, log = fleetAndLog()
            local data = { fleet = fleet:serialize(), activity = log:serialize() }
            assert.same({ true }, { storage.saveSave(data) })
            assert.is_not_nil(rec.files[SAVE_FILE])
            assert.equals("taca", rec.files[SAVE_FILE].root)
            assert.equals("1", rec.files[SAVE_FILE].attrs["taca#version"])
            local loaded = storage.loadSave()
            assert.same(data, loaded)

            local fleetAgain = Taca.FleetModel.new()
            fleetAgain:restore(loaded.fleet)
            assert.same(fleet:serialize(), fleetAgain:serialize())
            local logAgain = Taca.ActivityLog.new({ capacity = 5 })
            logAgain:restore(loaded.activity)
            assert.same(log:serialize(), logAgain:serialize())
            assert.same(log:last(5), logAgain:last(5))
            assert.equals(0, rec.liveXml)
        end)

        it("builds the folder from the profile path when the game gives none", function()
            FakeEngine.mission.missionInfo = { savegameIndex = 2 }
            storage.saveSave({ a = 1 })
            assert.is_not_nil(rec.files[PROFILE .. "savegame2/taca.xml"])
            assert.same({ a = 1 }, storage.loadSave())
        end)

        it("tolerates a trailing slash on the savegame folder", function()
            FakeEngine.mission.missionInfo = { savegameDirectory = "C:/Profile/savegame1/" }
            storage.saveSave({ a = 1 })
            assert.is_not_nil(rec.files["C:/Profile/savegame1/taca.xml"])
        end)

        it("reports not found when there is no folder to use", function()
            FakeEngine.mission.missionInfo = {}
            assert.same({ false, "not_found" }, { storage.saveSave({ a = 1 }) })
            assert.is_nil(storage.loadSave())
            FakeEngine.mission.missionInfo = nil
            assert.same({ false, "not_found" }, { storage.saveSave({ a = 1 }) })
        end)

        it("neither writes nor reads on a client", function()
            storage.saveSave({ a = 1 })
            rec.isServer = false
            assert.same({ false, "not_supported" }, { storage.saveSave({ a = 2 }) })
            assert.is_nil(storage.loadSave())
            rec.isServer = true
            assert.same({ a = 1 }, storage.loadSave())
        end)

        it("degrades when the game has no XMLFile or no mission", function()
            FakeEngine.define("XMLFile", nil)
            assert.same({ false, "not_supported" }, { storage.saveSave({ a = 1 }) })
            assert.is_nil(storage.loadSave())
            assert.same({ false, "not_supported" }, { storage.saveSettings({}) })
            assert.same(Taca.SettingsSchema.defaults(), storage.loadSettings())
            FakeEngine.define("g_currentMission", nil)
            assert.same({ false, "not_supported" }, { storage.saveSave({ a = 1 }) })
        end)

        it("never deletes: saving twice leaves one file and no leaked handle", function()
            storage.saveSave({ a = 1 })
            storage.saveSave({ a = 2 })
            assert.same({ a = 2 }, storage.loadSave())
            assert.equals(0, rec.liveXml)
        end)
    end)

    describe("onGameSave", function()
        it("fires once per save, after the game's own save", function()
            local savesSeen = {}
            assert.same({ true }, {
                storage.onGameSave(function()
                    savesSeen[#savesSeen + 1] = rec.saves
                end),
            })
            rec.save()
            assert.same({ 1 }, savesSeen)
            rec.save()
            assert.same({ 1, 2 }, savesSeen)
        end)

        it("shares one hook between listeners and survives a throwing one", function()
            Load.captureLog("error")
            local order = {}
            storage.onGameSave(function()
                error("bad listener")
            end)
            storage.onGameSave(function()
                order[#order + 1] = "second"
            end)
            rec.save()
            assert.same({ "second" }, order)
            assert.equals(1, #engine.hooks:names())
        end)

        it("is undone by restoring the hooks", function()
            local fired = 0
            storage.onGameSave(function()
                fired = fired + 1
            end)
            local original = FSBaseMission.saveSavegame
            engine.hooks:restoreAll()
            assert.is_not.equals(original, FSBaseMission.saveSavegame)
            rec.save()
            assert.equals(0, fired)
            assert.equals(1, rec.saves)
        end)

        it("does nothing on a client", function()
            local fired = 0
            storage.onGameSave(function()
                fired = fired + 1
            end)
            rec.isServer = false
            rec.save()
            assert.equals(0, fired)
        end)

        it("degrades when the game class is missing or the argument is wrong", function()
            assert.same({ false, "failed" }, { storage.onGameSave("no") })
            FakeEngine.define("FSBaseMission", nil)
            assert.same({ false, "not_supported" }, { storage.onGameSave(function() end) })
        end)
    end)

    describe("writeDiag", function()
        local DIAG = SETTINGS_DIR .. "diag/"

        it("writes the text under the diag folder and creates the folder", function()
            assert.same({ true }, { storage.writeDiag("selftest.txt", "line one\nline two") })
            assert.equals("line one\nline two", diagFiles[DIAG .. "selftest.txt"])
            local made = false
            for _, folder in ipairs(rec.folders) do
                made = made or folder == DIAG
            end
            assert.is_true(made)
        end)

        it("keeps only letters, digits, dot, dash and underscore", function()
            storage.writeDiag("a b/c\\d:e*.txt", "x")
            assert.equals("x", diagFiles[DIAG .. "a_b_c_d_e_.txt"])
        end)

        it("cannot leave the folder", function()
            storage.writeDiag("../../evil.txt", "x")
            storage.writeDiag("..\\..\\evil2.txt", "x")
            for path in pairs(diagFiles) do
                assert.equals(DIAG, string.sub(path, 1, #DIAG))
                assert.is_nil(string.find(string.sub(path, #DIAG + 1), "[/\\]"))
                assert.is_nil(string.find(string.sub(path, #DIAG + 1), "^%."))
            end
            assert.is_not_nil(diagFiles[DIAG .. "_.._evil.txt"])
        end)

        it("refuses names with nothing left", function()
            assert.same({ false, "failed" }, { storage.writeDiag("..", "x") })
            assert.same({ false, "failed" }, { storage.writeDiag("", "x") })
            assert.same({ false, "failed" }, { storage.writeDiag(nil, "x") })
            assert.same({ false, "failed" }, { storage.writeDiag(12, "x") })
            assert.is_nil(next(diagFiles))
        end)

        it("reports a file that cannot be opened", function()
            local failing = Taca.StorageAdapter.new(engine, {
                open = function()
                    return nil, "denied"
                end,
            }).storage
            assert.same({ false, "failed" }, { failing.writeDiag("a.txt", "x") })
        end)

        it("uses io.open when nothing is injected, and degrades without it", function()
            local plain = Taca.StorageAdapter.new(engine).storage
            local realIo = _G.io
            _G.io = nil
            assert.same({ false, "not_supported" }, { plain.writeDiag("a.txt", "x") })
            _G.io = realIo
        end)
    end)

    describe("safeName", function()
        it("shortens very long names", function()
            assert.equals(80, #Taca.StorageAdapter.safeName(string.rep("a", 300)))
        end)
    end)
end)
