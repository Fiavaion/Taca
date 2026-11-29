local Load = require("spec.support.load")

describe("FieldAdvice", function()
    local ALL_RULES = { plough = true, lime = true, weeds = true }
    local NO_RULES = { plough = false, lime = false, weeds = false }

    local function field(overrides)
        local base = {
            id = 7,
            name = "7",
            areaHa = 2.4,
            crop = nil,
            stage = "empty",
            ground = "stubble",
            needsLime = false,
            needsPlough = false,
            hasWeeds = false,
            canFertilise = false,
        }
        for key, value in pairs(overrides or {}) do
            base[key] = value
        end
        return base
    end

    local function suggest(overrides, rules)
        return Taca.FieldAdvice.suggest(field(overrides), rules or ALL_RULES)
    end

    before_each(function()
        Load.core()
    end)

    describe("a crop that is ready or lost", function()
        it("suggests harvest for a ready crop", function()
            local advice = suggest({ stage = "ready", crop = "Wheat" })
            assert.same({
                fieldId = 7,
                action = "harvest",
                urgency = 90,
                icon = "field_harvest",
                stringId = "field.harvest",
                args = { field = "7", crop = "Wheat" },
            }, advice)
        end)

        it("suggests mowing ready grass, below a harvest in urgency", function()
            local advice = suggest({ stage = "ready", mown = true, crop = "Grass" })
            assert.equals("mow", advice.action)
            assert.equals("field.mow", advice.stringId)
            assert.is_true(advice.urgency < suggest({ stage = "ready" }).urgency)
        end)

        it("harvests whatever else is true of the field", function()
            local advice = suggest({
                stage = "ready",
                needsLime = true,
                needsPlough = true,
                hasWeeds = true,
                canFertilise = true,
            })
            assert.equals("harvest", advice.action)
        end)

        it("suggests cultivating a withered field, with its own text", function()
            local advice = suggest({ stage = "withered", crop = "Wheat", needsLime = true })
            assert.equals("cultivate", advice.action)
            assert.equals(50, advice.urgency)
            assert.equals("field_cultivate", advice.icon)
            assert.equals("field.withered", advice.stringId)
        end)
    end)

    describe("a growing crop", function()
        it("waits when nothing can be done", function()
            for _, stage in ipairs({ "growing", "sown" }) do
                local advice = suggest({ stage = stage, crop = "Wheat" })
                assert.equals("wait", advice.action, stage)
                assert.equals(0, advice.urgency)
                assert.equals("field_wait", advice.icon)
                assert.equals("field.growing", advice.stringId)
            end
        end)

        it("suggests weeding when there are weeds and the weed rule is on", function()
            local advice = suggest({ stage = "growing", hasWeeds = true, canFertilise = true })
            assert.equals("weed", advice.action)
            assert.equals(60, advice.urgency)
        end)

        it("does not suggest weeding when the weed rule is off", function()
            local advice = suggest({ stage = "growing", hasWeeds = true }, { weeds = false })
            assert.equals("wait", advice.action)
            local withFertiliser =
                suggest({ stage = "sown", hasWeeds = true, canFertilise = true }, NO_RULES)
            assert.equals("fertilise", withFertiliser.action)
        end)

        it("suggests fertilising when it is possible", function()
            local advice = suggest({ stage = "sown", canFertilise = true })
            assert.equals("fertilise", advice.action)
            assert.equals(40, advice.urgency)
            assert.equals("field.fertilise", advice.stringId)
        end)

        it("never suggests lime or ploughing for a standing crop", function()
            local advice = suggest({ stage = "growing", needsLime = true, needsPlough = true })
            assert.equals("wait", advice.action)
        end)
    end)

    describe("bare ground", function()
        it("suggests lime first when the field needs it and the lime rule is on", function()
            for _, stage in ipairs({ "harvested", "empty" }) do
                local advice = suggest({ stage = stage, needsLime = true, needsPlough = true })
                assert.equals("lime", advice.action, stage)
                assert.equals(55, advice.urgency)
            end
        end)

        it("skips lime when the lime rule is off", function()
            local advice = suggest(
                { stage = "harvested", needsLime = true, ground = "cultivated" },
                { lime = false, plough = true }
            )
            assert.equals("sow", advice.action)
        end)

        it("suggests ploughing when needed and the plough rule is on", function()
            local advice = suggest({ stage = "harvested", needsPlough = true })
            assert.equals("plough", advice.action)
            assert.equals(50, advice.urgency)
        end)

        it("skips ploughing when the plough rule is off", function()
            local advice = suggest({ stage = "harvested", needsPlough = true }, { plough = false })
            assert.equals("cultivate", advice.action)
        end)

        it("suggests cultivating stubble, grass and other ground", function()
            for _, ground in ipairs({ "stubble", "grass", "other" }) do
                local advice = suggest({ stage = "harvested", ground = ground })
                assert.equals("cultivate", advice.action, ground)
                assert.equals(45, advice.urgency)
            end
        end)

        it("suggests sowing ground that is ready for seed", function()
            for _, ground in ipairs({ "cultivated", "ploughed" }) do
                local advice = suggest({ stage = "empty", ground = ground })
                assert.equals("sow", advice.action, ground)
                assert.equals("field_sow", advice.icon)
            end
        end)
    end)

    describe("rules", function()
        it("never produces advice for a rule that is off", function()
            local stages = { "empty", "sown", "growing", "ready", "withered", "harvested" }
            local grounds = { "stubble", "cultivated", "ploughed", "sown", "grass", "other" }
            for _, stage in ipairs(stages) do
                for _, ground in ipairs(grounds) do
                    local advice = suggest({
                        stage = stage,
                        ground = ground,
                        needsLime = true,
                        needsPlough = true,
                        hasWeeds = true,
                        canFertilise = true,
                    }, NO_RULES)
                    assert.is_not.equals("lime", advice.action)
                    assert.is_not.equals("plough", advice.action)
                    assert.is_not.equals("weed", advice.action)
                end
            end
        end)

        it("treats missing rules as all off", function()
            local advice =
                Taca.FieldAdvice.suggest(field({ stage = "harvested", needsLime = true }))
            assert.equals("cultivate", advice.action)
        end)
    end)

    describe("unknown stage", function()
        it("waits with its own text rather than guessing", function()
            local advice = suggest({ stage = "mystery" })
            assert.equals("wait", advice.action)
            assert.equals("field.wait", advice.stringId)
        end)
    end)

    describe("result shape", function()
        it("carries the field id, name and crop, with an icon per action", function()
            local advice = suggest({ id = 12, name = "Home", stage = "ready", crop = "Barley" })
            assert.equals(12, advice.fieldId)
            assert.same({ field = "Home", crop = "Barley" }, advice.args)
        end)

        it("only emits string ids that exist", function()
            local stages = { "empty", "sown", "growing", "ready", "withered", "harvested", "?" }
            local grounds = { "stubble", "cultivated", "other" }
            for _, stage in ipairs(stages) do
                for _, ground in ipairs(grounds) do
                    for mask = 0, 15 do
                        local advice = suggest({
                            stage = stage,
                            ground = ground,
                            needsLime = mask % 2 == 1,
                            needsPlough = math.floor(mask / 2) % 2 == 1,
                            hasWeeds = math.floor(mask / 4) % 2 == 1,
                            canFertilise = math.floor(mask / 8) % 2 == 1,
                        })
                        assert.is_true(Taca.Strings.has(advice.stringId), advice.stringId)
                    end
                end
            end
        end)
    end)

    describe("TOOL_FOR", function()
        it("names the tool kinds each step needs", function()
            local tools = Taca.FieldAdvice.TOOL_FOR
            assert.same({ "header" }, tools.harvest)
            assert.same({ "mower" }, tools.mow)
            assert.same({ "plough" }, tools.plough)
            assert.same({ "cultivator" }, tools.cultivate)
            assert.same({ "spreader" }, tools.lime)
            assert.same({ "seeder" }, tools.sow)
            assert.same({ "spreader", "sprayer", "fertiliser" }, tools.fertilise)
            assert.same({ "sprayer" }, tools.weed)
        end)
    end)

    describe("sort", function()
        local function row(id, urgency)
            return { fieldId = id, urgency = urgency }
        end

        local function order(list)
            local out = {}
            for index, entry in ipairs(list) do
                out[index] = entry.fieldId
            end
            return out
        end

        it("puts the most urgent first and breaks ties by field id", function()
            local sorted = Taca.FieldAdvice.sort({
                row(3, 45),
                row(1, 45),
                row(9, 90),
                row(2, 0),
                row(5, 45),
            })
            assert.same({ 9, 1, 3, 5, 2 }, order(sorted))
        end)

        it("compares numeric ids as numbers, so 10 comes after 9", function()
            local sorted = Taca.FieldAdvice.sort({ row(10, 45), row(9, 45), row(2, 45) })
            assert.same({ 2, 9, 10 }, order(sorted))
        end)

        it("falls back to text order for ids that are not both numbers", function()
            local sorted = Taca.FieldAdvice.sort({ row("b", 1), row(7, 1), row("a", 1) })
            assert.same({ 7, "a", "b" }, order(sorted))
        end)

        it("gives the same order whatever order the list arrives in", function()
            local list = { row(4, 50), row(2, 50), row(3, 90), row(1, 50) }
            local reversed = { list[4], list[3], list[2], list[1] }
            assert.same(order(Taca.FieldAdvice.sort(list)), order(Taca.FieldAdvice.sort(reversed)))
        end)

        it("returns a new list and leaves the input alone", function()
            local list = { row(2, 1), row(1, 9) }
            local sorted = Taca.FieldAdvice.sort(list)
            assert.same({ 2, 1 }, order(list))
            assert.same({ 1, 2 }, order(sorted))
        end)

        it("sorts an empty list", function()
            assert.same({}, Taca.FieldAdvice.sort({}))
        end)
    end)

    describe("fromScans", function()
        it("gives one advice per scanned field, most urgent first", function()
            local list = Taca.FieldAdvice.fromScans({
                field({ id = 1, stage = "growing" }),
                field({ id = 2, stage = "ready", crop = "WHEAT" }),
                field({ id = 3, stage = "withered" }),
            }, ALL_RULES)
            local got = {}
            for index, advice in ipairs(list) do
                got[index] = advice.fieldId .. ":" .. advice.action
            end
            assert.same({ "2:harvest", "3:cultivate", "1:wait" }, got)
        end)

        it("is empty before any field has been scanned", function()
            assert.same({}, Taca.FieldAdvice.fromScans({}, ALL_RULES))
        end)
    end)
end)
