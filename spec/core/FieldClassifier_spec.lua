local Load = require("spec.support.load")

describe("FieldClassifier", function()
    local RULES = { plough = true, lime = true, weeds = true }

    local function raw(overrides)
        local base = {
            id = 3,
            name = "3",
            areaHa = 1.5,
            ground = "SOWN",
            fruit = "WHEAT",
            crop = "Wheat",
            growing = false,
            harvestable = false,
            preparable = false,
            cut = false,
            withered = false,
            witherIsHarvest = false,
            regrows = false,
            limeLevel = 2,
            plowLevel = 1,
            sprayLevel = 2,
            sprayMax = 2,
            weedState = 0,
            infoReplaced = false,
        }
        for key, value in pairs(overrides or {}) do
            base[key] = value
        end
        return base
    end

    local function bare(overrides)
        local base = raw(overrides)
        base.fruit = nil
        base.crop = nil
        return base
    end

    local function classify(overrides)
        return Taca.FieldClassifier.classify(raw(overrides))
    end

    local function action(snapshot)
        return Taca.FieldAdvice.suggest(snapshot, RULES).action
    end

    before_each(function()
        Load.core()
    end)

    it("carries the identity through", function()
        local snapshot = classify({ growing = true })
        assert.equals(3, snapshot.id)
        assert.equals("3", snapshot.name)
        assert.equals(1.5, snapshot.areaHa)
        assert.equals("Wheat", snapshot.crop)
    end)

    it("returns nothing for ground that is not farmland", function()
        assert.is_nil(classify({ ground = "NONE" }))
    end)

    describe("stage", function()
        it("reads the predicates in a fixed order", function()
            assert.equals("growing", classify({ growing = true }).stage)
            assert.equals("ready", classify({ harvestable = true }).stage)
            assert.equals("ready", classify({ preparable = true }).stage)
            assert.equals("harvested", classify({ cut = true }).stage)
            assert.equals("withered", classify({ withered = true }).stage)
            assert.equals("empty", Taca.FieldClassifier.classify(bare()).stage)
        end)

        it("lets cut win over everything and withered win over harvestable", function()
            local all = { cut = true, withered = true, growing = true, harvestable = true }
            assert.equals("harvested", classify(all).stage)
            assert.equals("withered", classify({ withered = true, harvestable = true }).stage)
        end)

        it("treats a cover crop whose withered state is its harvest state as spent", function()
            local snapshot = classify({
                fruit = "OILSEEDRADISH",
                withered = true,
                witherIsHarvest = true,
                harvestable = true,
            })
            assert.equals("harvested", snapshot.stage)
            assert.equals("cultivate", action(snapshot))
        end)

        it("says unknown, and so advises waiting, when no predicate holds", function()
            local snapshot = classify({})
            assert.equals("unknown", snapshot.stage)
            assert.equals("wait", action(snapshot))
        end)
    end)

    describe("grass", function()
        it("is mown when ready", function()
            local snapshot = classify({ fruit = "GRASS", ground = "GRASS", harvestable = true })
            assert.is_true(snapshot.mown)
            assert.equals("mow", action(snapshot))
        end)

        it("grows back after a cut and is never called harvested", function()
            local snapshot = classify({ fruit = "MEADOW", ground = "GRASS_CUT", cut = true })
            assert.equals("growing", snapshot.stage)
            assert.equals("grass", snapshot.ground)
            assert.equals("wait", action(snapshot))
        end)

        it("treats any regrowing crop the same after a cut", function()
            assert.equals("growing", classify({ cut = true, regrows = true }).stage)
        end)

        it("does not call an ordinary crop mown", function()
            assert.is_false(classify({ harvestable = true }).mown)
            assert.is_false(Taca.FieldClassifier.classify(bare()).mown)
        end)
    end)

    describe("ground", function()
        it("maps every known ground id to a word FieldAdvice knows", function()
            local known = {
                stubble = true,
                cultivated = true,
                ploughed = true,
                sown = true,
                grass = true,
                other = true,
            }
            for member, word in pairs(Taca.FieldClassifier.GROUND) do
                assert.is_true(known[word], member)
                assert.equals(word, Taca.FieldClassifier.classify(bare({ ground = member })).ground)
            end
        end)

        it("reads an unmatched ground as other, which asks for cultivation", function()
            local unmatched = bare()
            unmatched.ground = nil
            for _, reading in ipairs({ bare({ ground = "SOMETHING_NEW" }), unmatched }) do
                local snapshot = Taca.FieldClassifier.classify(reading)
                assert.equals("other", snapshot.ground)
                assert.equals("cultivate", action(snapshot))
            end
        end)

        it("calls harvested ground stubble whatever the ground id says", function()
            assert.equals("stubble", classify({ cut = true, ground = "SOWN" }).ground)
        end)

        it("advises sowing on worked bare ground", function()
            for _, ground in ipairs({ "CULTIVATED", "PLOWED", "SEEDBED", "STUBBLE_TILLAGE" }) do
                assert.equals(
                    "sow",
                    action(Taca.FieldClassifier.classify(bare({ ground = ground })))
                )
            end
        end)
    end)

    describe("needs", function()
        it("needs lime and plough only at level zero", function()
            local snapshot = classify({ cut = true, limeLevel = 0, plowLevel = 0 })
            assert.is_true(snapshot.needsLime)
            assert.is_true(snapshot.needsPlough)
            snapshot = classify({ cut = true, limeLevel = 1, plowLevel = 3 })
            assert.is_false(snapshot.needsLime)
            assert.is_false(snapshot.needsPlough)
        end)

        it("never guesses a need from a value that was not read", function()
            local reading = raw({ growing = true })
            reading.limeLevel = nil
            reading.plowLevel = nil
            reading.weedState = nil
            reading.sprayLevel = nil
            local snapshot = Taca.FieldClassifier.classify(reading)
            assert.is_false(snapshot.needsLime)
            assert.is_false(snapshot.needsPlough)
            assert.is_false(snapshot.hasWeeds)
            assert.is_false(snapshot.canFertilise)
        end)

        it("sees weeds at any state above zero", function()
            assert.is_true(classify({ growing = true, weedState = 1 }).hasWeeds)
            assert.is_false(classify({ growing = true, weedState = 0 }).hasWeeds)
        end)

        it("can fertilise a growing crop below the top spray level only", function()
            assert.is_true(classify({ growing = true, sprayLevel = 1 }).canFertilise)
            assert.is_false(classify({ growing = true, sprayLevel = 2 }).canFertilise)
            assert.is_false(classify({ harvestable = true, sprayLevel = 0 }).canFertilise)
        end)

        it("leaves lime and fertiliser alone when another mod owns that information", function()
            local snapshot = classify({
                growing = true,
                infoReplaced = true,
                limeLevel = 0,
                sprayLevel = 0,
                plowLevel = 0,
            })
            assert.is_false(snapshot.needsLime)
            assert.is_false(snapshot.canFertilise)
            assert.is_true(snapshot.needsPlough)
        end)
    end)

    it("produces advice with a shipped string for every stage and ground", function()
        local flags = { "growing", "harvestable", "preparable", "cut", "withered" }
        local grounds = { "PLOWED", "CULTIVATED", "SOWN", "GRASS", "HARVEST_READY", "X" }
        for _, fruit in ipairs({ "WHEAT", "GRASS" }) do
            for _, flag in ipairs(flags) do
                for _, ground in ipairs(grounds) do
                    local snapshot = classify({ fruit = fruit, ground = ground, [flag] = true })
                    local advice = Taca.FieldAdvice.suggest(snapshot, RULES)
                    assert.is_true(Taca.Strings.has(advice.stringId), advice.stringId)
                end
            end
        end
    end)
end)
