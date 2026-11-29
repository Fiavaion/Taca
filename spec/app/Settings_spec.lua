-- Settings (CFG-1, CFG-2): the live values, kept in the user's settings file.

local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

describe("Settings", function()
    local ports, world, settings

    local function fresh(stored)
        ports, world = FakePorts.new()
        if stored ~= nil then
            world.settings = stored
        end
        settings = Taca.Settings.new(ports.storage)
        return settings
    end

    before_each(function()
        Load.upTo("app")
        Load.captureLog("error")
    end)

    describe("defaults", function()
        it("hold the schema's defaults before and after loading an empty file", function()
            fresh()
            assert.same(Taca.SettingsSchema.defaults(), settings:all())
            settings:load()
            assert.same(Taca.SettingsSchema.defaults(), settings:all())
        end)

        it("answer get for every key in the schema", function()
            fresh()
            for _, def in ipairs(Taca.SettingsSchema.DEFS) do
                assert.equals(def.default, settings:get(def.key), def.key)
            end
        end)

        it("answer nil for an unknown key", function()
            fresh()
            assert.is_nil(settings:get("no.such.key"))
        end)

        it("are handed out as a copy, so changing it changes nothing", function()
            fresh()
            local all = settings:all()
            all["steer.sensitivity"] = 6
            assert.equals(2, settings:get("steer.sensitivity"))
        end)
    end)

    describe("load", function()
        it("keeps valid values", function()
            fresh({ ["steer.sensitivity"] = 4, ["board.pause"] = true, ["ui.language"] = "ga" })
            settings:load()
            assert.equals(4, settings:get("steer.sensitivity"))
            assert.is_true(settings:get("board.pause"))
            assert.equals("ga", settings:get("ui.language"))
        end)

        it("falls back to the default for junk values", function()
            fresh({
                ["steer.sensitivity"] = "very",
                ["steer.deadZone"] = {},
                ["board.pause"] = 12,
                ["ui.language"] = "xx",
                ["diag.logLevel"] = false,
            })
            settings:load()
            for _, key in ipairs({
                "steer.sensitivity",
                "steer.deadZone",
                "board.pause",
                "ui.language",
                "diag.logLevel",
            }) do
                assert.equals(Taca.SettingsSchema.get(key).default, settings:get(key), key)
            end
        end)

        it("reads values stored as text, as the XML file holds them", function()
            fresh({
                ["steer.sensitivity"] = "3",
                ["board.pause"] = "true",
                ["speed.stepKph"] = "10",
            })
            settings:load()
            assert.equals(3, settings:get("steer.sensitivity"))
            assert.is_true(settings:get("board.pause"))
            assert.equals(10, settings:get("speed.stepKph"))
        end)

        it("snaps a number between choices to the nearest one and clamps outliers", function()
            fresh({ ["speed.stepKph"] = 7, ["look.slowPct"] = 9000, ["ui.scalePct"] = -5 })
            settings:load()
            assert.equals(5, settings:get("speed.stepKph"))
            assert.equals(100, settings:get("look.slowPct"))
            assert.equals(100, settings:get("ui.scalePct"))
        end)

        it("drops keys the schema does not know", function()
            fresh({ ["mystery.key"] = 5, ["steer.sensitivity"] = 1 })
            settings:load()
            assert.is_nil(settings:get("mystery.key"))
            assert.is_nil(settings:all()["mystery.key"])
            assert.equals(1, settings:get("steer.sensitivity"))
        end)

        it("copes with a missing file and with a file that is not a table", function()
            fresh()
            ports.storage.loadSettings = function()
                return nil
            end
            settings:load()
            assert.same(Taca.SettingsSchema.defaults(), settings:all())
            ports.storage.loadSettings = function()
                return "garbage"
            end
            settings:load()
            assert.same(Taca.SettingsSchema.defaults(), settings:all())
        end)

        it("does not write the file", function()
            fresh({ ["steer.sensitivity"] = "oops" })
            settings:load()
            assert.same({}, world:callNames("storage.saveSettings"))
        end)

        it("gives the same values back after a change is saved and loaded again", function()
            fresh()
            assert.is_true(settings:set("steer.sensitivity", 3))
            assert.is_true(settings:set("input.smartClick", true))
            local again = Taca.Settings.new(ports.storage)
            again:load()
            assert.same(settings:all(), again:all())
        end)
    end)

    describe("set", function()
        it("accepts a value from the choices and saves at once", function()
            fresh()
            local ok, reason = settings:set("steer.sensitivity", 3)
            assert.is_true(ok)
            assert.is_nil(reason)
            assert.equals(3, settings:get("steer.sensitivity"))
            assert.equals(1, #world:callNames("storage.saveSettings"))
            assert.equals(3, world.settings["steer.sensitivity"])
        end)

        it("accepts every choice of every setting", function()
            fresh()
            for _, def in ipairs(Taca.SettingsSchema.DEFS) do
                for _, choice in ipairs(def.choices) do
                    if choice ~= settings:get(def.key) then
                        assert.is_true(settings:set(def.key, choice), def.key)
                    end
                    assert.equals(choice, settings:get(def.key))
                end
            end
        end)

        it("refuses a value that is not one of the choices", function()
            fresh()
            for _, value in ipairs({ 2.5, "2", true, 0, -1, 1e9 }) do
                local ok, reason = settings:set("steer.sensitivity", value)
                assert.is_false(ok, tostring(value))
                assert.equals("failed", reason)
            end
            assert.equals(2, settings:get("steer.sensitivity"))
            assert.same({}, world:callNames("storage.saveSettings"))
        end)

        it("refuses a number for a yes/no setting and text for a number", function()
            fresh()
            assert.is_false(settings:set("board.pause", 1))
            assert.is_false(settings:set("board.pause", "true"))
            assert.is_false(settings:set("ui.scalePct", "100"))
            assert.is_false(settings:set("ui.language", 5))
            assert.is_false(settings:set("ui.language", nil))
        end)

        it("says not_found for an unknown key", function()
            fresh()
            local ok, reason = settings:set("no.such.key", 1)
            assert.is_false(ok)
            assert.equals("not_found", reason)
            assert.is_nil(settings:get("no.such.key"))
        end)

        it("says already for the value it holds, and does not save or notify", function()
            fresh()
            local heard = 0
            settings:onChange(function()
                heard = heard + 1
            end)
            local ok, reason = settings:set("steer.sensitivity", 2)
            assert.is_false(ok)
            assert.equals("already", reason)
            assert.equals(0, heard)
            assert.same({}, world:callNames("storage.saveSettings"))
        end)

        it("treats a second set to the same new value as already", function()
            fresh()
            assert.is_true(settings:set("steer.sensitivity", 4))
            local ok, reason = settings:set("steer.sensitivity", 4)
            assert.is_false(ok)
            assert.equals("already", reason)
        end)

        it("saves every setting, not only the one that changed", function()
            fresh()
            settings:set("steer.sensitivity", 4)
            settings:set("board.pause", true)
            assert.same(settings:all(), world.settings)
        end)
    end)

    describe("listeners", function()
        it("hear the key and the new value after the value is in place", function()
            fresh()
            local heard = {}
            settings:onChange(function(key, value)
                heard[#heard + 1] = { key, value, settings:get(key) }
            end)
            settings:set("look.slowPct", 75)
            assert.same({ { "look.slowPct", 75, 75 } }, heard)
        end)

        it("are all called, in the order they were added", function()
            fresh()
            local order = {}
            settings:onChange(function()
                order[#order + 1] = "a"
            end)
            settings:onChange(function()
                order[#order + 1] = "b"
            end)
            settings:set("look.slowPct", 75)
            assert.same({ "a", "b" }, order)
        end)

        it("are not called for a refused change", function()
            fresh()
            local heard = 0
            settings:onChange(function()
                heard = heard + 1
            end)
            settings:set("look.slowPct", 77)
            settings:set("nope", 1)
            assert.equals(0, heard)
        end)

        it("cannot break a change by throwing, and do not stop the next one", function()
            fresh()
            local reached = false
            settings:onChange(function()
                error("boom")
            end)
            settings:onChange(function()
                reached = true
            end)
            assert.is_true(settings:set("look.slowPct", 75))
            assert.is_true(reached)
            assert.equals(75, settings:get("look.slowPct"))
            assert.equals(75, world.settings["look.slowPct"])
            assert.same({ "settings.listener" }, Taca.Safe.failures())
        end)
    end)
end)
