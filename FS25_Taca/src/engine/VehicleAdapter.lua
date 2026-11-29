-- Driving the controlled vehicle: the snapshot, motor, steering, the held speed, stop, lights,
-- beacon, direction and cameras. Port group `vehicle` (docs/ARCHITECTURE.md §5).
--
-- Steering (CTL-1, CTL-13). Drivable:onUpdate reads the steering input once and then zeroes
-- it for the next frame (control.md: Drivable:setSteeringInput), so a value written at any
-- point between two vehicle updates is used exactly once. That makes a direct call from the
-- mod's update correct whether the mod runs before the vehicle (used this frame) or after it
-- (used next frame), with no hook; the game itself writes gyroscope steering this way, at the
-- end of onUpdate. When `setSteer` is not called, nothing is written and the game's own input
-- (keyboard, steering assist) steers alone.
--
-- Held speed (CTL-2). Forward uses the game's cruise control. Cruise always pushes the
-- accelerator forward (control.md: Drivable:updateVehiclePhysics), so reverse depends on the
-- transmission: with manual direction change the gear is put in reverse through the game's
-- own direction actions and cruise holds the reverse speed; with automatic direction change
-- the game's own target-speed input drives backwards (control.md: Drivable:setTargetSpeedAndDirection).
-- The game is touched only when the wanted speed, direction or vehicle changes, so a pedal or
-- cruise key the player presses keeps priority until the setpoint moves again.

local VehicleAdapter = {}

local function sign(number)
    if type(number) ~= "number" then
        return 0
    end
    if number > 0 then
        return 1
    end
    if number < 0 then
        return -1
    end
    return 0
end

local function asBool(result)
    if result == nil then
        return nil
    end
    return result == true
end

-- control.md: Drivable cruise control state constants
local function cruiseState(name)
    if type(Drivable) ~= "table" then
        return nil
    end
    return Drivable[name]
end

-- control.md: Motorized motor state
local function motorOn(engine, vehicle)
    local state = engine:value(vehicle, "getMotorState")
    if state == nil or type(MotorState) ~= "table" then
        return nil
    end
    return state == MotorState.ON or state == MotorState.STARTING
end

-- control.md: Lights state read-back
local function lightsOn(engine, vehicle)
    local spec = vehicle.spec_lights
    local mask = engine:value(vehicle, "getLightsTypesMask")
    if
        type(spec) ~= "table"
        or type(mask) ~= "number"
        or type(spec.maxLightStateMask) ~= "number"
    then
        return nil
    end
    return mask % (spec.maxLightStateMask + 1) > 0
end

-- control.md: VehicleMotor:getDrivingDirection
local function gearDirection(engine, vehicle)
    return sign(engine:value(engine:value(vehicle, "getMotor"), "getDrivingDirection"))
end

local function workerActive(engine, vehicle)
    -- state.md: vehicle:getIsAIActive
    return engine:value(vehicle, "getIsAIActive") == true
end

local function describeTools(engine, vehicle)
    local adapter = Taca.ToolAdapter
    if type(adapter) == "table" and type(adapter.describe) == "function" then
        local ok, part = Taca.Safe.call("ToolAdapter.describe", adapter.describe, engine, vehicle)
        if ok and type(part) == "table" then
            return part
        end
    end
    return { tools = {}, hasToolAxes = false }
end

