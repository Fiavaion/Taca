local Helper = require("spec.commands.helper")

describe("StateBuilder", function()
    local h

    before_each(function()
        h = Helper.new()
    end)

    describe("build", function()
        it("describes the player on foot", function()
            h.world.nowMs = 1234
            h.world.enterTarget = { id = "t1", name = "Fendt" }
            local state = Taca.StateBuilder.build(h.services)
            assert.equals(1234, state.nowMs)
            assert.equals("foot", state.context)
            assert.equals("walk", state.mode)
            assert.is_false(state.paused)
            assert.is_nil(state.overlay)
            assert.is_nil(state.vehicle)
            assert.same({ enterTarget = { id = "t1", name = "Fendt" } }, state.foot)
        end)

        it("describes the vehicle the player sits in", function()
            h.tractor({ speedKph = 7 })
            local state = Taca.StateBuilder.build(h.services)
            assert.equals("vehicle", state.context)
            assert.equals("drive", state.mode)
            assert.equals("t1", state.vehicle.id)
            assert.equals(7, state.vehicle.speedKph)
            assert.is_nil(state.foot)
        end)

        it("moves the mode machine with the player in and out of vehicles", function()
            h.tractor()
            Taca.StateBuilder.build(h.services)
            assert.equals("vehicle", h.services.modes.context)
            h.world:leave()
            local state = Taca.StateBuilder.build(h.services)
            assert.equals("foot", h.services.modes.context)
            assert.equals("walk", state.mode)
        end)

        it("reports pause and the open overlay", function()
            h.world.paused = true
            h.services.modes:openOverlay("board")
            local state = Taca.StateBuilder.build(h.services)
            assert.is_true(state.paused)
            assert.equals("board", state.overlay)
        end)

        it("hands out copies, so a command cannot change the farm through the snapshot", function()
            h.tractor()
            local state = Taca.StateBuilder.build(h.services)
            state.vehicle.lightsOn = true
            assert.is_false(h.world:vehicle().lightsOn)
        end)
    end)

    describe("tool readers", function()
        local state

        before_each(function()
            h.tractor()
            h.world:addTool("t1", { id = "a", canFold = true })
            h.world:addTool("t1", { id = "b", canLower = false })
            state = Taca.StateBuilder.build(h.services)
        end)

        it("finds the selected tool", function()
            assert.equals("a", Taca.StateBuilder.selectedTool(state).id)
        end)

        it("returns nil when nothing is selected or attached", function()
            state.vehicle.tools[1].selected = false
            assert.is_nil(Taca.StateBuilder.selectedTool(state))
            assert.is_nil(Taca.StateBuilder.selectedTool({ context = "foot" }))
        end)

        it("lists tools with a capability in attach order", function()
            local function ids(list)
                local out = {}
                for index = 1, #list do
                    out[index] = list[index].id
                end
                return out
            end
            assert.same({ "a" }, ids(Taca.StateBuilder.tools(state, "canFold")))
            assert.same({ "a" }, ids(Taca.StateBuilder.tools(state, "canLower")))
            assert.same({ "a", "b" }, ids(Taca.StateBuilder.tools(state)))
            assert.same({}, Taca.StateBuilder.tools({ context = "foot" }, "canFold"))
        end)
    end)

    describe("wanted", function()
        it("forces the state args.on names", function()
            assert.is_true(Taca.StateBuilder.wanted({ on = true }, true))
            assert.is_false(Taca.StateBuilder.wanted({ on = false }, false))
        end)

        it("flips the current state otherwise, ignoring a non-boolean on", function()
            assert.is_false(Taca.StateBuilder.wanted({}, true))
            assert.is_true(Taca.StateBuilder.wanted({ on = "yes" }, false))
        end)
    end)

    describe("confirmVehicle", function()
        it("passes when the vehicle reads back as asked", function()
            h.tractor({ lightsOn = true })
            assert.is_true(Taca.StateBuilder.confirmVehicle(h.ports, "lightsOn", true))
        end)

        it("fails when it does not, or when there is no vehicle", function()
            h.tractor()
            assert.same(
                { false, "failed" },
                { Taca.StateBuilder.confirmVehicle(h.ports, "lightsOn", true) }
            )
            h.world:leave()
            assert.same(
                { false, "failed" },
                { Taca.StateBuilder.confirmVehicle(h.ports, "lightsOn", false) }
            )
        end)
    end)
end)
