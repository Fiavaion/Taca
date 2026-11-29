local Load = require("spec.support.load")

describe("WheelConfig", function()
    local C

    before_each(function()
        Load.core()
        C = Taca.WheelConfig
    end)

    describe("validate", function()
        it("passes for the shipped rings", function()
            local ok, problems = C.validate()
            assert.same({}, problems)
            assert.is_true(ok)
        end)

        it("reports a ring over 8 units", function()
            C.RINGS.foot[1][2].weight = 2
            C.RINGS.foot[1][3].weight = 2
            local ok, problems = C.validate()
            assert.is_false(ok)
            assert.matches("foot ring 1: too_heavy", problems[1])
        end)

        it("reports a bad weight", function()
            C.RINGS.foot[1][2].weight = 3
            local ok, problems = C.validate()
            assert.is_false(ok)
            assert.matches("foot ring 1: weight", problems[1])
        end)

        it("reports more than 8 slices", function()
            for _ = 1, 3 do
                C.RINGS.foot[1][#C.RINGS.foot[1] + 1] = { id = "game.pause" }
            end
            local ok, problems = C.validate()
            assert.is_false(ok)
            assert.matches("more than 8 slices", problems[1])
        end)

        it("reports more than two rings in a context", function()
            C.RINGS.vehicle[3] = Taca.Util.deepCopy(C.RINGS.vehicle[1])
            local ok, problems = C.validate()
            assert.is_false(ok)
            assert.matches("more than 2 rings", problems[1])
        end)

        it("reports a command that moves between rings of one context", function()
            local second = C.RINGS.vehicle[2]
            second[2], second[7] = second[7], second[2]
            local ok, problems = C.validate()
            assert.is_false(ok)
            assert.is_true(#problems >= 1)
            local text = table.concat(problems, "\n")
            assert.matches("wheel.more moved from slice 7", text)
        end)

        it("reports a command with no string", function()
            C.RINGS.foot[1][2].id = "nothing.here"
            local ok, problems = C.validate()
            assert.is_false(ok)
            assert.same({ "no string cmd.nothing.here" }, problems)
        end)

        it("does not mind the same command in different contexts", function()
            C.RINGS.foot[1][2].id = "vehicle.stop"
            assert.is_true(C.validate())
        end)
    end)

    describe("ring", function()
        it("returns the rings by context and index", function()
            assert.equals("work.start", C.ring("vehicle", 1)[2].id)
            assert.equals("vehicle.engine", C.ring("vehicle", 2)[2].id)
            assert.equals("foot.enter", C.ring("foot", 1)[1].id)
        end)

        it("returns nil for an unknown context or index", function()
            assert.is_nil(C.ring("boat", 1))
            assert.is_nil(C.ring("vehicle", 3))
            assert.is_nil(C.ring("vehicle", 0))
            assert.is_nil(C.ring("foot", 2))
        end)

        it("is identical across ten openings", function()
            local first = C.ring("vehicle", 1)
            for _ = 1, 10 do
                assert.same(first, C.ring("vehicle", 1))
            end
        end)

        it("returns copies, so a caller cannot move a slice", function()
            local mine = C.ring("vehicle", 1)
            mine[1].id = "hacked"
            table.remove(mine, 2)
            assert.equals("vehicle.stop", C.ring("vehicle", 1)[1].id)
            assert.equals(7, #C.ring("vehicle", 1))
        end)

        it("puts vehicle.stop first with weight 2 in every vehicle ring", function()
            for ringIndex = 1, C.ringCount("vehicle") do
                local first = C.ring("vehicle", ringIndex)[1]
                assert.equals("vehicle.stop", first.id)
                assert.equals(2, first.weight)
            end
        end)

        it("puts wheel.more in the same slice of both vehicle rings", function()
            local a, b = C.ring("vehicle", 1), C.ring("vehicle", 2)
            assert.equals("wheel.more", a[#a].id)
            assert.equals("wheel.more", b[#b].id)
            assert.equals(#a, #b)
        end)

        it("fits every shipped ring on the wheel", function()
            for _, context in ipairs({ "vehicle", "foot" }) do
                for ringIndex = 1, C.ringCount(context) do
                    assert.is_table(Taca.WheelLayout.sectors(C.ring(context, ringIndex)))
                end
            end
        end)
    end)

    describe("ringCount and nextRing", function()
        it("counts rings and treats an unknown context as none", function()
            assert.equals(2, C.ringCount("vehicle"))
            assert.equals(1, C.ringCount("foot"))
            assert.equals(0, C.ringCount("boat"))
        end)

        it("wraps to the first ring", function()
            assert.equals(2, C.nextRing("vehicle", 1))
            assert.equals(1, C.nextRing("vehicle", 2))
            assert.equals(1, C.nextRing("foot", 1))
            assert.is_nil(C.nextRing("boat", 1))
        end)
    end)

    describe("commandIds", function()
        it("lists every id once, sorted", function()
            local ids = C.commandIds()
            local sorted = {}
            for index, id in ipairs(ids) do
                sorted[index] = id
            end
            table.sort(sorted)
            assert.same(sorted, ids)
            for index = 2, #ids do
                assert.not_equals(ids[index - 1], ids[index])
            end
        end)

        it("includes both rings and the foot ring", function()
            local set = {}
            for _, id in ipairs(C.commandIds()) do
                set[id] = true
            end
            for _, id in ipairs({
                "vehicle.stop",
                "vehicle.engine",
                "wheel.more",
                "foot.enter",
                "fleet.picker",
            }) do
                assert.is_true(set[id], id)
            end
            assert.equals(19, #C.commandIds())
        end)

        it("has a label and speak string for every id", function()
            for _, id in ipairs(C.commandIds()) do
                assert.is_true(Taca.Strings.has("cmd." .. id), id)
                assert.not_equals("cmd." .. id, Taca.Strings.label("cmd." .. id))
                assert.not_equals("cmd." .. id, Taca.Strings.speak("cmd." .. id))
            end
        end)
    end)
end)
