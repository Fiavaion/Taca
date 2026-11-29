local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Driving = require("spec.support.engine.driving")

-- Count calls to one method of an engine object, keeping its behaviour.
local function spy(obj, method)
    local calls = {}
    local original = obj[method]
    obj[method] = function(...)
        calls[#calls + 1] = { select(2, ...) }
        return original(...)
    end
    return calls
end

local function frames(tractor, count, each)
    for _ = 1, count do
        if each then
            each()
        end
        tractor:update(Driving.FRAME_MS)
    end
end

-- True when `value` holds no function and no engine object anywhere.
local function plain(value, seen)
    seen = seen or {}
    if type(value) == "function" then
        return false
    end
    if type(value) ~= "table" then
        return true
    end
    if seen[value] or getmetatable(value) ~= nil or value.spec_drivable ~= nil then
        return false
    end
    seen[value] = true
    for key, inner in pairs(value) do
        if not plain(key, seen) or not plain(inner, seen) then
            return false
        end
    end
    return true
end

describe("VehicleAdapter", function()
    local fake, engine, vehicle, tractor

    before_each(function()
        Load.groups({ "core", "engine" })
        fake = FakeEngine.install()
        Driving.install()
        engine = Taca.Engine.new()
        vehicle = Taca.VehicleAdapter.new(engine).vehicle
        tractor = Driving.tractor({ id = "t1", name = "Fendt 942" })
        Driving.enter(tractor)
    end)

    after_each(FakeEngine.uninstall)

    describe("snapshot", function()
        it("is nil on foot", function()
            Driving.leave()
            assert.is_nil(vehicle.snapshot())
        end)

        it("reads the controlled vehicle's facts", function()
            assert.same({
                id = "t1",
                name = "Fendt 942",
                speedKph = 0,
                direction = 1,
                maxKph = 50,
                motorOn = true,
                cruiseOn = false,
                cruiseKph = 50,
                lightsOn = false,
                beaconOn = false,
                workerActive = false,
                canStartWorker = true,
                assistAvailable = true,
                assistActive = false,
                assistLines = false,
                tools = {},
                hasToolAxes = false,
            }, vehicle.snapshot())
        end)

        it("is plain data", function()
            assert.is_true(plain(vehicle.snapshot()))
        end)

        it("gives nil for a fact it cannot read", function()
            tractor.getLastSpeed = nil
            tractor.getCruiseControlState = nil
            tractor.getMotorState = nil
            tractor.getBeaconLightsVisibility = nil
            tractor.spec_lights = nil
            local state = vehicle.snapshot()
            assert.is_nil(state.speedKph)
            assert.is_nil(state.cruiseOn)
            assert.is_nil(state.motorOn)
            assert.is_nil(state.beaconOn)
            assert.is_nil(state.lightsOn)
        end)

        it("counts a starting motor as on, as the game's own motor key does", function()
            tractor.spec_motorized.motorState = Driving.MOTOR.STARTING
            assert.is_true(vehicle.snapshot().motorOn)
            tractor.spec_motorized.motorState = Driving.MOTOR.IGNITION
            assert.is_false(vehicle.snapshot().motorOn)
        end)

        it("takes the tool part from the tool adapter when it is there", function()
            Taca.ToolAdapter = {
                describe = function(_, described)
                    assert.equals(tractor, described)
                    return {
                        tools = { { id = "s1", name = "Seeder" } },
                        attachTarget = { name = "Plough" },
                        hasToolAxes = true,
                    }
                end,
            }
            local state = vehicle.snapshot()
            assert.same({ { id = "s1", name = "Seeder" } }, state.tools)
            assert.same({ name = "Plough" }, state.attachTarget)
            assert.is_true(state.hasToolAxes)
        end)

        it("still answers when the tool adapter throws", function()
            Load.captureLog("warn")
            Taca.ToolAdapter = {
                describe = function()
                    error("bang")
                end,
            }
            local state = vehicle.snapshot()
            assert.same({}, state.tools)
            assert.is_false(state.hasToolAxes)
        end)
    end)

    describe("setMotor", function()
        it("stops and starts the motor, read back through the snapshot", function()
            assert.same({ true }, { vehicle.setMotor(false) })
            assert.is_false(vehicle.snapshot().motorOn)
            assert.same({ true }, { vehicle.setMotor(true) })
            assert.is_true(vehicle.snapshot().motorOn)
        end)

        it("does nothing when the motor is already as asked", function()
            local starts = spy(tractor, "startMotor")
            assert.same({ true }, { vehicle.setMotor(true) })
            assert.equals(0, #starts)
        end)

        it("is blocked when the motor cannot run", function()
            tractor = Driving.tractor({ id = "t2", motor = "off", canRun = false })
            Driving.enter(tractor)
            assert.same({ false, "blocked" }, { vehicle.setMotor(true) })
            assert.is_false(vehicle.snapshot().motorOn)
        end)

        it("leaves a vehicle the worker drives alone", function()
            tractor.spec_aiJobVehicle.job = {}
            assert.same({ false, "worker_active" }, { vehicle.setMotor(false) })
            assert.is_true(vehicle.snapshot().motorOn)
        end)

        it("is not supported without a readable motor state", function()
            tractor.getMotorState = nil
            assert.same({ false, "not_supported" }, { vehicle.setMotor(true) })
        end)
    end)

    describe("setSteer", function()
        it("writes an analog steering input with the WHEEL device category", function()
            assert.same({ true }, { vehicle.setSteer(0.4) })
            local input = tractor.spec_drivable.lastInputValues
            assert.equals(0.4, input.axisSteer)
            assert.is_true(input.axisSteerIsAnalog)
            assert.equals(Driving.CATEGORY.WHEEL, input.axisSteerDeviceCategory)
        end)

        it("clamps the axis to -1..1", function()
            vehicle.setSteer(3)
            assert.equals(1, tractor.spec_drivable.lastInputValues.axisSteer)
            vehicle.setSteer(-3)
            assert.equals(-1, tractor.spec_drivable.lastInputValues.axisSteer)
        end)

        it(
            "steers every frame when the mod runs before the vehicle, and stops with the calls",
            function()
                frames(tractor, 5, function()
                    vehicle.setSteer(0.3)
                end)
                frames(tractor, 2)
                assert.same({ 0.3, 0.3, 0.3, 0.3, 0.3, 0, 0 }, tractor.steerReads)
            end
        )

        it("steers every frame when the mod runs after the vehicle, one frame later", function()
            for _ = 1, 4 do
                tractor:update(Driving.FRAME_MS)
                vehicle.setSteer(-0.5)
            end
            frames(tractor, 2)
            assert.same({ 0, -0.5, -0.5, -0.5, -0.5, 0 }, tractor.steerReads)
        end)

        it("writes nothing when not called, so keyboard steering still works", function()
            tractor:setSteeringInput(-1, false, Driving.CATEGORY.KEYBOARD_MOUSE)
            tractor:update(Driving.FRAME_MS)
            assert.same({ -1 }, tractor.steerReads)
        end)

        it("holding a steady angle does not cancel the steering assist", function()
            tractor:setAIAutomaticSteeringEnabled(true)
            frames(tractor, 3, function()
                vehicle.setSteer(0.2)
            end)
            Driving.advance(3000)
            frames(tractor, 3, function()
                vehicle.setSteer(0.2)
            end)
            assert.is_true(tractor.spec_aiAutomaticSteering.steeringEnabled)
        end)

        it("leaves a vehicle the worker drives alone", function()
            tractor.spec_aiJobVehicle.job = {}
            assert.same({ false, "worker_active" }, { vehicle.setSteer(0.4) })
            assert.equals(0, tractor.spec_drivable.lastInputValues.axisSteer)
        end)

        it("is not supported without the steering call or the device category", function()
            tractor.setSteeringInput = nil
            assert.same({ false, "not_supported" }, { vehicle.setSteer(0.4) })
            Driving.enter(Driving.tractor({ id = "t2" }))
            FakeEngine.define("InputDevice", nil)
            assert.same({ false, "not_supported" }, { vehicle.setSteer(0.4) })
        end)
    end)

    describe("setTargetSpeed", function()
        it("holds a forward speed with the game's cruise control and nothing held", function()
            local states = spy(tractor, "setCruiseControlState")
            frames(tractor, 100, function()
                assert.same({ true }, { vehicle.setTargetSpeed(12, 1) })
            end)
            local state = vehicle.snapshot()
            assert.equals(12, state.speedKph)
            assert.is_true(state.cruiseOn)
            assert.equals(12, state.cruiseKph)
            assert.equals(1, state.direction)
            assert.equals(1, #states)
            assert.equals(Driving.CRUISE.ACTIVE, states[1][1])
        end)

        it("pushes a new speed when the setpoint moves", function()
            vehicle.setTargetSpeed(12, 1)
            vehicle.setTargetSpeed(15, 1)
            tractor:update(Driving.FRAME_MS)
            assert.equals(15, vehicle.snapshot().speedKph)
        end)

        it("is limited by the vehicle's own cruise maximum", function()
            vehicle.setTargetSpeed(80, 1)
            assert.equals(50, vehicle.snapshot().cruiseKph)
        end)

        it("holds stopped at zero: cruise off and the game's brake-to-stop, once", function()
            frames(tractor, 3, function()
                vehicle.setTargetSpeed(12, 1)
            end)
            local brakes = spy(tractor, "brakeToStop")
            frames(tractor, 10, function()
                assert.same({ true }, { vehicle.setTargetSpeed(0, 0) })
            end)
            local state = vehicle.snapshot()
            assert.equals(0, state.speedKph)
            assert.is_false(state.cruiseOn)
            assert.equals(1, #brakes)
        end)

        it("reverses with the game's target speed under automatic direction change", function()
            frames(tractor, 3, function()
                vehicle.setTargetSpeed(8, -1)
            end)
            local state = vehicle.snapshot()
            assert.equals(8, state.speedKph)
            assert.equals(-1, state.direction)
            assert.is_false(state.cruiseOn)
        end)

        it("clears the reverse target before cruising forward, so cruise stays on", function()
            frames(tractor, 2, function()
                vehicle.setTargetSpeed(8, -1)
            end)
            frames(tractor, 2, function()
                vehicle.setTargetSpeed(10, 1)
            end)
            local state = vehicle.snapshot()
            assert.is_true(state.cruiseOn)
            assert.equals(10, state.speedKph)
            assert.equals(1, state.direction)
        end)

        it("reports the last asked direction while standing still", function()
            frames(tractor, 2, function()
                vehicle.setTargetSpeed(8, -1)
            end)
            vehicle.stop()
            tractor:update(Driving.FRAME_MS)
            assert.equals(-1, vehicle.snapshot().direction)
        end)

        it("puts a manual transmission in reverse and cruises at the reverse speed", function()
            tractor = Driving.tractor({ id = "t2", manual = true })
            Driving.enter(tractor)
            frames(tractor, 3, function()
                assert.same({ true }, { vehicle.setTargetSpeed(6, -1) })
            end)
            assert.equals(1, #fake.actions.DIRECTION_CHANGE_NEG)
            local state = vehicle.snapshot()
            assert.equals(-1, state.direction)
            assert.equals(6, state.speedKph)
            assert.is_true(state.cruiseOn)
            vehicle.setTargetSpeed(9, 1)
            assert.equals(1, #fake.actions.DIRECTION_CHANGE_POS)
            assert.equals(1, vehicle.snapshot().direction)
        end)

        it("does not shift a manual transmission that is already in the asked direction", function()
            tractor = Driving.tractor({ id = "t2", manual = true })
            Driving.enter(tractor)
            vehicle.setTargetSpeed(9, 1)
            assert.equals(0, #fake.actions.DIRECTION_CHANGE_POS)
        end)

        it("leaves the player's pedal in charge until the setpoint moves again", function()
            vehicle.setTargetSpeed(12, 1)
            tractor:update(Driving.FRAME_MS)
            tractor:setBrakePedalInput(1)
            tractor:update(Driving.FRAME_MS)
            assert.is_false(vehicle.snapshot().cruiseOn)
            vehicle.setTargetSpeed(12, 1)
            assert.is_false(vehicle.snapshot().cruiseOn)
            vehicle.setTargetSpeed(13, 1)
            assert.is_true(vehicle.snapshot().cruiseOn)
        end)

        it("pushes the setpoint again after the player leaves and comes back", function()
            vehicle.setTargetSpeed(12, 1)
            Driving.leave()
            assert.is_nil(vehicle.snapshot())
            Driving.enter(tractor)
            vehicle.setTargetSpeed(12, 1)
            assert.is_true(vehicle.snapshot().cruiseOn)
        end)

        it("waits for the motor: engine_off, then applies once it runs", function()
            tractor.spec_motorized.motorState = Driving.MOTOR.OFF
            assert.same({ false, "engine_off" }, { vehicle.setTargetSpeed(12, 1) })
            assert.is_false(vehicle.snapshot().cruiseOn)
            tractor.spec_motorized.motorState = Driving.MOTOR.ON
            assert.same({ true }, { vehicle.setTargetSpeed(12, 1) })
            assert.is_true(vehicle.snapshot().cruiseOn)
        end)

        it("never fights a running worker", function()
            tractor.spec_aiJobVehicle.job = {}
            local states = spy(tractor, "setCruiseControlState")
            assert.same({ false, "worker_active" }, { vehicle.setTargetSpeed(12, 1) })
            assert.same({ false, "worker_active" }, { vehicle.setTargetSpeed(0, 0) })
            assert.equals(0, #states)
        end)

        it("is not supported without cruise control or a reverse maximum", function()
            tractor.motor.getMaximumBackwardSpeed = nil
            assert.same({ false, "not_supported" }, { vehicle.setTargetSpeed(5, -1) })
            tractor.setCruiseControlState = nil
            assert.same({ false, "not_supported" }, { vehicle.setTargetSpeed(5, 1) })
        end)
    end)

    describe("stop", function()
        it("brakes to a stop with cruise off", function()
            frames(tractor, 2, function()
                vehicle.setTargetSpeed(20, 1)
            end)
            assert.same({ true }, { vehicle.stop() })
            assert.is_true(tractor.spec_drivable.brakeToStop)
            tractor:update(Driving.FRAME_MS)
            local state = vehicle.snapshot()
            assert.equals(0, state.speedKph)
            assert.is_false(state.cruiseOn)
        end)

        it("works with the motor off and with a worker driving", function()
            tractor.spec_motorized.motorState = Driving.MOTOR.OFF
            assert.same({ true }, { vehicle.stop() })
            tractor.spec_motorized.motorState = Driving.MOTOR.ON
            tractor.spec_aiJobVehicle.job = {}
            assert.same({ true }, { vehicle.stop() })
        end)

        it("is not supported when the game cannot brake to a stop", function()
            tractor.brakeToStop = nil
            assert.same({ false, "not_supported" }, { vehicle.stop() })
        end)
    end)

    describe("setLights", function()
        it("presses the game's light key once to turn the lights on", function()
            assert.same({ true }, { vehicle.setLights(true) })
            assert.is_true(vehicle.snapshot().lightsOn)
            assert.equals(1, #fake.actions.TOGGLE_LIGHTS)
        end)

        it("steps through the remaining light states to turn them off", function()
            vehicle.setLights(true)
            tractor:setNextLightsState(1)
            assert.same({ true }, { vehicle.setLights(false) })
            assert.is_false(vehicle.snapshot().lightsOn)
            assert.equals(2, #fake.actions.TOGGLE_LIGHTS)
        end)

        it("turns off lights the game switched on without a light state", function()
            tractor.spec_lights.lightsTypesMask = 1
            assert.is_true(vehicle.snapshot().lightsOn)
            assert.same({ true }, { vehicle.setLights(false) })
            assert.is_false(vehicle.snapshot().lightsOn)
        end)

        it("does nothing when the lights are already as asked", function()
            assert.same({ true }, { vehicle.setLights(false) })
            assert.is_nil(fake.actions.TOGGLE_LIGHTS[1])
        end)

        it("is blocked when the game refuses the key", function()
            tractor.spec_lights.numLightTypes = 0
            assert.same({ false, "blocked" }, { vehicle.setLights(true) })
        end)

        it("leaves a vehicle the worker drives alone", function()
            tractor.spec_aiJobVehicle.job = {}
            assert.same({ false, "worker_active" }, { vehicle.setLights(true) })
        end)

        it("is not supported without lights or without the game's light action", function()
            fake.input.events = {}
            assert.same({ false, "not_supported" }, { vehicle.setLights(true) })
            tractor.spec_lights = nil
            assert.same({ false, "not_supported" }, { vehicle.setLights(true) })
        end)
    end)

    describe("setBeacon", function()
        it("presses the game's beacon key, read back through the snapshot", function()
            assert.same({ true }, { vehicle.setBeacon(true) })
            assert.is_true(vehicle.snapshot().beaconOn)
            assert.same({ true }, { vehicle.setBeacon(false) })
            assert.is_false(vehicle.snapshot().beaconOn)
            assert.equals(2, #fake.actions.TOGGLE_BEACON_LIGHTS)
        end)

        it("does nothing when the beacon is already as asked", function()
            assert.same({ true }, { vehicle.setBeacon(false) })
            assert.is_nil(fake.actions.TOGGLE_BEACON_LIGHTS[1])
        end)

        it("is blocked when the game refuses the key", function()
            tractor.spec_lights.numLightTypes = 0
            assert.same({ false, "blocked" }, { vehicle.setBeacon(true) })
        end)

        it("leaves a vehicle the worker drives alone", function()
            tractor.spec_aiJobVehicle.job = {}
            assert.same({ false, "worker_active" }, { vehicle.setBeacon(true) })
        end)

        it("is not supported on a vehicle with no beacon", function()
            Driving.enter(Driving.tractor({ id = "t2", beacons = false }))
            assert.same({ false, "not_supported" }, { vehicle.setBeacon(true) })
        end)
    end)

    describe("changeDirection", function()
        it("raises the game's direction change on a manual transmission", function()
            tractor = Driving.tractor({ id = "t2", manual = true })
            Driving.enter(tractor)
            assert.same({ true }, { vehicle.changeDirection() })
            assert.equals(-1, vehicle.snapshot().direction)
        end)

        it("is not supported with automatic direction change", function()
            assert.same({ false, "not_supported" }, { vehicle.changeDirection() })
        end)
    end)

    describe("nextCamera", function()
        it("moves to the next camera and wraps round", function()
            local first = tractor:getActiveCamera()
            assert.same({ true }, { vehicle.nextCamera() })
            assert.equals(tractor.spec_enterable.cameras[2], tractor:getActiveCamera())
            assert.same({ true }, { vehicle.nextCamera() })
            assert.equals(first, tractor:getActiveCamera())
        end)

        it("is not supported with one camera", function()
            Driving.enter(Driving.tractor({ id = "t2", cameras = 1 }))
            assert.same({ false, "not_supported" }, { vehicle.nextCamera() })
        end)
    end)

    describe("lookBehind", function()
        it("turns the camera round and back to where it was", function()
            local camera = tractor:getActiveCamera()
            camera.rotY = 0.7
            assert.same({ true }, { vehicle.lookBehind(true) })
            assert.equals(camera.origRotY - math.pi, camera.rotY)
            assert.same({ true }, { vehicle.lookBehind(false) })
            assert.equals(0.7, camera.rotY)
        end)

        it("leaves a camera switched to meanwhile alone", function()
            vehicle.lookBehind(true)
            vehicle.nextCamera()
            local second = tractor:getActiveCamera()
            local before = second.rotY
            vehicle.lookBehind(false)
            assert.equals(before, second.rotY)
        end)

        it("is not supported on a fixed camera", function()
            Driving.enter(Driving.tractor({ id = "t2", rotatable = false }))
            assert.same({ false, "not_supported" }, { vehicle.lookBehind(true) })
        end)
    end)

    it("answers no_vehicle for every vehicle function on foot", function()
        Driving.leave()
        local calls = {
            function()
                return vehicle.setMotor(true)
            end,
            function()
                return vehicle.setSteer(0.5)
            end,
            function()
                return vehicle.setTargetSpeed(10, 1)
            end,
            function()
                return vehicle.stop()
            end,
            function()
                return vehicle.setLights(true)
            end,
            function()
                return vehicle.setBeacon(true)
            end,
            function()
                return vehicle.changeDirection()
            end,
            function()
                return vehicle.nextCamera()
            end,
            function()
                return vehicle.lookBehind(true)
            end,
        }
        for index = 1, #calls do
            assert.same({ false, "no_vehicle" }, { calls[index]() })
        end
    end)

    it("contains an engine call that throws", function()
        Load.captureLog("warn")
        tractor.setCruiseControlMaxSpeed = function()
            error("bang")
        end
        assert.same({ false, "engine_error" }, { vehicle.setTargetSpeed(12, 1) })
    end)

    it("runs 600 frames of every function, in and out of the vehicle, without throwing", function()
        Load.captureLog("error")
        local manual = Driving.tractor({ id = "t2", manual = true })
        assert.has_no.errors(function()
            for frame = 1, 600 do
                local current = FakeEngine.current
                if frame % 97 == 0 then
                    if current == nil then
                        Driving.enter(frame % 2 == 0 and tractor or manual)
                    else
                        Driving.leave()
                    end
                end
                vehicle.setSteer(math.sin(frame / 10))
                local step = frame % 40
                if step < 10 then
                    vehicle.setTargetSpeed(step, 1)
                elseif step < 20 then
                    vehicle.setTargetSpeed(step - 10, -1)
                else
                    vehicle.setTargetSpeed(0, 0)
                end
                if frame % 50 == 0 then
                    vehicle.stop()
                end
                if frame % 31 == 0 then
                    vehicle.setLights(frame % 2 == 0)
                    vehicle.setBeacon(frame % 3 == 0)
                    vehicle.changeDirection()
                    vehicle.nextCamera()
                    vehicle.lookBehind(frame % 2 == 1)
                    vehicle.setMotor(frame % 4 ~= 0)
                end
                vehicle.snapshot()
                if FakeEngine.current ~= nil then
                    FakeEngine.current:finishStarting()
                    FakeEngine.current:update(Driving.FRAME_MS)
                end
            end
        end)
    end)
end)
