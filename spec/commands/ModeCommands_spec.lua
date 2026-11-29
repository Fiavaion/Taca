local Helper = require("spec.commands.helper")

describe("ModeCommands", function()
    local h, world

    before_each(function()
        h = Helper.new()
        world = h.world
    end)

    local function expectFail(reason, result)
        assert.is_false(result.ok)
        assert.equals(reason, result.reason)
    end

    local function mode()
        return h.services.modes:mode()
    end

    describe("in a vehicle", function()
        before_each(function()
            h.tractor({ hasToolAxes = true, toolAxisPairs = 3 })
            h.services.state()
        end)

        describe("mode.look", function()
            it("toggles Drive and Look (CTL-4)", function()
                assert.is_true(h.run("mode.look").ok)
                assert.equals("look", mode())
                assert.is_true(h.run("mode.look").ok)
                assert.equals("drive", mode())
            end)

            it("forces a state and says already when it holds", function()
                expectFail("already", h.run("mode.look", { on = false }))
                assert.is_true(h.run("mode.look", { on = true }).ok)
                expectFail("already", h.run("mode.look", { on = true }))
                assert.equals("look", mode())
            end)

            it("from tool mode stops every axis and looks", function()
                h.run("mode.tool")
                assert.is_true(h.run("mode.look").ok)
                assert.equals("look", mode())
                assert.same(
                    { "vehicle.setToolAxes", 0, 0, 1 },
                    world:lastCall("vehicle.setToolAxes")
                )
            end)

            it("is a vehicle command", function()
                world:leave()
                expectFail("wrong_context", h.run("mode.look"))
            end)
        end)

        describe("mode.tool", function()
            it("enters tool mode with the vehicle's axis pairs (CTL-8)", function()
                assert.is_true(h.run("mode.tool").ok)
                assert.equals("tool", mode())
                assert.equals(3, h.services.toolAxes:pairCount())
                assert.equals(1, h.services.toolAxes:pair())
            end)

            it("stops every axis on leaving", function()
                h.run("mode.tool")
                h.run("mode.toolaxes")
                world:clearCalls()
                assert.is_true(h.run("mode.tool").ok)
                assert.equals("drive", mode())
                assert.same({ { "vehicle.setToolAxes", 0, 0, 2 } }, world.calls)
            end)

            it("forces a state and says already when it holds", function()
                expectFail("already", h.run("mode.tool", { on = false }))
                assert.is_true(h.run("mode.tool", { on = true }).ok)
                expectFail("already", h.run("mode.tool", { on = true }))
            end)

            it("is not supported without tool axes", function()
                world:vehicle().hasToolAxes = false
                expectFail("not_supported", h.run("mode.tool"))
                assert.equals("drive", mode())
            end)

            it("is not supported when the game reports no axis pairs", function()
                world:vehicle().toolAxisPairs = 0
                expectFail("not_supported", h.run("mode.tool"))
                assert.equals("drive", mode())
            end)
        end)

        describe("mode.toolaxes", function()
            it("cycles the axis pair, stopping the one it leaves", function()
                h.run("mode.tool")
                assert.is_true(h.run("mode.toolaxes").ok)
                assert.equals(2, h.services.toolAxes:pair())
                assert.same(
                    { "vehicle.setToolAxes", 0, 0, 1 },
                    world:lastCall("vehicle.setToolAxes")
                )
                h.run("mode.toolaxes")
                h.run("mode.toolaxes")
                assert.equals(1, h.services.toolAxes:pair())
            end)

            it("is not supported outside tool mode", function()
                expectFail("not_supported", h.run("mode.toolaxes"))
                h.run("mode.look")
                expectFail("not_supported", h.run("mode.toolaxes"))
            end)
        end)

        it("leaving the vehicle in tool mode stops every axis (CTL-8)", function()
            h.run("mode.tool")
            world:clearCalls()
            assert.is_true(h.run("fleet.leave").ok)
            assert.same({ "vehicle.setToolAxes", 0, 0, 1 }, world:lastCall("vehicle.setToolAxes"))
            assert.equals("walk", mode())
        end)
    end)

    describe("on foot", function()
        local function level()
            return h.services.pace:level()
        end

        describe("mode.walk", function()
            it("latches walking on and off (CTL-7)", function()
                assert.is_true(h.run("mode.walk").ok)
                assert.equals(1, level())
                assert.is_true(h.run("mode.walk").ok)
                assert.equals(0, level())
            end)

            it("off stops any pace, back or run", function()
                h.services.pace:step(1)
                h.services.pace:step(1)
                assert.is_true(h.run("mode.walk").ok)
                assert.equals(0, level())
                h.services.pace:step(-1)
                assert.is_true(h.run("mode.walk").ok)
                assert.equals(0, level())
            end)

            it("forces a state and says already when it holds", function()
                expectFail("already", h.run("mode.walk", { on = false }))
                assert.is_true(h.run("mode.walk", { on = true }).ok)
                expectFail("already", h.run("mode.walk", { on = true }))
                assert.equals(1, level())
            end)

            it("is a foot command", function()
                h.tractor()
                expectFail("wrong_context", h.run("mode.walk"))
            end)
        end)

        describe("walk.stop (CTL-3)", function()
            it("stands the player still from any pace", function()
                h.services.pace:step(1)
                h.services.pace:step(1)
                assert.is_true(h.run("walk.stop").ok)
                assert.equals(0, level())
                h.services.pace:step(-1)
                assert.is_true(h.run("walk.stop").ok)
                assert.equals(0, level())
            end)

            it("is no failure when the player already stands", function()
                assert.is_true(h.run("walk.stop").ok)
                assert.equals(0, level())
            end)

            it("is not held back by the repeat filter", function()
                h = Helper.new({ minIntervalMs = 250 })
                assert.is_true(h.run("walk.faster").ok)
                assert.is_true(h.run("walk.stop").ok)
                assert.is_true(h.run("walk.faster").ok)
                assert.is_true(h.run("walk.stop").ok)
                assert.equals(0, level())
            end)

            it("is a foot command", function()
                h.tractor()
                expectFail("wrong_context", h.run("walk.stop"))
            end)
        end)

        describe("walk.faster and walk.slower", function()
            it("step the pace through back, stop, walk and run", function()
                assert.is_true(h.run("walk.faster").ok)
                assert.is_true(h.run("walk.faster").ok)
                assert.equals(2, level())
                expectFail("already", h.run("walk.faster"))
                h.run("walk.slower")
                h.run("walk.slower")
                assert.is_true(h.run("walk.slower").ok)
                assert.equals(-1, level())
                expectFail("already", h.run("walk.slower"))
            end)

            it("are repeatable", function()
                h = Helper.new({ minIntervalMs = 250 })
                assert.is_true(h.run("walk.faster").ok)
                assert.is_true(h.run("walk.faster").ok)
            end)
        end)
    end)

    describe("smart.click (CTL-12)", function()
        local function enableSmartClick()
            h.services.settings:set("input.smartClick", true)
        end

        it("is off by default", function()
            world:addVehicle({ id = "t1" })
            world.enterTarget = { id = "t1", name = "Fendt" }
            expectFail("disabled", h.run("smart.click"))
            assert.is_nil(world.current)
        end)

        it("runs the hinted command through the registry", function()
            enableSmartClick()
            world:addVehicle({ id = "t1" })
            world.enterTarget = { id = "t1", name = "Fendt" }
            local heard = {}
            h.reg:onResult(function(result)
                heard[#heard + 1] = result.id
            end)
            assert.is_true(h.run("smart.click").ok)
            assert.equals("t1", world.current)
            assert.same({ "foot.enter", "smart.click" }, heard)
        end)

        it("attaches the tool in range from a vehicle", function()
            enableSmartClick()
            h.tractor({ attachTarget = { id = "p1", name = "Plough" } })
            assert.is_true(h.run("smart.click").ok)
            assert.is_not_nil(world:tool("t1", "p1"))
        end)

        it("says nothing_in_range when there is no hint", function()
            enableSmartClick()
            expectFail("nothing_in_range", h.run("smart.click"))
        end)

        it("reports the hinted command's own failure", function()
            enableSmartClick()
            h.tractor({ attachTarget = { id = "p1", name = "Plough" } })
            h.ports.tool.attachNearest = function()
                return false, "blocked"
            end
            expectFail("blocked", h.run("smart.click"))
        end)
    end)
end)
