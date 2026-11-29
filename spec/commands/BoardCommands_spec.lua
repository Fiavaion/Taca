local Helper = require("spec.commands.helper")

describe("BoardCommands", function()
    local h, world

    before_each(function()
        h = Helper.new()
        world = h.world
        world:addVehicle({ id = "t1", name = "Fendt 942" })
    end)

    local function expectFail(reason, result)
        assert.is_false(result.ok)
        assert.equals(reason, result.reason)
    end

    describe("worker.stop", function()
        before_each(function()
            world:addJob({ jobId = 7, vehicleId = "t1", vehicleName = "Fendt 942" })
        end)

        it("stops the named job, read back from the game's list", function()
            assert.is_true(h.run("worker.stop", { jobId = 7 }).ok)
            assert.same({}, world.jobs)
            assert.is_false(world:vehicle("t1").workerActive)
        end)

        it("works from a vehicle as well as on foot", function()
            world:addVehicle({ id = "t2" })
            world:enter("t2")
            assert.is_true(h.run("worker.stop", { jobId = 7 }).ok)
        end)

        it("says no_job for a missing or finished job", function()
            expectFail("no_job", h.run("worker.stop", {}))
            expectFail("no_job", h.run("worker.stop", { jobId = 99 }))
        end)

        it("fails when the job is still running (CMD-4)", function()
            h.ignore("ai", "stopJob")
            expectFail("failed", h.run("worker.stop", { jobId = 7 }))
        end)
    end)

    describe("worker.send (BRD-10)", function()
        it("is not supported until spike S8 passes", function()
            expectFail("not_supported", h.run("worker.send", { vehicleId = "t1", fieldId = 3 }))
            assert.equals(0, #world:callNames("ai.sendToField"))
        end)

        it("sends the worker once the adapter supports it", function()
            world.supports.sendWorker = true
            assert.is_true(h.run("worker.send", { vehicleId = "t1", fieldId = 3 }).ok)
            assert.equals("t1", world.jobs[1].vehicleId)
        end)

        it("names what is missing", function()
            world.supports.sendWorker = true
            expectFail("not_found", h.run("worker.send", { fieldId = 3 }))
            expectFail("no_field", h.run("worker.send", { vehicleId = "t1" }))
            expectFail("not_found", h.run("worker.send", { vehicleId = "zz", fieldId = 3 }))
        end)
    end)

    describe("field.show", function()
        it("says not_supported while the game gives Taca no way to open the map", function()
            world.fields = { { id = 3, name = "Field 3" } }
            expectFail("not_supported", h.run("field.show", { fieldId = 3 }))
            assert.equals(0, #world:callNames("fields.showOnMap"))
        end)

        it("shows an owned field on the map once it can", function()
            world.supports.showField = true
            world.fields = { { id = 3, name = "Field 3" } }
            assert.is_true(h.run("field.show", { fieldId = 3 }).ok)
            assert.same({ "fields.showOnMap", 3 }, world:lastCall("fields.showOnMap"))
        end)

        it("says no_field for a missing or unknown field", function()
            world.supports.showField = true
            expectFail("no_field", h.run("field.show", {}))
            expectFail("no_field", h.run("field.show", { fieldId = 9 }))
        end)
    end)

    describe("board.dismiss", function()
        it("hides one attention item", function()
            h.services.attention:observeAnimals({ { id = "cows", name = "Cows", foodPct = 5 } }, 0)
            assert.equals(1, h.services.attention:count())
            assert.is_true(h.run("board.dismiss", { key = "food:cows" }).ok)
            assert.equals(0, h.services.attention:count())
        end)

        it("says not_found for an unknown, already hidden or missing key", function()
            h.services.attention:observeAnimals({ { id = "cows", name = "Cows", foodPct = 5 } }, 0)
            h.run("board.dismiss", { key = "food:cows" })
            expectFail("not_found", h.run("board.dismiss", { key = "food:cows" }))
            expectFail("not_found", h.run("board.dismiss", { key = "nope" }))
            expectFail("not_found", h.run("board.dismiss", {}))
        end)
    end)
end)
