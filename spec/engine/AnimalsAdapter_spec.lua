local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local State = require("spec.support.engine.state")

describe("AnimalsAdapter", function()
    local animals, world

    before_each(function()
        Load.groups({ "core", "engine" })
        FakeEngine.install()
        world = State.install()
        animals = Taca.AnimalsAdapter.new(Taca.Engine.new()).animals
    end)

    after_each(FakeEngine.uninstall)

    it("lists the farm's pens with food and water as percentages", function()
        world:addPen({
            id = "pen-1",
            name = "Cow Barn",
            animals = 24,
            food = { level = 2500, capacity = 10000 },
            water = { level = 500, capacity = 1000 },
        })
        assert.same({
            { id = "pen-1", name = "Cow Barn", foodPct = 25, waterPct = 50, count = 24 },
        }, animals.list())
    end)

    it("has no water level for a pen with automatic water", function()
        world:addPen({ id = "p", food = { level = 1, capacity = 10 }, water = "auto" })
        local pen = animals.list()[1]
        assert.equals(10, pen.foodPct)
        assert.is_nil(pen.waterPct)
    end)

    it("keeps two pens with the same name apart and skips other farms and unsaved pens", function()
        world:addPen({ id = "a", name = "Barn" })
        world:addPen({ id = "b", name = "Barn" })
        world:addPen({ id = "c", name = "Theirs", farmId = 2 })
        world:addPen({ name = "No id" })
        local list = animals.list()
        assert.equals(2, #list)
        assert.same({ "a", "b" }, { list[1].id, list[2].id })
    end)

    it("leaves out placeables that hold no animals", function()
        world.placeableSystem.placeables[1] = { ownerFarmId = 1 }
        assert.same({}, animals.list())
    end)

    it("degrades instead of throwing when the game lacks a method", function()
        local pen = world:addPen({ id = "p", food = { level = 1, capacity = 0 } })
        pen.getName = nil
        pen.getNumOfAnimals = nil
        assert.same({ { id = "p", name = "" } }, animals.list())
        FakeEngine.mission.placeableSystem = nil
        assert.same({}, animals.list())
    end)

    it("feeds the attention model as it expects", function()
        world:addPen({
            id = "p",
            name = "Pig Barn",
            food = { level = 100, capacity = 1000 },
            water = { level = 900, capacity = 1000 },
        })
        local attention = Taca.AttentionModel.new()
        attention:observeAnimals(animals.list(), 0)
        local items = attention:items()
        assert.equals(1, #items)
        assert.equals("food:p", items[1].key)
    end)
end)
