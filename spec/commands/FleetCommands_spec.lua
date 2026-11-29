local Helper = require("spec.commands.helper")

describe("FleetCommands", function()
    local h, world

    before_each(function()
        h = Helper.new()
        world = h.world
        world:addVehicle({ id = "a", name = "Alpha" })
        world:addVehicle({ id = "b", name = "Bravo" })
        world:addVehicle({ id = "c", name = "Charlie" })
    end)

    local function expectFail(reason, result)
        assert.is_false(result.ok)
        assert.equals(reason, result.reason)
    end

    local function current()
        return world.current
    end

    local function firstCall(name)
        return Taca.Util.indexOf(world:callNames(), name)
    end

    describe("fleet.next and fleet.prev", function()
        it("cycle through the fleet in picker order, wrapping", function()
            world:enter("a")
            assert.is_true(h.run("fleet.next").ok)
            assert.equals("b", current())
            h.run("fleet.next")
            h.run("fleet.next")
            assert.equals("a", current())
            assert.is_true(h.run("fleet.prev").ok)
            assert.equals("c", current())
        end)

        it("put favourites first", function()
            h.services.fleet:setFavourite("c", true)
            world:enter("a")
            h.run("fleet.prev")
            assert.equals("c", current())
        end)

        it("work on foot, starting at the first vehicle", function()
            assert.is_true(h.run("fleet.next").ok)
            assert.equals("a", current())
            assert.equals("vehicle", h.services.modes.context)
        end)

        it("skip vehicles a worker is driving", function()
            world:vehicle("b").workerActive = true
            world:enter("a")
            h.run("fleet.next")
            assert.equals("c", current())
        end)

        it("say not_found when there is nowhere else to go", function()
            h = Helper.new()
            h.world:addVehicle({ id = "only" })
            h.world:enter("only")
            expectFail("not_found", h.run("fleet.next"))
            expectFail("not_found", h.run("fleet.prev"))
            h = Helper.new()
            expectFail("not_found", h.run("fleet.next"))
        end)

        it("stop the vehicle being left so it never drives on alone", function()
            world:enter("a")
            h.services.speed:set(20, 1)
            world:vehicle("a").speedKph = 20
            h.run("fleet.next")
            assert.is_true(firstCall("vehicle.stop") < firstCall("fleet.enter"))
            assert.equals(0, world:vehicle("a").speedKph)
            assert.equals(0, h.services.speed:signedKph())
        end)
    end)

    describe("fleet.enter", function()
        it("enters the vehicle named by args.id", function()
            assert.is_true(h.run("fleet.enter", { id = "b" }).ok)
            assert.equals("b", current())
            assert.equals("vehicle", h.services.modes.context)
            assert.equals("drive", h.services.modes:mode())
        end)

        it("switches from another vehicle with a zero setpoint", function()
            world:enter("a")
            h.services.speed:set(20, 1)
            assert.is_true(h.run("fleet.enter", { id = "c" }).ok)
            assert.equals("c", current())
            assert.equals(0, h.services.speed:signedKph())
            assert.equals(0, world:vehicle("a").speedKph)
        end)

        it("does not brake a vehicle a worker is driving when leaving it", function()
            world:enter("a")
            world:vehicle("a").workerActive = true
            h.run("fleet.enter", { id = "b" })
            assert.is_nil(world:lastCall("vehicle.stop"))
        end)

        it("says already for the vehicle the player is in", function()
            world:enter("a")
            expectFail("already", h.run("fleet.enter", { id = "a" }))
        end)

        it("says not_found for a missing or unknown id", function()
            expectFail("not_found", h.run("fleet.enter", {}))
            expectFail("not_found", h.run("fleet.enter", { id = "" }))
            expectFail("not_found", h.run("fleet.enter", { id = "zz" }))
        end)

        it("says not_owned for someone else's vehicle", function()
            world:vehicle("b").notOwned = true
            expectFail("not_owned", h.run("fleet.enter", { id = "b" }))
            assert.is_nil(current())
        end)

        it("fails when the game did not put the player in (CMD-4)", function()
            h.ignore("fleet", "enter")
            expectFail("failed", h.run("fleet.enter", { id = "b" }))
            assert.equals("foot", h.services.modes.context)
        end)

        it("leaves tool mode, stopping every axis, before switching (CTL-8)", function()
            world:vehicle("a").hasToolAxes = true
            world:enter("a")
            assert.is_true(h.run("mode.tool").ok)
            assert.is_true(h.run("fleet.enter", { id = "b" }).ok)
            assert.same({ "vehicle.setToolAxes", 0, 0, 1 }, world:lastCall("vehicle.setToolAxes"))
            assert.equals("drive", h.services.modes:mode())
        end)

        it("drops the look-behind latch", function()
            world:enter("a")
            h.run("vehicle.lookbehind", { on = true })
            h.run("fleet.enter", { id = "b" })
            assert.is_false(h.services.flags.lookBehind)
        end)
    end)

    describe("fleet.leave", function()
        before_each(function()
            world:enter("a")
        end)

        it("gets out after stopping the vehicle", function()
            h.services.speed:set(15, 1)
            world:vehicle("a").speedKph = 15
            assert.is_true(h.run("fleet.leave").ok)
            assert.is_nil(current())
            assert.equals(0, h.services.speed:signedKph())
            assert.equals(0, world:vehicle("a").speedKph)
            assert.is_true(firstCall("vehicle.stop") < firstCall("fleet.leave"))
            assert.equals("foot", h.services.modes.context)
        end)

        it("passes on the port's reason", function()
            h.ports.fleet.leave = function()
                return false, "blocked"
            end
            expectFail("blocked", h.run("fleet.leave"))
        end)

        it("fails when the player is still in the vehicle (CMD-4)", function()
            h.ignore("fleet", "leave")
            expectFail("failed", h.run("fleet.leave"))
        end)

        it("is a vehicle command", function()
            world:leave()
            expectFail("wrong_context", h.run("fleet.leave"))
        end)
    end)

    describe("fleet.picker", function()
        it("opens the vehicle picker", function()
            assert.is_true(h.run("fleet.picker").ok)
            assert.equals("picker", h.services.overlays:current())
            assert.equals("picker", h.services.state().overlay)
        end)
    end)

    describe("foot.enter", function()
        it("enters the vehicle in reach", function()
            world.enterTarget = { id = "b", name = "Bravo" }
            h.services.speed:set(10, 1)
            assert.is_true(h.run("foot.enter").ok)
            assert.equals("b", current())
            assert.equals(0, h.services.speed:signedKph())
            assert.equals("vehicle", h.services.modes.context)
        end)

        it("says nothing_in_range with nothing in reach", function()
            expectFail("nothing_in_range", h.run("foot.enter"))
            assert.is_nil(world:lastCall("player.enterNearest"))
        end)

        it("passes on the port's reason", function()
            world.enterTarget = { id = "b", name = "Bravo" }
            h.ports.player.enterNearest = function()
                return false, "blocked"
            end
            expectFail("blocked", h.run("foot.enter"))
        end)

        it("fails when the game did not put the player in (CMD-4)", function()
            world.enterTarget = { id = "b", name = "Bravo" }
            h.ignore("player", "enterNearest")
            expectFail("failed", h.run("foot.enter"))
        end)

        it("is a foot command", function()
            world:enter("a")
            expectFail("wrong_context", h.run("foot.enter"))
        end)
    end)
end)
