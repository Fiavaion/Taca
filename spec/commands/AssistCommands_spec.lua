local Helper = require("spec.commands.helper")

describe("AssistCommands", function()
    local h, world, vehicle

    before_each(function()
        h = Helper.new()
        world = h.world
        vehicle = h.tractor()
    end)

    local function expectFail(reason, result)
        assert.is_false(result.ok)
        assert.equals(reason, result.reason)
    end

    describe("assist.worker", function()
        it("starts a worker on this vehicle and stops it again", function()
            assert.is_true(h.run("assist.worker").ok)
            assert.is_true(vehicle.workerActive)
            assert.equals("t1", world.jobs[1].vehicleId)
            assert.is_true(h.run("assist.worker").ok)
            assert.is_false(vehicle.workerActive)
            assert.same({}, world.jobs)
        end)

        it("clears the setpoint on start so it cannot fight the worker", function()
            h.services.speed:set(20, 1)
            h.run("assist.worker", { on = true })
            assert.equals(0, h.services.speed:signedKph())
        end)

        it("keeps the setpoint when the start fails", function()
            h.services.speed:set(20, 1)
            h.ports.assist.setWorker = function()
                return false, "blocked"
            end
            expectFail("blocked", h.run("assist.worker", { on = true }))
            assert.equals(20, h.services.speed:signedKph())
        end)

        it("forces a state and says already when it holds", function()
            expectFail("already", h.run("assist.worker", { on = false }))
            assert.is_true(h.run("assist.worker", { on = true }).ok)
            expectFail("already", h.run("assist.worker", { on = true }))
        end)

        it("says not_ready when the vehicle cannot take a worker", function()
            vehicle.canStartWorker = false
            expectFail("not_ready", h.run("assist.worker"))
            expectFail("not_ready", h.run("assist.worker", { on = true }))
            assert.is_nil(world:lastCall("assist.setWorker"))
        end)

        it("can still stop a running worker when no new one could start", function()
            h.run("assist.worker", { on = true })
            vehicle.canStartWorker = false
            assert.is_true(h.run("assist.worker").ok)
            assert.is_false(vehicle.workerActive)
        end)

        it("fails when the game did not start the worker (CMD-4)", function()
            h.ignore("assist", "setWorker")
            expectFail("failed", h.run("assist.worker"))
        end)
    end)

    describe("assist.steer", function()
        it("switches steering assist on and off, read back", function()
            assert.is_true(h.run("assist.steer").ok)
            assert.is_true(vehicle.assistActive)
            assert.is_true(h.run("assist.steer").ok)
            assert.is_false(vehicle.assistActive)
        end)

        it("forces a state and says already when it holds", function()
            expectFail("already", h.run("assist.steer", { on = false }))
            assert.is_true(h.run("assist.steer", { on = true }).ok)
            expectFail("already", h.run("assist.steer", { on = true }))
        end)

        it("says assist_unavailable when the vehicle has none", function()
            vehicle.assistAvailable = false
            expectFail("assist_unavailable", h.run("assist.steer"))
        end)

        it("fails when the game ignores it (CMD-4)", function()
            h.ignore("assist", "setSteer")
            expectFail("failed", h.run("assist.steer"))
        end)

        it("passes on the port's reason", function()
            h.ports.assist.setSteer = function()
                return false, "not_ready"
            end
            expectFail("not_ready", h.run("assist.steer"))
        end)
    end)

    describe("assist.lines", function()
        it("shows and hides the guide lines, read back", function()
            assert.is_true(h.run("assist.lines").ok)
            assert.is_true(vehicle.assistLines)
            assert.is_true(h.run("assist.lines").ok)
            assert.is_false(vehicle.assistLines)
        end)

        it("forces a state and says already when it holds", function()
            expectFail("already", h.run("assist.lines", { on = false }))
            assert.is_true(h.run("assist.lines", { on = true }).ok)
            expectFail("already", h.run("assist.lines", { on = true }))
            assert.is_true(vehicle.assistLines)
        end)

        it("says assist_unavailable when the vehicle has none", function()
            vehicle.assistAvailable = false
            expectFail("assist_unavailable", h.run("assist.lines"))
        end)

        it("fails when the game ignores it (CMD-4)", function()
            h.ignore("assist", "toggleLines")
            expectFail("failed", h.run("assist.lines"))
        end)
    end)

    -- PRD §8 M1: every command in the Assists group runs from the console and reads back.
    describe("M1 acceptance: the Assists group from the console", function()
        it("runs every command and the farm shows the result", function()
            assert.is_true(h.run("assist.steer", { on = true }).ok)
            assert.is_true(world:vehicle().assistActive)
            assert.is_true(h.run("assist.lines", { on = true }).ok)
            assert.is_true(world:vehicle().assistLines)
            assert.is_true(h.run("assist.steer", { on = false }).ok)
            assert.is_false(world:vehicle().assistActive)
            assert.is_true(h.run("assist.lines", { on = false }).ok)
            assert.is_false(world:vehicle().assistLines)

            assert.is_true(h.run("assist.worker", { on = true }).ok)
            assert.is_true(world:vehicle().workerActive)
            assert.equals(1, #h.ports.ai.activeJobs())
            assert.is_true(h.run("assist.worker", { on = false }).ok)
            assert.is_false(world:vehicle().workerActive)
            assert.equals(0, #h.ports.ai.activeJobs())
        end)
    end)
end)
