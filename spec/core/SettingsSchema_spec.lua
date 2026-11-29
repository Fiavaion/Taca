local Load = require("spec.support.load")

describe("SettingsSchema", function()
    local Schema

    before_each(function()
        Load.core()
        Schema = Taca.SettingsSchema
    end)

    local function wordCount(text)
        return Taca.Util.wordCount(text)
    end

    describe("definitions", function()
        it("lists the required settings with their defaults and choices", function()
            local expected = {
                ["steer.sensitivity"] = { 2, { 0.5, 1, 1.5, 2, 3, 4, 6 } },
                ["steer.deadZone"] = { 0.0004, { 0, 0.0002, 0.0004, 0.0008, 0.0016 } },
                ["steer.speedReduce"] = { 0.5, { 0, 0.25, 0.5, 0.75 } },
                ["steer.autoCentre"] = { 0, { 0, 0.25, 0.5, 1 } },
                ["speed.stepKph"] = { 5, { 1, 2, 5, 10 } },
                ["look.returnSec"] = { 4, { 0, 2, 4, 6, 10 } },
                ["look.slowPct"] = { 50, { 25, 50, 75, 100 } },
                ["input.minIntervalMs"] = { 250, { 0, 150, 250, 400, 600 } },
                ["board.fuelLowPct"] = { 15, { 5, 10, 15, 20, 30 } },
                ["board.fillLowPct"] = { 10, { 5, 10, 15, 20, 30 } },
                ["board.grainFullPct"] = { 90, { 70, 80, 90, 95 } },
                ["board.animalLowPct"] = { 20, { 10, 20, 30, 40 } },
                ["board.damagePct"] = { 80, { 50, 60, 70, 80, 90 } },
                ["ui.scalePct"] = { 100, { 100, 110, 120, 130, 140, 150, 160 } },
                ["ui.language"] = { "en", { "en", "ga" } },
                ["diag.logLevel"] = { "warn", { "error", "warn", "info", "debug" } },
                ["speech.ratePct"] = { 100, { 70, 85, 100, 115, 130 } },
                ["speech.volumePct"] = { 100, { 25, 50, 75, 100 } },
            }
            for key, want in pairs(expected) do
                local def = Schema.get(key)
                assert.is_not_nil(def, key)
                assert.equals("choice", def.kind, key)
                assert.equals(want[1], def.default, key)
                assert.same(want[2], def.choices, key)
            end
        end)

        it("lists the required on/off settings", function()
            local expected = {
                ["input.smartClick"] = false,
                ["board.pause"] = false,
                ["toast.sound"] = true,
                ["speech.enabled"] = false,
                ["voice.enabled"] = false,
                ["voice.saveClips"] = false,
            }
            for key, default in pairs(expected) do
                local def = Schema.get(key)
                assert.is_not_nil(def, key)
                assert.equals("bool", def.kind, key)
                assert.equals(default, def.default, key)
            end
        end)

        it("has 24 settings with unique keys, in the groups the page shows", function()
            assert.equals(24, #Schema.DEFS)
            local seen = {}
            for _, def in ipairs(Schema.DEFS) do
                assert.is_nil(seen[def.key], def.key)
                seen[def.key] = true
            end
            assert.same(
                { "steer", "speed", "input", "board", "display", "speech" },
                Schema.groups()
            )
            assert.same(
                { "steer.sensitivity", "steer.deadZone", "steer.speedReduce", "steer.autoCentre" },
                (function()
                    local keys = {}
                    for _, def in ipairs(Schema.byGroup("steer")) do
                        keys[#keys + 1] = def.key
                    end
                    return keys
                end)()
            )
            assert.same({}, Schema.byGroup("nope"))
        end)

        it("puts every setting in a group and every group's settings together", function()
            local total = 0
            for _, group in ipairs(Schema.groups()) do
                for _, def in ipairs(Schema.byGroup(group)) do
                    assert.equals(group, def.group)
                    total = total + 1
                end
            end
            assert.equals(#Schema.DEFS, total)
        end)

        it("keeps every default among its choices and numeric choices ascending", function()
            for _, def in ipairs(Schema.DEFS) do
                assert.is_not_nil(Taca.Util.indexOf(def.choices, def.default), def.key)
                if type(def.choices[1]) == "number" then
                    for index = 2, #def.choices do
                        assert.is_true(def.choices[index] > def.choices[index - 1], def.key)
                    end
                end
            end
        end)

        it("is a pick-list everywhere: no more than seven choices", function()
            for _, def in ipairs(Schema.DEFS) do
                assert.is_true(#def.choices >= 2 and #def.choices <= 7, def.key)
            end
        end)

        it("returns nil for an unknown key", function()
            assert.is_nil(Schema.get("nope"))
        end)

        it("returns a copy of the group list", function()
            Schema.groups()[1] = "changed"
            assert.equals("steer", Schema.groups()[1])
        end)
    end)

    describe("defaults", function()
        it("gives every setting its default", function()
            local defaults = Schema.defaults()
            local count = 0
            for key, value in pairs(defaults) do
                count = count + 1
                assert.equals(Schema.get(key).default, value, key)
            end
            assert.equals(#Schema.DEFS, count)
            assert.equals(2, defaults["steer.sensitivity"])
            assert.is_false(defaults["speech.enabled"])
        end)

        it("returns a new table each time", function()
            local first = Schema.defaults()
            first["steer.sensitivity"] = 6
            assert.equals(2, Schema.defaults()["steer.sensitivity"])
        end)
    end)

    describe("coerce", function()
        it("returns the defaults for nil and for anything that is not a table", function()
            assert.same(Schema.defaults(), Schema.coerce(nil))
            assert.same(Schema.defaults(), Schema.coerce("text"))
            assert.same(Schema.defaults(), Schema.coerce(5))
            assert.same(Schema.defaults(), Schema.coerce(true))
            assert.same(Schema.defaults(), Schema.coerce({}))
        end)

        it("keeps valid stored values", function()
            local out = Schema.coerce({
                ["steer.sensitivity"] = 4,
                ["ui.language"] = "ga",
                ["board.pause"] = false,
                ["diag.logLevel"] = "debug",
            })
            assert.equals(4, out["steer.sensitivity"])
            assert.equals("ga", out["ui.language"])
            assert.is_false(out["board.pause"])
            assert.equals("debug", out["diag.logLevel"])
        end)

        it("converts strings read from XML attributes", function()
            local out = Schema.coerce({
                ["steer.sensitivity"] = "3",
                ["steer.deadZone"] = "0.0008",
                ["board.pause"] = "false",
                ["input.smartClick"] = "true",
                ["ui.scalePct"] = " 130 ",
            })
            assert.equals(3, out["steer.sensitivity"])
            assert.equals(0.0008, out["steer.deadZone"])
            assert.is_false(out["board.pause"])
            assert.is_true(out["input.smartClick"])
            assert.equals(130, out["ui.scalePct"])
        end)

        it("snaps a number that is not a choice to the nearest one", function()
            local out = Schema.coerce({
                ["steer.sensitivity"] = 2.4,
                ["ui.scalePct"] = "119",
                ["speed.stepKph"] = 7,
                ["steer.deadZone"] = 0.0005,
            })
            assert.equals(2, out["steer.sensitivity"])
            assert.equals(120, out["ui.scalePct"])
            assert.equals(5, out["speed.stepKph"])
            assert.equals(0.0004, out["steer.deadZone"])
        end)

        it("snaps a tie to the lower choice", function()
            assert.equals(5, Schema.coerce({ ["speed.stepKph"] = 7.5 })["speed.stepKph"])
            assert.equals(1, Schema.coerce({ ["speed.stepKph"] = 1.5 })["speed.stepKph"])
        end)

        it("clamps out-of-range numbers to the ends", function()
            local out = Schema.coerce({
                ["steer.sensitivity"] = 100,
                ["ui.scalePct"] = -5,
                ["look.returnSec"] = math.huge,
                ["speed.stepKph"] = -math.huge,
            })
            assert.equals(6, out["steer.sensitivity"])
            assert.equals(100, out["ui.scalePct"])
            assert.equals(10, out["look.returnSec"])
            assert.equals(1, out["speed.stepKph"])
        end)

        it("falls back to the default for values of the wrong kind", function()
            local out = Schema.coerce({
                ["steer.sensitivity"] = "fast",
                ["ui.scalePct"] = {},
                ["speed.stepKph"] = true,
                ["board.pause"] = 1,
                ["input.smartClick"] = "yes",
                ["ui.language"] = 5,
                ["diag.logLevel"] = "verbose",
                ["speech.enabled"] = "TRUE",
                ["look.returnSec"] = 0 / 0,
                ["look.slowPct"] = "nan",
            })
            assert.same(Schema.defaults(), out)
        end)

        it("drops unknown keys", function()
            local out = Schema.coerce({ ["made.up"] = 1, [3] = "x", ["steer.sensitivity"] = 1 })
            assert.is_nil(out["made.up"])
            assert.is_nil(out[3])
            assert.equals(1, out["steer.sensitivity"])
        end)

        it("always returns exactly the schema's keys", function()
            local out = Schema.coerce({ ["steer.sensitivity"] = 3, junk = true })
            local count = 0
            for key in pairs(out) do
                count = count + 1
                assert.is_not_nil(Schema.get(key), key)
            end
            assert.equals(#Schema.DEFS, count)
        end)

        it("leaves its input alone and returns a new table", function()
            local input = { ["steer.sensitivity"] = 2.4 }
            local out = Schema.coerce(input)
            assert.equals(2.4, input["steer.sensitivity"])
            assert.is_false(out == input)
        end)

        it("is stable: coercing a coerced table changes nothing", function()
            local once = Schema.coerce({ ["steer.sensitivity"] = "2.6", ["ui.scalePct"] = 151 })
            assert.same(once, Schema.coerce(once))
        end)
    end)

    describe("choices", function()
        it("maps values to positions and back", function()
            assert.equals(4, Schema.choiceIndex("steer.sensitivity", 2))
            assert.equals(0.5, Schema.choiceValue("steer.sensitivity", 1))
            assert.equals(2, Schema.choiceIndex("ui.language", "ga"))
            assert.equals("ga", Schema.choiceValue("ui.language", 2))
            assert.equals(1, Schema.choiceIndex("board.pause", false))
            assert.equals(true, Schema.choiceValue("board.pause", 2))
        end)

        it("returns nil for a value or position that is not there", function()
            assert.is_nil(Schema.choiceIndex("steer.sensitivity", 2.5))
            assert.is_nil(Schema.choiceIndex("nope", 1))
            assert.is_nil(Schema.choiceValue("steer.sensitivity", 0))
            assert.is_nil(Schema.choiceValue("steer.sensitivity", 8))
            assert.is_nil(Schema.choiceValue("nope", 1))
        end)

        it("round-trips every choice of every setting", function()
            for _, def in ipairs(Schema.DEFS) do
                for index, value in ipairs(def.choices) do
                    assert.equals(index, Schema.choiceIndex(def.key, value), def.key)
                    assert.equals(value, Schema.choiceValue(def.key, index), def.key)
                end
            end
        end)

        it("gives a label id only where the raw value would be unclear", function()
            assert.equals("settings.look.returnSec.1", Schema.choiceLabelId("look.returnSec", 1))
            assert.equals("settings.ui.language.2", Schema.choiceLabelId("ui.language", 2))
            assert.equals("settings.off", Schema.choiceLabelId("board.pause", 1))
            assert.equals("settings.on", Schema.choiceLabelId("board.pause", 2))
            assert.is_nil(Schema.choiceLabelId("ui.scalePct", 1))
            assert.is_nil(Schema.choiceLabelId("look.returnSec", 6))
            assert.is_nil(Schema.choiceLabelId("nope", 1))
        end)

        it("lists one label per choice wherever labels exist", function()
            for _, def in ipairs(Schema.DEFS) do
                if def.choiceStringIds ~= nil then
                    assert.equals(#def.choices, #def.choiceStringIds, def.key)
                end
            end
        end)
    end)

    describe("next", function()
        it("steps up and down through the choices", function()
            assert.equals(1, Schema.next("steer.sensitivity", 0.5, 1))
            assert.equals(0.5, Schema.next("steer.sensitivity", 1, -1))
            assert.equals(3, Schema.next("steer.sensitivity", 2, 1))
            assert.equals("ga", Schema.next("ui.language", "en", 1))
        end)

        it("does not wrap at either end", function()
            assert.equals(6, Schema.next("steer.sensitivity", 6, 1))
            assert.equals(0.5, Schema.next("steer.sensitivity", 0.5, -1))
            assert.equals("ga", Schema.next("ui.language", "ga", 1))
            assert.equals("en", Schema.next("ui.language", "en", -1))
        end)

        it("flips a bool whichever way it is asked", function()
            assert.is_false(Schema.next("board.pause", true, 1))
            assert.is_true(Schema.next("board.pause", false, 1))
            assert.is_true(Schema.next("board.pause", false, -1))
        end)

        it("treats a missing direction as forward", function()
            assert.equals(1, Schema.next("steer.sensitivity", 0.5, nil))
        end)

        it(
            "returns the default for a value that is not a choice, and nil for an unknown key",
            function()
                assert.equals(2, Schema.next("steer.sensitivity", 2.5, 1))
                assert.is_nil(Schema.next("nope", 1, 1))
            end
        )
    end)

    describe("strings", function()
        it("has text for the page, every group, every setting and every choice label", function()
            local function has(id)
                assert.is_true(Taca.Strings.has(id), id)
                assert.is_true(Taca.Strings.label(id) ~= id, id)
                assert.is_true(Taca.Strings.speak(id) ~= id, id)
            end
            has("settings.title")
            has("settings.restore")
            has("settings.on")
            has("settings.off")
            for _, group in ipairs(Schema.groups()) do
                has("settings.group." .. group)
            end
            for _, def in ipairs(Schema.DEFS) do
                assert.is_string(def.stringId, def.key)
                has(def.stringId)
                for _, id in ipairs(def.choiceStringIds or {}) do
                    has(id)
                end
            end
        end)

        it("names each setting settings.<key>", function()
            for _, def in ipairs(Schema.DEFS) do
                assert.equals("settings." .. def.key, def.stringId)
            end
            assert.equals("Steering speed", Taca.Strings.label("settings.steer.sensitivity"))
            assert.equals("Restore defaults", Taca.Strings.label("settings.restore"))
            assert.equals("Off", Taca.Strings.label("settings.look.returnSec.1"))
            assert.equals("English", Taca.Strings.label("settings.ui.language.1"))
            assert.equals("Gaeilge", Taca.Strings.label("settings.ui.language.2"))
        end)

        it("keeps every label to four words or fewer", function()
            for id, entry in pairs(Taca.Strings.TABLES.en) do
                if string.find(id, "^settings%.") then
                    assert.is_true(wordCount(entry.label) <= 4, id)
                end
            end
        end)
    end)
end)
