local Helper = require("spec.commands.helper")

describe("SmartHint", function()
    local h

    before_each(function()
        h = Helper.new()
    end)

    local function pick()
        return Taca.SmartHint.pick(h.services.state())
    end

    it("offers to get in when a vehicle is in reach on foot", function()
        h.world:addVehicle({ id = "t1", name = "Fendt 942" })
        h.world.enterTarget = { id = "t1", name = "Fendt 942" }
        assert.same({
            command = "foot.enter",
            args = {},
            stringId = "cmd.foot.enter",
            textArgs = { name = "Fendt 942" },
        }, pick())
    end)

    it("offers nothing on foot with nothing in reach", function()
        assert.is_nil(pick())
    end)

    it("offers to attach a tool in range when the vehicle is nearly stopped", function()
        h.tractor({ speedKph = 1.5, attachTarget = { id = "p1", name = "Plough" } })
        assert.same({
            command = "tool.attach",
            args = {},
            stringId = "cmd.tool.attach",
            textArgs = { name = "Plough" },
        }, pick())
    end)

    it("offers nothing at 2 km/h or more, forwards or in reverse", function()
        local vehicle = h.tractor({ speedKph = 2, attachTarget = { id = "p1", name = "Plough" } })
        assert.is_nil(pick())
        vehicle.speedKph = -3
        assert.is_nil(pick())
    end)

    it("offers nothing when the speed is unknown", function()
        local vehicle = h.tractor({ attachTarget = { id = "p1", name = "Plough" } })
        vehicle.speedKph = nil
        assert.is_nil(pick())
    end)

    it("offers nothing in a vehicle with nothing in range", function()
        h.tractor()
        assert.is_nil(pick())
    end)

    it("names a string that exists for every hint", function()
        h.world.enterTarget = { id = "t1", name = "Fendt" }
        assert.is_true(Taca.Strings.has(pick().stringId))
        h.tractor({ attachTarget = { id = "p1", name = "Plough" } })
        assert.is_true(Taca.Strings.has(pick().stringId))
    end)
end)