function VehicleAdapter.new(engine)
    -- What setTargetSpeed last pushed: { vehicle, kph, direction }. Engine object, kept local.
    -- Forgotten when the player leaves that vehicle: the game turns cruise off on leaving
    -- (Drivable:onLeaveVehicle), so the setpoint is pushed again on return.
    local target = nil
    -- The direction last asked of a vehicle, for the snapshot while it stands still.
    local asked = nil
    -- The camera turned round by lookBehind and the angle it had before.
    local behind = nil

    local function forgetIfLeft(controlled)
        if target ~= nil and target.vehicle ~= controlled then
            target = nil
        end
    end

    local function isTarget(vehicle, kph, direction)
        return target ~= nil
            and target.vehicle == vehicle
            and target.kph == kph
            and target.direction == direction
    end

    -- control.md: Drivable:setAccelerationPedalInput (also clears a pending target speed)
    local function clearTargetSpeed(vehicle)
        local spec = vehicle.spec_drivable
        if
            type(spec) == "table"
            and type(spec.lastInputValues) == "table"
            and spec.lastInputValues.targetSpeed ~= nil
        then
            engine:call(vehicle, "setAccelerationPedalInput", 0)
        end
    end

    local function holdStopped(vehicle)
        local off = cruiseState("CRUISECONTROL_STATE_OFF")
        if off == nil then
            return false, "not_supported"
        end
        -- control.md: Drivable:setCruiseControlState / setCruiseControlMaxSpeed
        local ok, reason = engine:call(vehicle, "setCruiseControlState", off)
        if not ok then
            return false, reason
        end
        -- control.md: Drivable:brakeToStop
        ok, reason = engine:call(vehicle, "brakeToStop")
        if not ok then
            return false, reason
        end
        target = { vehicle = vehicle, kph = 0, direction = 0 }
        return true
    end

    -- control.md: Motorized.actionEventDirectionChange / ReverseDriving
    local function putInGear(vehicle, direction)
        if gearDirection(engine, vehicle) == direction then
            return true
        end
        if direction > 0 then
            return engine:raiseAction("DIRECTION_CHANGE_POS")
        end
        return engine:raiseAction("DIRECTION_CHANGE_NEG")
    end

    local function cruise(vehicle, speed, speedReverse)
        local active = cruiseState("CRUISECONTROL_STATE_ACTIVE")
        if active == nil then
            return false, "not_supported"
        end
        clearTargetSpeed(vehicle)
        -- control.md: Drivable:setCruiseControlState / setCruiseControlMaxSpeed
        local ok, reason = engine:call(vehicle, "setCruiseControlMaxSpeed", speed, speedReverse)
        if not ok then
            return false, reason
        end
        ok, reason = engine:call(vehicle, "setCruiseControlState", active)
        if not ok then
            return false, reason
        end
        return true
    end

    local function driveBackwardsAutomatic(vehicle, kph)
        local off = cruiseState("CRUISECONTROL_STATE_OFF")
        -- control.md: VehicleMotor:getMaximumBackwardSpeed (m/s)
        local maxBackward =
            engine:value(engine:value(vehicle, "getMotor"), "getMaximumBackwardSpeed")
        if off == nil or type(maxBackward) ~= "number" or maxBackward <= 0 then
            return false, "not_supported"
        end
        local ok, reason = engine:call(vehicle, "setCruiseControlState", off)
        if not ok then
            return false, reason
        end
        -- control.md: Drivable:setTargetSpeedAndDirection (speed is a fraction of the maximum)
        ok, reason = engine:call(
            vehicle,
            "setTargetSpeedAndDirection",
            math.min(1, kph / (maxBackward * 3.6)),
            -1
        )
        if not ok then
            return false, reason
        end
        return true
    end

    local function drive(vehicle, kph, direction)
        -- control.md: Motorized:getIsManualDirectionChangeActive
        local manual = engine:value(vehicle, "getIsManualDirectionChangeActive") == true
        if manual then
            local ok, reason = putInGear(vehicle, direction)
            if not ok then
                return false, reason
            end
        end
        if direction > 0 then
            return cruise(vehicle, kph, nil)
        end
        if manual then
            local cruiseControl = vehicle.spec_drivable and vehicle.spec_drivable.cruiseControl
            if type(cruiseControl) ~= "table" then
                return false, "not_supported"
            end
            return cruise(vehicle, cruiseControl.speed, kph)
        end
        return driveBackwardsAutomatic(vehicle, kph)
    end

    local vehicle = {}

    function vehicle.snapshot()
        local controlled = engine:controlledVehicle()
        forgetIfLeft(controlled)
        if controlled == nil then
            return nil
        end
        local state = {
            id = engine:vehicleId(controlled),
            name = engine:vehicleName(controlled),
            -- control.md: Vehicle:getLastSpeed / getSpeedLimit / getRawSpeedLimit
            speedKph = engine:value(controlled, "getLastSpeed"),
            -- control.md: Drivable cruise control read-back
            maxKph = engine:value(controlled, "getCruiseControlMaxSpeed"),
            cruiseKph = engine:value(controlled, "getCruiseControlSpeed"),
            motorOn = motorOn(engine, controlled),
            lightsOn = lightsOn(engine, controlled),
            -- control.md: Lights state read-back
            beaconOn = asBool(engine:value(controlled, "getBeaconLightsVisibility")),
        }
        -- Standing still with automatic direction change the game has no direction: the one
        -- last asked for is reported, else forward (where the accelerator would go).
        local direction = gearDirection(engine, controlled)
        if direction == 0 then
            direction = (asked ~= nil and asked.vehicle == controlled) and asked.direction or 1
        end
        state.direction = direction
        local cruiseNow = engine:value(controlled, "getCruiseControlState")
        local off = cruiseState("CRUISECONTROL_STATE_OFF")
        if cruiseNow ~= nil and off ~= nil then
            state.cruiseOn = cruiseNow ~= off
        end
        local assist = Taca.AssistAdapter and Taca.AssistAdapter.describe(engine, controlled) or {}
        state.workerActive = assist.workerActive
        state.canStartWorker = assist.canStartWorker
        state.assistAvailable = assist.assistAvailable
        state.assistActive = assist.assistActive
        state.assistLines = assist.assistLines
        local tools = describeTools(engine, controlled)
        state.tools = tools.tools or {}
        state.attachTarget = tools.attachTarget
        state.hasToolAxes = tools.hasToolAxes == true
        return state
    end

    -- control.md: Motorized motor state
    function vehicle.setMotor(on)
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return false, "no_vehicle"
        end
        on = on == true
        local running = motorOn(engine, controlled)
        if running == nil then
            return false, "not_supported"
        end
        if on == running then
            return true
        end
        if workerActive(engine, controlled) then
            return false, "worker_active"
        end
        if not on then
            return engine:call(controlled, "stopMotor")
        end
        local ok, canRun = engine:call(controlled, "getCanMotorRun")
        if not ok then
            return false, canRun
        end
        if not canRun then
            return false, "blocked"
        end
        return engine:call(controlled, "startMotor")
    end

    -- control.md: Drivable:setSteeringInput; Steering assist cancel on manual input
    function vehicle.setSteer(axis)
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return false, "no_vehicle"
        end
        if workerActive(engine, controlled) then
            return false, "worker_active"
        end
        local category = type(InputDevice) == "table"
                and type(InputDevice.CATEGORY) == "table"
                and InputDevice.CATEGORY.WHEEL
            or nil
        if category == nil then
            return false, "not_supported"
        end
        if type(axis) ~= "number" then
            axis = 0
        end
        local ok, reason = engine:call(
            controlled,
            "setSteeringInput",
            math.max(-1, math.min(1, axis)),
            true,
            category
        )
        if not ok then
            return false, reason
        end
        return true
    end

    function vehicle.setTargetSpeed(kph, direction)
        local controlled = engine:controlledVehicle()
        forgetIfLeft(controlled)
        if controlled == nil then
            return false, "no_vehicle"
        end
        if not engine:has(controlled, "setCruiseControlState") then
            return false, "not_supported"
        end
        if workerActive(engine, controlled) then
            target = nil
            return false, "worker_active"
        end
        direction = sign(direction)
        if type(kph) ~= "number" or kph <= 0 or direction == 0 then
            if isTarget(controlled, 0, 0) then
                return true
            end
            return holdStopped(controlled)
        end
        if isTarget(controlled, kph, direction) then
            return true
        end
        if motorOn(engine, controlled) ~= true then
            return false, "engine_off"
        end
        local ok, reason = drive(controlled, kph, direction)
        if not ok then
            target = nil
            return false, reason
        end
        target = { vehicle = controlled, kph = kph, direction = direction }
        asked = { vehicle = controlled, direction = direction }
        return true
    end

    function vehicle.stop()
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return false, "no_vehicle"
        end
        return holdStopped(controlled)
    end

    -- control.md: Raise the game's light actions
    function vehicle.setLights(on)
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return false, "no_vehicle"
        end
        on = on == true
        local spec = controlled.spec_lights
        if
            type(spec) ~= "table"
            or type(spec.lightStates) ~= "table"
            or lightsOn(engine, controlled) == nil
        then
            return false, "not_supported"
        end
        if workerActive(engine, controlled) then
            return false, "worker_active"
        end
        -- TOGGLE_LIGHTS steps through the light states and back to off, so it is pressed until
        -- the read-back matches, at most once per state plus one.
        for _ = 1, #spec.lightStates + 1 do
            if lightsOn(engine, controlled) == on then
                return true
            end
            local ok, reason = engine:raiseAction("TOGGLE_LIGHTS")
            if not ok then
                return false, reason
            end
        end
        if lightsOn(engine, controlled) == on then
            return true
        end
        return false, "blocked"
    end

    -- control.md: Raise the game's light actions
    function vehicle.setBeacon(on)
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return false, "no_vehicle"
        end
        on = on == true
        local spec = controlled.spec_lights
        local shown = engine:value(controlled, "getBeaconLightsVisibility")
        if
            type(spec) ~= "table"
            or type(spec.beaconLights) ~= "table"
            or next(spec.beaconLights) == nil
            or shown == nil
        then
            return false, "not_supported"
        end
        if workerActive(engine, controlled) then
            return false, "worker_active"
        end
        if (shown == true) == on then
            return true
        end
        local ok, reason = engine:raiseAction("TOGGLE_BEACON_LIGHTS")
        if not ok then
            return false, reason
        end
        if engine:value(controlled, "getBeaconLightsVisibility") == on then
            return true
        end
        return false, "blocked"
    end

    -- control.md: Motorized.actionEventDirectionChange / ReverseDriving. The game offers the
    -- action only with manual direction change; otherwise the speed setpoint sets direction.
    function vehicle.changeDirection()
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return false, "no_vehicle"
        end
        if engine:value(controlled, "getIsManualDirectionChangeActive") ~= true then
            return false, "not_supported"
        end
        local ok, reason = engine:raiseAction("DIRECTION_CHANGE")
        if not ok then
            return false, reason
        end
        target = nil
        return true
    end

    -- control.md: Enterable camera switching (what Enterable.actionEventCameraSwitch does).
    -- Called directly: the on-foot CAMERA_SWITCH action shares the action name.
    function vehicle.nextCamera()
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return false, "no_vehicle"
        end
        local spec = controlled.spec_enterable
        if
            type(spec) ~= "table"
            or type(spec.camIndex) ~= "number"
            or (spec.numCameras or 0) < 2
        then
            return false, "not_supported"
        end
        local ok, reason = engine:call(controlled, "setActiveCameraIndex", spec.camIndex + 1)
        if not ok then
            return false, reason
        end
        return true
    end

    -- control.md: Camera reset / look behind
    function vehicle.lookBehind(on)
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return false, "no_vehicle"
        end
        local active = engine:value(controlled, "getActiveCamera")
        if not on then
            if behind ~= nil and behind.camera == active then
                active.rotY = behind.rotY
            end
            behind = nil
            return true
        end
        if
            type(active) ~= "table"
            or not active.isRotatable
            or type(active.rotY) ~= "number"
            or type(active.origRotY) ~= "number"
        then
            return false, "not_supported"
        end
        if behind == nil or behind.camera ~= active then
            behind = { camera = active, rotY = active.rotY }
        end
        active.rotY = active.origRotY - math.pi
        return true
    end

    return { vehicle = vehicle }, nil
end

Taca.VehicleAdapter = VehicleAdapter
