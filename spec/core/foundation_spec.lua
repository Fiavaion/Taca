local Load = require("spec.support.load")

describe("Log", function()
    local lines

    before_each(function()
        Load.core()
        lines = Load.captureLog("warn")
    end)

    it("prefixes every line and filters by level (DIA-5)", function()
        Taca.Log.error("bad %d", 1)
        Taca.Log.warn("careful")
        Taca.Log.info("hidden")
        Taca.Log.debug("hidden")
        assert.same({ "[Taca] ERROR bad 1", "[Taca] WARN careful" }, lines)
    end)

    it("is quiet by default: info is dropped until the level is raised", function()
        Load.core()
        local fresh = {}
        Taca.Log.setSink(function(line)
            fresh[#fresh + 1] = line
        end)
        Taca.Log.info("hidden")
        assert.equals(0, #fresh)
        assert.is_true(Taca.Log.setLevel("info"))
        Taca.Log.info("shown")
        assert.same({ "[Taca] INFO shown" }, fresh)
        assert.is_false(Taca.Log.setLevel("loud"))
    end)

    it("writes 'always' lines whatever the level", function()
        Taca.Log.setLevel("error")
        Taca.Log.always("self-test %s", "ok")
        assert.same({ "[Taca] INFO self-test ok" }, lines)
        Taca.Log.info("hidden again")
        assert.equals(1, #lines)
    end)

    it("survives a bad format string and a missing sink", function()
        Taca.Log.warn("%d", "not a number")
        assert.equals("[Taca] WARN %d", lines[1])
        Taca.Log.setSink(nil)
        Taca.Log.error("dropped")
    end)
end)

describe("Strings", function()
    local lines

    before_each(function()
        Load.core()
        lines = Load.captureLog("warn")
    end)

    it("returns label and speak text and fills placeholders", function()
        Taca.Strings.add("en", { ["t.hello"] = { label = "Hi {name}", speak = "Hello {name}" } })
        assert.equals("Hi Fendt", Taca.Strings.label("t.hello", { name = "Fendt" }))
        assert.equals("Hello Fendt", Taca.Strings.speak("t.hello", { name = "Fendt" }))
        assert.equals("Hi {name}", Taca.Strings.label("t.hello"))
    end)

    it("returns the id for a missing string and warns once", function()
        assert.equals("t.none", Taca.Strings.label("t.none"))
        assert.equals("t.none", Taca.Strings.speak("t.none"))
        assert.equals(1, #lines)
        assert.is_false(Taca.Strings.has("t.none"))
    end)

    it("switches language and falls back to English for a missing id", function()
        Taca.Strings.add("en", { ["t.a"] = { label = "Field", speak = "Field" } })
        Taca.Strings.add("en", { ["t.b"] = { label = "Stop", speak = "Stop" } })
        Taca.Strings.add("ga", { ["t.a"] = { label = "Gort", speak = "Gort" } })
        assert.is_false(Taca.Strings.setLanguage("xx"))
        assert.is_true(Taca.Strings.setLanguage("ga"))
        assert.equals("ga", Taca.Strings.language())
        assert.equals("Gort", Taca.Strings.label("t.a"))
        assert.equals("Stop", Taca.Strings.label("t.b"))
        assert.same({ "en", "ga" }, Taca.Strings.languages())
    end)

    it("logs a duplicate id", function()
        Taca.Strings.add("en", { ["t.dup"] = { label = "A", speak = "A" } })
        Taca.Strings.add("en", { ["t.dup"] = { label = "B", speak = "B" } })
        assert.is_truthy(lines[1]:find("duplicate id t.dup"))
    end)

    it("ships no id twice", function()
        assert.same({}, Taca.Strings.DUPLICATES)
    end)

    it("gives every English entry a non-empty label and speak text (D12)", function()
        for id, entry in pairs(Taca.Strings.TABLES.en) do
            assert.is_string(entry.label, id)
            assert.is_string(entry.speak, id)
            assert.is_true(#entry.label > 0, id)
            assert.is_true(#entry.speak > 0, id)
        end
    end)

    it("keeps command and reason labels to at most 3 words (ACT-4)", function()
        for id, entry in pairs(Taca.Strings.TABLES.en) do
            if id:find("^cmd%.") or id:find("^reason%.") then
                assert.is_true(Taca.Util.wordCount(entry.label) <= 3, id .. ": " .. entry.label)
            end
        end
    end)
end)

describe("Reasons", function()
    before_each(function()
        Load.core()
    end)

    it("has a string for every code", function()
        for _, code in ipairs(Taca.Reasons.LIST) do
            assert.is_true(Taca.Reasons.isCode(code))
            assert.is_true(Taca.Strings.has(Taca.Reasons.stringId(code)), code)
        end
    end)

    it("maps an unknown code to the generic failure string", function()
        assert.is_false(Taca.Reasons.isCode("nonsense"))
        assert.equals("reason.failed", Taca.Reasons.stringId("nonsense"))
    end)
end)

describe("Util", function()
    before_each(function()
        Load.core()
    end)

    it("clamps, signs, rounds and interpolates", function()
        assert.equals(1, Taca.Util.clamp(5, -1, 1))
        assert.equals(-1, Taca.Util.clamp(-5, -1, 1))
        assert.equals(0.5, Taca.Util.clamp(0.5, -1, 1))
        assert.same({ 1, -1, 0 }, { Taca.Util.sign(3), Taca.Util.sign(-3), Taca.Util.sign(0) })
        assert.equals(2, Taca.Util.round(1.5))
        assert.equals(1.23, Taca.Util.round(1.234, 2))
        assert.equals(5, Taca.Util.lerp(0, 10, 0.5))
    end)

    it("copies shallowly and deeply", function()
        local inner = { 1 }
        local source = { a = inner }
        assert.equals(inner, Taca.Util.copy(source).a)
        local deep = Taca.Util.deepCopy(source)
        assert.are_not.equal(inner, deep.a)
        assert.same(source, deep)
    end)

    it("finds, counts and sorts", function()
        assert.equals(2, Taca.Util.indexOf({ "a", "b" }, "b"))
        assert.is_nil(Taca.Util.indexOf({ "a" }, "z"))
        assert.equals(3, Taca.Util.wordCount("  Start  the work "))
        assert.same({ "a", "b", "c" }, Taca.Util.sortedKeys({ c = 1, a = 1, b = 1 }))
        assert.equals("Fendt 942", Taca.Util.shortName("Fendt 942 Vario Gen7", 2))
        assert.equals("Fendt", Taca.Util.shortName("Fendt", 2))
    end)
end)

describe("Safe", function()
    local lines

    before_each(function()
        Load.core()
        lines = Load.captureLog("warn")
    end)

    it("passes results through, including nils", function()
        local ok, a, b, c = Taca.Safe.call("t", function()
            return 1, nil, 3
        end)
        assert.same({ true, 1, nil, 3 }, { ok, a, b, c })
    end)

    it("catches a throw and a missing function, logging each tag once", function()
        for _ = 1, 3 do
            assert.is_false(Taca.Safe.call("vehicle.setMotor", function()
                error("nil call")
            end))
            assert.is_false(Taca.Safe.call("vehicle.gone", nil))
        end
        assert.equals(2, #lines)
        assert.same({ "vehicle.gone", "vehicle.setMotor" }, Taca.Safe.failures())
        Taca.Safe.reset()
        assert.same({}, Taca.Safe.failures())
    end)
end)

describe("HookLedger", function()
    local ledger, owner, trace

    before_each(function()
        Load.core()
        ledger = Taca.HookLedger.new()
        trace = {}
        owner = {
            fn = function(a)
                trace[#trace + 1] = "original:" .. tostring(a)
                return "result", a
            end,
        }
    end)

    it("overwrites with access to the original and restores it", function()
        local original = owner.fn
        assert.is_true(ledger:overwrite(owner, "fn", "owner.fn", function(superFunc, a)
            trace[#trace + 1] = "hook"
            return superFunc(a)
        end))
        assert.same({ "result", 7 }, { owner.fn(7) })
        assert.same({ "hook", "original:7" }, trace)
        assert.equals(1, ledger:count())
        assert.same({ "owner.fn" }, ledger:names())

        assert.same({ 1, 0 }, { ledger:restoreAll() })
        assert.equals(original, owner.fn)
        assert.equals(0, ledger:count())
    end)

    it("appends and prepends without changing return values", function()
        ledger:append(owner, "fn", "after", function(a)
            trace[#trace + 1] = "after:" .. a
        end)
        ledger:prepend(owner, "fn", "before", function(a)
            trace[#trace + 1] = "before:" .. a
        end)
        assert.same({ "result", 1 }, { owner.fn(1) })
        assert.same({ "before:1", "original:1", "after:1" }, trace)
    end)

    it("refuses to hook something that is not a function", function()
        assert.is_false(ledger:overwrite(owner, "missing", "x", function() end))
        assert.equals(0, ledger:count())
    end)

    it("leaves another mod's later hook intact and turns ours into a pass-through", function()
        ledger:prepend(owner, "fn", "ours", function()
            trace[#trace + 1] = "ours"
        end)
        local ourWrapper = owner.fn
        owner.fn = function(a)
            trace[#trace + 1] = "theirs"
            return ourWrapper(a)
        end
        local theirs = owner.fn

        assert.same({ 0, 1 }, { ledger:restoreAll() })
        assert.equals(theirs, owner.fn)
        owner.fn(2)
        assert.same({ "theirs", "original:2" }, trace)
    end)

    it("does not stack hooks across reloads (D10)", function()
        local original = owner.fn
        for _ = 1, 3 do
            local session = Taca.HookLedger.new()
            session:prepend(owner, "fn", "ours", function()
                trace[#trace + 1] = "ours"
            end)
            owner.fn(1)
            session:restoreAll()
        end
        assert.equals(original, owner.fn)
        assert.same({ "ours", "original:1", "ours", "original:1", "ours", "original:1" }, trace)
    end)
end)
