local Load = require("spec.support.load")

describe("SelfTest", function()
    local full

    local function join(lines)
        return table.concat(lines, "\n")
    end

    before_each(function()
        Load.core()
        full = {
            modVersion = "0.1.0.0",
            gameVersion = "1.25.0.0",
            descVersion = 114,
            hooks = { "c", "a", "b" },
            actions = { "Y", "X" },
            specializations = { "tacaVehicle" },
            settingsPath = "C:/Users/p/Documents/My Games/FarmingSimulator2025/modSettings/FS25_Taca/",
            commandCount = 42,
            stringCount = 180,
            language = "en",
            failures = {},
            conflicts = {},
            openItems = {},
        }
    end)

    describe("build", function()
        it("produces the exact block, one item per line, lists sorted", function()
            assert.equals(
                join({
                    "self-test begin",
                    "mod version: 0.1.0.0",
                    "game version: 1.25.0.0",
                    "desc version: 114",
                    "hooks (3): a, b, c",
                    "actions (2): X, Y",
                    "specializations (1): tacaVehicle",
                    "commands: 42",
                    "strings: 180 (en)",
                    "settings path: C:/Users/p/Documents/My Games/FarmingSimulator2025/modSettings/FS25_Taca/",
                    "failures (0): none",
                    "conflicts (0): none",
                    "open items (0): none",
                    "self-test end: OK",
                }),
                join(Taca.SelfTest.build(full))
            )
        end)

        it("prints unknown, 0 and none for missing fields", function()
            assert.equals(
                join({
                    "self-test begin",
                    "mod version: unknown",
                    "game version: unknown",
                    "desc version: unknown",
                    "hooks (0): none",
                    "actions (0): none",
                    "specializations (0): none",
                    "commands: 0",
                    "strings: 0 (unknown)",
                    "settings path: unknown",
                    "failures (0): none",
                    "conflicts (0): none",
                    "open items (0): none",
                    "self-test end: OK",
                }),
                join(Taca.SelfTest.build({}))
            )
        end)

        it("accepts no info table at all", function()
            local lines = Taca.SelfTest.build()
            assert.equals("self-test begin", lines[1])
            assert.equals("self-test end: OK", lines[#lines])
        end)

        it("ends in CHECK when there is a failure", function()
            full.failures = { "hook.b", "hook.a" }
            local lines = Taca.SelfTest.build(full)
            assert.equals("failures (2): hook.a, hook.b", lines[11])
            assert.equals("self-test end: CHECK", lines[#lines])
        end)

        it("ends in CHECK when there is a conflict", function()
            full.conflicts = { "FS25_Other" }
            local lines = Taca.SelfTest.build(full)
            assert.equals("conflicts (1): FS25_Other", lines[12])
            assert.equals("self-test end: CHECK", lines[#lines])
        end)

        it("lists open items without changing the verdict", function()
            full.openItems = { "second thing", "first thing" }
            local lines = Taca.SelfTest.build(full)
            assert.equals("open items (2): first thing, second thing", lines[13])
            assert.equals("self-test end: OK", lines[#lines])
        end)

        it("is the same for the same facts however the lists were ordered", function()
            local other = {}
            for key, value in pairs(full) do
                other[key] = value
            end
            other.hooks = { "b", "c", "a" }
            assert.same(Taca.SelfTest.build(full), Taca.SelfTest.build(other))
        end)

        it("does not reorder the caller's lists", function()
            Taca.SelfTest.build(full)
            assert.same({ "c", "a", "b" }, full.hooks)
        end)

        it("gives every line as one line", function()
            for _, line in ipairs(Taca.SelfTest.build(full)) do
                assert.is_nil(line:find("\n", 1, true))
            end
        end)
    end)

    describe("write", function()
        it("sends each line through Log.always, even at the quietest level", function()
            local seen = Load.captureLog("error")
            Taca.SelfTest.write({ "self-test begin", "commands: 100%", "self-test end: OK" })
            assert.same({
                "[Taca] INFO self-test begin",
                "[Taca] INFO commands: 100%",
                "[Taca] INFO self-test end: OK",
            }, seen)
        end)
    end)

    describe("passed", function()
        it("is true for a clean block and false when a check is needed", function()
            assert.is_true(Taca.SelfTest.passed(Taca.SelfTest.build(full)))
            full.failures = { "x" }
            assert.is_false(Taca.SelfTest.passed(Taca.SelfTest.build(full)))
        end)

        it("is false for an empty or unfinished block", function()
            assert.is_false(Taca.SelfTest.passed({}))
            assert.is_false(Taca.SelfTest.passed({ "self-test begin" }))
        end)
    end)
end)
