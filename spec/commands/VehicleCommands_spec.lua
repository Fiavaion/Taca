local Helper = require("spec.commands.helper")

describe("VehicleCommands", function()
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

    local function setpoint()
        return h.services.speed:signedKph()
    end

    local function startWorker()
        assert.is_true(h.run("assist.worker", { on = true }).ok)
    end

    describe("vehicle.engine", function()
        it("turns the motor off and on, read back from the vehicle", function()
            assert.is_true(h.run("vehicle.engine").ok)
            assert.is_false(vehicle.motorOn)
            assert.is_true(h.run("vehicle.engine").ok)
            assert.is_true(vehicle.motorOn)
        end)

        it("forces a state with args.on and says already when it holds", function()
            expectFail("already", h.run("vehicle.engine", { on = true }))
            assert.is_true(h.run("vehicle.engine", { on = false }).ok)
            expectFail("already", h.run("vehicle.engine", { on = false }))
            assert.is_false(vehicle.motorOn)
        end)

        it("refuses while a worker drives", function()
            startWorker()
            expectFail("worker_active", h.run("vehicle.engine"))
            assert.is_true(vehicle.motorOn)
        end)

        it("fails when the game does not change the motor (CMD-4)", function()
            h.ignore("vehicle", "setMotor")
            expectFail("failed", h.run("vehicle.engine"))
        end)

        it("passes on the port's reason", function()
            h.ports.vehicle.setMotor = function()
                return false, "blocked"
            end
            expectFail("blocked", h.run("vehicle.engine"))
        end)

        it("is a vehicle command", function()
            world:leave()
            expectFail("wrong_context", h.run("vehicle.engine"))
        end)
    end)

    describe("vehicle.stop", function()
        it("zeroes the setpoint and brakes", function()
            h.run("vehicle.speed.set", { kph = 20 })
            vehicle.speedKph = 20
            vehicle.cruiseOn = true
            assert.is_true(h.run("vehicle.stop").ok)
            assert.equals(0, setpoint())
            assert.equals(0, vehicle.speedKph)
            assert.is_false(vehicle.cruiseOn)
            assert.is_not_nil(world:lastCall("vehicle.stop"))
        end)

        it("works when already stopped, and is never rate limited", function()
            h = Helper.new({ minIntervalMs = 250 })
            h.tractor()
            assert.is_true(h.run("vehicle.stop").ok)
            assert.is_true(h.run("vehicle.stop").ok)
            assert.is_true(h.reg:canRun("vehicle.stop", h.services.state()))
        end)

        it("stops a worker driving this vehicle", function()
            startWorker()
            assert.is_true(h.run("vehicle.stop").ok)
            assert.is_false(vehicle.workerActive)
            assert.same({}, world.jobs)
        end)

        it("leaves the assist alone when no worker drives", function()
            h.run("vehicle.stop")
            assert.is_nil(world:lastCall("assist.setWorker"))
        end)

        it("still zeroes the setpoint when the brake port fails, and reports it", function()
            h.run("vehicle.speed.set", { kph = 20 })
            h.ports.vehicle.stop = function()
                return false, "engine_error"
            end
            expectFail("engine_error", h.run("vehicle.stop"))
            assert.equals(0, setpoint())
        end)

        it("reports a worker that will not stop", function()
            startWorker()
            h.ports.assist.setWorker = function()
                return false, "busy"
            end
            expectFail("busy", h.run("vehicle.stop"))
        end)
    end)

    describe("vehicle.speed.up and .down", function()
        it("step the setpoint through reverse, stop and forward (CTL-2)", function()
            assert.is_true(h.run("vehicle.speed.up").ok)
            assert.equals(5, setpoint())
            h.run("vehicle.speed.up")
            assert.equals(10, setpoint())
            h.run("vehicle.speed.down")
            h.run("vehicle.speed.down")
            assert.equals(0, setpoint())
            assert.is_true(h.run("vehicle.speed.down").ok)
            assert.equals(-5, setpoint())
        end)

        it("never pushes a speed to the game themselves", function()
            h.run("vehicle.speed.up")
            assert.is_nil(world:lastCall("vehicle.setTargetSpeed"))
        end)

        it("are repeatable", function()
            h = Helper.new({ minIntervalMs = 250 })
            h.tractor()
            assert.is_true(h.run("vehicle.speed.up").ok)
            assert.is_true(h.run("vehicle.speed.up").ok)
            assert.equals(10, h.services.speed:signedKph())
        end)

        it("say already at a limit", function()
            h.services.speed:set(50, 1)
            expectFail("already", h.run("vehicle.speed.up"))
            h.services.speed:set(15, -1)
            expectFail("already", h.run("vehicle.speed.down"))
        end)

        it("start the motor when moving off from a standstill", function()
            vehicle.motorOn = false
            assert.is_true(h.run("vehicle.speed.up").ok)
            assert.is_true(vehicle.motorOn)
            assert.equals(5, setpoint())
        end)

        it("remember the setpoint when the motor will not start", function()
            vehicle.motorOn = false
            h.ignore("vehicle", "setMotor")
            assert.is_true(h.run("vehicle.speed.up").ok)
            assert.equals(5, setpoint())
        end)

        it("leave the motor alone when the setpoint is already moving", function()
            h.services.speed:set(10, 1)
            vehicle.motorOn = false
            h.run("vehicle.speed.up")
            assert.is_nil(world:lastCall("vehicle.setMotor"))
        end)

        it("refuse while a worker drives", function()
            startWorker()
            expectFail("worker_active", h.run("vehicle.speed.up"))
            expectFail("worker_active", h.run("vehicle.speed.down"))
            assert.equals(0, setpoint())
        end)
    end)

    describe("vehicle.speed.set", function()
        it("sets the setpoint forward by default and in reverse when asked", function()
            assert.is_true(h.run("vehicle.speed.set", { kph = 12 }).ok)
            assert.equals(12, setpoint())
            assert.is_true(h.run("vehicle.speed.set", { kph = 8, direction = -1 }).ok)
            assert.equals(-8, setpoint())
        end)

        it("clamps to the setpoint's limits", function()
            h.run("vehicle.speed.set", { kph = 99 })
            assert.equals(50, setpoint())
        end)

        it("starts the motor for a moving setpoint, not for zero", function()
            vehicle.motorOn = false
            h.run("vehicle.speed.set", { kph = 0 })
            assert.is_false(vehicle.motorOn)
            h.run("vehicle.speed.set", { kph = 10 })
            assert.is_true(vehicle.motorOn)
        end)

        it("refuses a missing or negative speed", function()
            expectFail("failed", h.run("vehicle.speed.set", {}))
            expectFail("failed", h.run("vehicle.speed.set", { kph = -3 }))
            expectFail("failed", h.run("vehicle.speed.set", { kph = "fast" }))
        end)

        it("refuses a speed that is not a finite number, and keeps the setpoint", function()
            h.run("vehicle.speed.set", { kph = 12 })
            expectFail("failed", h.run("vehicle.speed.set", { kph = 0 / 0 }))
            expectFail("failed", h.run("vehicle.speed.set", { kph = math.huge }))
            assert.equals(12, setpoint())
        end)

        it("refuses while a worker drives", function()
            startWorker()
            expectFail("worker_active", h.run("vehicle.speed.set", { kph = 10 }))
        end)
    end)

    describe("vehicle.cruise", function()
        it("holds the speed the vehicle has now", function()
            vehicle.speedKph = 17.4
            assert.is_true(h.run("vehicle.cruise").ok)
            assert.equals(17, setpoint())
        end)

        it("holds at least one step when stopped", function()
            assert.is_true(h.run("vehicle.cruise", { on = true }).ok)
            assert.equals(5, setpoint())
        end)

        it("holds in reverse when the vehicle is reversing", function()
            vehicle.speedKph = 6
            vehicle.direction = -1
            h.run("vehicle.cruise")
            assert.equals(-6, setpoint())
        end)

        it("off lets the vehicle roll out without a hard brake", function()
            h.services.speed:set(20, 1)
            assert.is_true(h.run("vehicle.cruise").ok)
            assert.equals(0, setpoint())
            assert.is_nil(world:lastCall("vehicle.stop"))
        end)

        it("says already when the forced state holds", function()
            expectFail("already", h.run("vehicle.cruise", { on = false }))
            h.services.speed:set(20, 1)
            expectFail("already", h.run("vehicle.cruise", { on = true }))
            assert.equals(20, setpoint())
        end)

        it("refuses with the motor off", function()
            vehicle.motorOn = false
            expectFail("engine_off", h.run("vehicle.cruise"))
        end)
    end)

    for _, case in ipairs({
        { id = "vehicle.lights", field = "lightsOn", port = "setLights" },
        { id = "vehicle.beacon", field = "beaconOn", port = "setBeacon" },
    }) do
        describe(case.id, function()
            it("toggles, read back from the vehicle", function()
                assert.is_true(h.run(case.id).ok)
                assert.is_true(vehicle[case.field])
                assert.is_true(h.run(case.id).ok)
                assert.is_false(vehicle[case.field])
            end)

            it("forces a state and says already when it holds", function()
                assert.is_true(h.run(case.id, { on = true }).ok)
                expectFail("already", h.run(case.id, { on = true }))
                assert.is_true(vehicle[case.field])
            end)

            it("fails when the game ignores it (CMD-4)", function()
                h.ignore("vehicle", case.port)
                expectFail("failed", h.run(case.id))
            end)
        end)
    end

    describe("vehicle.direction", function()
        it("changes the driving direction", function()
            assert.is_true(h.run("vehicle.direction").ok)
            assert.equals(-1, vehicle.direction)
            assert.equals(0, setpoint())
        end)

        it("turns a moving setpoint round", function()
            h.services.speed:set(10, 1)
            h.run("vehicle.direction")
            assert.equals(-10, setpoint())
        end)

        it("fails when the game ignores it, leaving the setpoint alone", function()
            h.services.speed:set(10, 1)
            h.ignore("vehicle", "changeDirection")
            expectFail("failed", h.run("vehicle.direction"))
            assert.equals(10, setpoint())
        end)

        it("is not supported when the vehicle reports no direction", function()
            vehicle.direction = nil
            expectFail("not_supported", h.run("vehicle.direction"))
        end)
    end)

    describe("vehicle.camera", function()
        it("switches to the next camera", function()
            assert.is_true(h.run("vehicle.camera").ok)
            assert.is_not_nil(world:lastCall("vehicle.nextCamera"))
        end)

        it("passes on the port's reason", function()
            h.ports.vehicle.nextCamera = function()
                return false, "not_supported"
            end
            expectFail("not_supported", h.run("vehicle.camera"))
        end)
    end)

    describe("vehicle.lookbehind", function()
        it("latches look-behind on and off (D4)", function()
            assert.is_true(h.run("vehicle.lookbehind").ok)
            assert.is_true(h.services.flags.lookBehind)
            assert.same({ "vehicle.lookBehind", true }, world:lastCall("vehicle.lookBehind"))
            assert.is_true(h.run("vehicle.lookbehind").ok)
            assert.is_false(h.services.flags.lookBehind)
            assert.same({ "vehicle.lookBehind", false }, world:lastCall("vehicle.lookBehind"))
        end)

        it("forces a state and says already when it holds", function()
            expectFail("already", h.run("vehicle.lookbehind", { on = false }))
            assert.is_true(h.run("vehicle.lookbehind", { on = true }).ok)
            expectFail("already", h.run("vehicle.lookbehind", { on = true }))
        end)

        it("keeps the latch unchanged when the port refuses", function()
            h.ports.vehicle.lookBehind = function()
                return false, "not_supported"
            end
            expectFail("not_supported", h.run("vehicle.lookbehind"))
            assert.is_nil(h.services.flags.lookBehind)
        end)
    end)

    -- PRD §8 M1: every command in the Vehicle group runs from the console and reads back.
    describe("M1 acceptance: the Vehicle group from the console", function()
        it("runs every command and the farm shows the result", function()
            vehicle.motorOn = false
            assert.is_true(h.run("vehicle.engine", { on = true }).ok)
            assert.is_true(world:vehicle().motorOn)

            assert.is_true(h.run("vehicle.speed.set", { kph = 20 }).ok)
            assert.is_true(h.run("vehicle.speed.up").ok)
            assert.is_true(h.run("vehicle.speed.down").ok)
            assert.equals(20, setpoint())

            vehicle.speedKph = 20
            assert.is_true(h.run("vehicle.cruise", { on = false }).ok)
            assert.is_true(h.run("vehicle.cruise", { on = true }).ok)
            assert.equals(20, setpoint())

            assert.is_true(h.run("vehicle.lights", { on = true }).ok)
            assert.is_true(world:vehicle().lightsOn)
            assert.is_true(h.run("vehicle.beacon", { on = true }).ok)
            assert.is_true(world:vehicle().beaconOn)
            assert.is_true(h.run("vehicle.camera").ok)
            assert.is_true(h.run("vehicle.lookbehind", { on = true }).ok)
            assert.is_true(h.run("vehicle.lookbehind", { on = false }).ok)

            assert.is_true(h.run("vehicle.stop").ok)
            assert.equals(0, setpoint())
            assert.equals(0, world:vehicle().speedKph)

            assert.is_true(h.run("vehicle.direction").ok)
            assert.equals(-1, world:vehicle().direction)
        end)
    end)
end)
