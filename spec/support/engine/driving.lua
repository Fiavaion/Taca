-- Driving stand-ins for the vehicle, camera, assist and player adapters, built from
-- docs/engine/control.md sections A, C, E, F and G. Each method follows its ledger entry: the
-- same argument order and the same quirks (steering input zeroed by every vehicle update,
-- look callbacks captured when a camera activates, the worker key acting on release). The
-- numeric constant values are stand-ins; only their names are on disk.
--
--   local fake = FakeEngine.install()
--   Driving.install()
--   local tractor = Driving.tractor({ id = "t1" })
--   Driving.enter(tractor)          -- what entering does: camera on, vehicle actions registered
--   tractor:update(16)              -- one Drivable:onUpdate

local FakeEngine = require("spec.support.fake_engine")

local Driving = {}

local CRUISE = { OFF = 0, ACTIVE = 1, FULL = 2 }
local MOTOR = { OFF = 1, IGNITION = 2, STARTING = 3, ON = 4 }
local CATEGORY = { UNKNOWN = 0, KEYBOARD_MOUSE = 1, GAMEPAD = 2, WHEEL = 3 }
local MODE = { WORKER = 1, STEERING_ASSIST = 2 }

Driving.CRUISE = CRUISE
Driving.MOTOR = MOTOR
Driving.CATEGORY = CATEGORY
Driving.MODE = MODE
Driving.FRAME_MS = 16

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function sign(value)
    if value > 0 then
        return 1
    end
    if value < 0 then
        return -1
    end
    return 0
end

-- control.md: VehicleCamera look handlers; VehicleCamera:zoomSmoothly; Camera reset / look behind
local function cameraClass()
    local VehicleCamera = {}
    VehicleCamera.__index = VehicleCamera

    function VehicleCamera.new(vehicle, def)
        def = def or {}
        return setmetatable({
            vehicle = vehicle,
            isRotatable = def.rotatable ~= false,
            isInside = def.inside == true,
            rotX = 0,
            rotY = 0.25,
            origRotY = 0.25,
            zoom = 10,
            zoomTarget = 10,
            transMin = 5,
            transMax = 20,
            lastInputValues = { upDown = 0, leftRight = 0 },
            isActivated = false,
        }, VehicleCamera)
    end

    -- The look callbacks are registered here with the class function of this moment.
    function VehicleCamera:onActivate()
        self.isActivated = true
        self.lastInputValues = { upDown = 0, leftRight = 0 }
        self.callbacks = {
            leftRight = VehicleCamera.actionEventLookLeftRight,
            upDown = VehicleCamera.actionEventLookUpDown,
        }
    end

    function VehicleCamera:onDeactivate()
        self.isActivated = false
        self.callbacks = nil
    end

    local function scaled(inputValue, isMouse)
        if isMouse then
            return inputValue * 0.001 * 16.666
        end
        return inputValue * 0.001 * Driving.FRAME_MS
    end

    function VehicleCamera:actionEventLookLeftRight(_, inputValue, _, _, isMouse)
        self.lastInputValues.leftRight = self.lastInputValues.leftRight
            + scaled(inputValue, isMouse)
    end

    function VehicleCamera:actionEventLookUpDown(_, inputValue, _, _, isMouse)
        self.lastInputValues.upDown = self.lastInputValues.upDown + scaled(inputValue, isMouse)
    end

    function VehicleCamera:zoomSmoothly(offset)
        self.zoomTarget = math.min(self.transMax, math.max(self.transMin, self.zoomTarget + offset))
    end

    function VehicleCamera:update(_)
        self.zoom = self.zoomTarget
        if self.lastInputValues.upDown ~= 0 then
            if self.isRotatable and self.isActivated then
                self.rotX = self.rotX - self.lastInputValues.upDown
            end
            self.lastInputValues.upDown = 0
        end
        if self.lastInputValues.leftRight ~= 0 then
            if self.isRotatable and self.isActivated then
                self.rotY = self.rotY - self.lastInputValues.leftRight
            end
            self.lastInputValues.leftRight = 0
        end
    end

    return VehicleCamera
end

-- control.md: PlayerInputComponent move handlers; PlayerInputComponent:onInputEnter
local function playerInputClass()
    local PlayerInputComponent = FakeEngine.extend("PlayerInputComponent", {})
    PlayerInputComponent.__index = PlayerInputComponent

    function PlayerInputComponent.new(player)
        local self =
            setmetatable({ player = player, locked = false, frames = {} }, PlayerInputComponent)
        self:resetState()
        return self
    end

    function PlayerInputComponent:onInputMoveForward(_, inputValue)
        if self.locked then
            return
        end
        if
            math.abs(inputValue) <= g_gameSettings:getValue(GameSettings.SETTING.JOYSTICK_DEADZONE)
        then
            return
        end
        inputValue = clamp(inputValue, -1, 1)
        self.moveForward = self.moveForward - inputValue
        self.walkAxis = math.min(math.sqrt(self.moveRight ^ 2 + self.moveForward ^ 2), 1)
    end

    function PlayerInputComponent:onInputRun(_, inputValue)
        if self.locked then
            return
        end
        self.runAxis = clamp(inputValue, 0, 1)
    end

    function PlayerInputComponent:onInputEnter()
        local mission = g_currentMission
        if g_time <= mission.lastInteractionTime + 200 then
            return
        end
        if mission.interactiveVehicleInRange ~= nil then
            mission.interactiveVehicleInRange:interact(self.player)
        end
    end

    -- Body not on disk. The on-foot state machine moves the player from these values right
    -- after this call; the stand-in records them and clears them for the next frame.
    function PlayerInputComponent:update(_)
        self.frames[#self.frames + 1] = {
            moveForward = self.moveForward,
            walkAxis = self.walkAxis,
            runAxis = self.runAxis,
        }
        self:resetState()
    end

    function PlayerInputComponent:resetState()
        self.moveForward = 0
        self.moveRight = 0
        self.walkAxis = 0
        self.runAxis = 0
    end

    return PlayerInputComponent
end

local function gameSettings()
    local settings = { values = { steeringAssistLines = false, joystickDeadzone = 0.1 } }
    function settings:getValue(key)
        return self.values[key]
    end
    function settings:setValue(key, value)
        self.values[key] = value
    end
    return settings
end

-- Install the class tables, constants and settings the adapters read.
function Driving.install()
    FakeEngine.define("Drivable", {
        CRUISECONTROL_STATE_OFF = CRUISE.OFF,
        CRUISECONTROL_STATE_ACTIVE = CRUISE.ACTIVE,
        CRUISECONTROL_STATE_FULL = CRUISE.FULL,
    })
    FakeEngine.define("MotorState", MOTOR)
    FakeEngine.define("InputDevice", { CATEGORY = CATEGORY })
    FakeEngine.define("AIModeSelection", { MODE = MODE, MODE_CHANGE_DURATION = 500 })
    FakeEngine.extend("GameSettings", {
        SETTING = {
            STEERING_ASSIST_LINES = "steeringAssistLines",
            JOYSTICK_DEADZONE = "joystickDeadzone",
        },
    })
    FakeEngine.extend("g_gameSettings", gameSettings())
    FakeEngine.define("g_time", 1000)
    FakeEngine.define("VehicleCamera", cameraClass())
    playerInputClass()

    local player = FakeEngine.player
    player.inputComponent = PlayerInputComponent.new(player)
    function player:requestToEnterVehicle(vehicle)
        Driving.enter(vehicle)
    end
    FakeEngine.mission.lastInteractionTime = 0
    FakeEngine.mission.interactiveVehicleInRange = nil
end

-- Move the game clock on.
function Driving.advance(ms)
    _G.g_time = g_time + ms
end

local function addDrivable(vehicle, def)
    local maxKph = def.maxKph or 50
    local maxReverseKph = def.maxReverseKph or 20
    vehicle.lastSpeed = 0
    vehicle.movingDirection = 0
    vehicle.steerReads = {}
    vehicle.spec_drivable = {
        lastInputValues = {
            axisAccelerate = 0,
            axisBrake = 0,
            axisSteer = 0,
            axisSteerIsAnalog = false,
            axisSteerDeviceCategory = CATEGORY.UNKNOWN,
        },
        axisForward = 0,
        axisSide = 0,
        brakeToStop = false,
        cruiseControl = {
            state = CRUISE.OFF,
            minSpeed = 1,
            maxSpeed = maxKph,
            speed = maxKph,
            maxSpeedReverse = maxReverseKph,
            speedReverse = maxReverseKph,
        },
    }

    local motor = { currentDirection = 1, maxBackwardSpeed = maxReverseKph / 3.6 }
    vehicle.motor = motor
    -- control.md: VehicleMotor:getDrivingDirection; VehicleMotor:getMaximumBackwardSpeed
    function motor.getDrivingDirection(_)
        if def.manual then
            return motor.currentDirection
        end
        if vehicle.lastSpeed > 0.95 then
            return vehicle.movingDirection
        end
        return 0
    end
    function motor.getMaximumBackwardSpeed(_)
        return motor.maxBackwardSpeed
    end

    function vehicle:getMotor()
        return self.motor
    end
    function vehicle:getLastSpeed()
        return self.lastSpeed
    end
    function vehicle:getIsManualDirectionChangeActive()
        return def.manual == true and not self:getIsAIActive()
    end

    -- control.md: Drivable:setSteeringInput, with the steering assist override in front of it
    -- (Steering assist cancel on manual input).
    function vehicle:setSteeringInput(inputValue, isAnalog, deviceCategory)
        local assist = self.spec_aiAutomaticSteering
        if assist ~= nil then
            if assist.steeringEnabled then
                if deviceCategory ~= CATEGORY.KEYBOARD_MOUSE then
                    if g_time - assist.steeringLastEnableTime > 2500 then
                        if math.abs(inputValue - assist.lastSteeringInputValue) > 0.1 then
                            self:setAIAutomaticSteeringEnabled(false)
                        end
                    else
                        assist.lastSteeringInputValue = inputValue
                    end
                else
                    self:setAIAutomaticSteeringEnabled(false)
                end
            else
                assist.lastSteeringInputValue = inputValue
            end
        end
        local input = self.spec_drivable.lastInputValues
        input.axisSteer = inputValue
        if inputValue ~= 0 then
            input.axisSteerIsAnalog = isAnalog
            input.axisSteerDeviceCategory = deviceCategory
        end
    end

    -- control.md: Drivable:setAccelerationPedalInput / setBrakePedalInput
    function vehicle:setAccelerationPedalInput(inputValue)
        local input = self.spec_drivable.lastInputValues
        input.axisAccelerate = clamp(inputValue, 0, 1)
        input.targetSpeed = nil
        input.targetDirection = nil
    end
    function vehicle:setBrakePedalInput(inputValue)
        local input = self.spec_drivable.lastInputValues
        input.axisBrake = clamp(inputValue, 0, 1)
        input.targetSpeed = nil
        input.targetDirection = nil
    end

    -- control.md: Drivable:setCruiseControlState / setCruiseControlMaxSpeed
    function vehicle:setCruiseControlMaxSpeed(speed, speedReverse)
        local cruise = self.spec_drivable.cruiseControl
        if speed ~= nil then
            speed = clamp(speed, cruise.minSpeed, cruise.maxSpeed)
            if cruise.speed ~= speed then
                cruise.speed = speed
                if cruise.state == CRUISE.FULL then
                    cruise.state = CRUISE.ACTIVE
                end
            end
            if speedReverse ~= nil then
                cruise.speedReverse = clamp(speedReverse, cruise.minSpeed, cruise.maxSpeedReverse)
            end
        end
    end
    function vehicle:setCruiseControlState(state, _)
        self.spec_drivable.cruiseControl.state = state
    end
    function vehicle:getCruiseControlState()
        return self.spec_drivable.cruiseControl.state
    end
    function vehicle:getCruiseControlSpeed()
        local cruise = self.spec_drivable.cruiseControl
        if cruise.state == CRUISE.FULL then
            return cruise.maxSpeed
        end
        return cruise.speed
    end
    function vehicle:getCruiseControlMaxSpeed()
        return self.spec_drivable.cruiseControl.maxSpeed
    end

    -- control.md: Drivable:brakeToStop; Drivable:setTargetSpeedAndDirection
    function vehicle:brakeToStop()
        self.spec_drivable.brakeToStop = true
    end
    function vehicle:setTargetSpeedAndDirection(speed, direction)
        if direction > 0 then
            speed = speed * def.maxKph
        elseif direction < 0 then
            speed = speed * self.motor:getMaximumBackwardSpeed() * 3.6
        end
        self.spec_drivable.lastInputValues.targetSpeed = speed
        self.spec_drivable.lastInputValues.targetDirection = direction
    end

    -- One Drivable:onUpdate plus updateVehiclePhysics, with the speed reached at once.
    function vehicle:update(_)
        local spec = self.spec_drivable
        local input = spec.lastInputValues
        local cruise = spec.cruiseControl
        spec.axisForward = clamp(input.axisAccelerate - input.axisBrake, -1, 1)
        if spec.brakeToStop then
            self.lastSpeed = 0
            spec.brakeToStop = false
            input.targetSpeed = nil
            input.targetDirection = nil
        end
        if input.targetSpeed ~= nil and math.abs(input.targetSpeed) > 0.5 then
            spec.axisForward = input.targetDirection
        end
        self.steerReads[#self.steerReads + 1] = input.axisSteer
        spec.axisSide = input.axisSteer
        input.axisAccelerate = 0
        input.axisBrake = 0
        input.axisSteer = 0

        local started = self.spec_motorized.motorState == MOTOR.ON
        if started and spec.axisForward ~= 0 then
            cruise.state = CRUISE.OFF
        end
        if not started then
            return
        end
        if cruise.state ~= CRUISE.OFF then
            local direction = def.manual and self.motor.currentDirection or 1
            self.movingDirection = direction
            if direction < 0 then
                self.lastSpeed = math.min(cruise.speed, cruise.speedReverse)
            else
                self.lastSpeed = cruise.speed
            end
        elseif input.targetSpeed ~= nil then
            self.movingDirection = input.targetDirection
            self.lastSpeed = input.targetSpeed
        end
    end
end

-- control.md: Motorized motor state
local function addMotorized(vehicle, def)
    vehicle.spec_motorized = { motorState = def.motor == "off" and MOTOR.OFF or MOTOR.ON }
    function vehicle:getMotorState()
        return self.spec_motorized.motorState
    end
    function vehicle:getIsMotorStarted()
        return self.spec_motorized.motorState == MOTOR.ON
    end
    function vehicle:getCanMotorRun()
        return def.canRun ~= false
    end
    function vehicle:startMotor()
        local state = self.spec_motorized.motorState
        if state == MOTOR.OFF or state == MOTOR.IGNITION then
            self.spec_motorized.motorState = MOTOR.STARTING
        end
    end
    function vehicle:stopMotor()
        local state = self.spec_motorized.motorState
        if state == MOTOR.ON or state == MOTOR.STARTING then
            self.spec_motorized.motorState = MOTOR.OFF
            self:setCruiseControlState(CRUISE.OFF, true)
        end
    end
    -- The motor finishes starting (a later frame in the game).
    function vehicle:finishStarting()
        if self.spec_motorized.motorState == MOTOR.STARTING then
            self.spec_motorized.motorState = MOTOR.ON
        end
    end
end

-- control.md section G: Lights state read-back; Raise the game's light actions
local function addLights(vehicle, def)
    local states = def.lightStates or { { 0 }, { 0, 1 } }
    local maxLightState = 0
    for _, state in ipairs(states) do
        for _, lightType in ipairs(state) do
            maxLightState = math.max(maxLightState, lightType)
        end
    end
    local beacons = {}
    if def.beacons ~= false then
        beacons[1] = { active = false }
    end
    vehicle.spec_lights = {
        lightStates = states,
        numLightTypes = #states,
        maxLightStateMask = 2 ^ (maxLightState + 1) - 1,
        lightsTypesMask = 0,
        currentLightState = 0,
        beaconLights = beacons,
        beaconLightsActive = false,
    }

    function vehicle:getLightsTypesMask()
        return self.spec_lights.lightsTypesMask
    end
    function vehicle:getCanToggleLight()
        if self:getIsAIActive() then
            return false
        end
        if self.spec_lights.numLightTypes == 0 then
            return false
        end
        return g_localPlayer:getCurrentVehicle() == self
    end
    function vehicle:setNextLightsState(increment)
        local spec = self.spec_lights
        local base = spec.maxLightStateMask + 1
        local oldMask = spec.lightsTypesMask % base
        local current = spec.currentLightState + increment
        if current > #spec.lightStates or (spec.currentLightState == 0 and oldMask > 0) then
            current = 0
        elseif current < 0 then
            current = #spec.lightStates
        end
        local mask = spec.lightsTypesMask - oldMask
        if current > 0 then
            for _, lightType in ipairs(spec.lightStates[current]) do
                mask = mask + 2 ^ lightType
            end
        end
        spec.currentLightState = current
        spec.lightsTypesMask = mask
    end
    function vehicle:getBeaconLightsVisibility()
        return self.spec_lights.beaconLightsActive
    end
    function vehicle:setBeaconLightsVisibility(visibility)
        self.spec_lights.beaconLightsActive = visibility
        return true
    end
end

-- control.md: Enterable camera switching
local function addEnterable(vehicle, def)
    local cameras = {}
    for index = 1, def.cameras or 2 do
        cameras[index] =
            VehicleCamera.new(vehicle, { inside = index == 2, rotatable = def.rotatable })
    end
    vehicle.spec_enterable = { cameras = cameras, numCameras = #cameras, camIndex = 1 }
    function vehicle:getActiveCamera()
        return self.spec_enterable.activeCamera
    end
    function vehicle:setActiveCameraIndex(index)
        local spec = self.spec_enterable
        if spec.camIndex == index and spec.activeCamera ~= nil then
            return
        end
        if spec.activeCamera ~= nil then
            spec.activeCamera:onDeactivate()
        end
        spec.camIndex = index
        if spec.camIndex > spec.numCameras then
            spec.camIndex = 1
        end
        spec.activeCamera = spec.cameras[spec.camIndex]
        spec.activeCamera:onActivate()
    end
    -- control.md: g_localPlayer:getCurrentVehicle / requestToEnterVehicle (Enterable:interact)
    function vehicle:interact(player)
        player:requestToEnterVehicle(self)
    end
end

-- state.md: vehicle:getIsAIActive, getCanStartAIVehicle; control.md: TOGGLE_AI
local function addAi(vehicle, def)
    vehicle.spec_aiJobVehicle = { job = nil }
    vehicle.spec_aiModeSelection = {
        currentMode = def.mode == "assist" and MODE.STEERING_ASSIST or MODE.WORKER,
        modeChangeStartTime = 0,
    }
    vehicle.hasPermission = def.permission ~= false
    function vehicle:getIsAIActive()
        return self.spec_aiJobVehicle.job ~= nil
    end
    function vehicle:getCanStartAIVehicle()
        return not self:getIsAIActive() and def.canStart ~= false
    end
    function vehicle:getHasStartableAIJob()
        return def.startable ~= false
    end
    function vehicle:getAIModeSelection()
        return self.spec_aiModeSelection.currentMode
    end
    function vehicle:toggleAIVehicle()
        if self:getIsAIActive() then
            self.spec_aiJobVehicle.job = nil
        elseif self:getHasStartableAIJob() then
            self.spec_aiJobVehicle.job = { vehicle = self }
        else
            self.openedAiMenu = true
        end
    end
    -- control.md: TOGGLE_AI (AIModeSelection.actionEventToggleAIState)
    function vehicle.actionEventToggleAIState(self, _, inputValue)
        local spec = self.spec_aiModeSelection
        if inputValue == 1 then
            if spec.modeChangeStartTime == 0 then
                spec.modeChangeStartTime = g_time
            end
            if spec.modeChangeStartTime + AIModeSelection.MODE_CHANGE_DURATION < g_time then
                self.openedAiDialog = true
                spec.modeChangeStartTime = 0
            end
        elseif spec.modeChangeStartTime ~= 0 then
            spec.modeChangeStartTime = 0
            if spec.currentMode == MODE.WORKER then
                if self.hasPermission then
                    self:toggleAIVehicle()
                end
            elseif spec.currentMode == MODE.STEERING_ASSIST then
                if self:getIsAIAutomaticSteeringAllowed() then
                    self:setAIAutomaticSteeringEnabled()
                end
            end
        end
    end
end

-- control.md: AIAutomaticSteering:getIsAIAutomaticSteeringAllowed / setAIAutomaticSteeringEnabled
local function addAssist(vehicle, def)
    vehicle.spec_aiAutomaticSteering = {
        steeringEnabled = false,
        steeringFieldCourse = def.course ~= false and { currentSegment = 1 } or nil,
        lastSteeringInputValue = 0,
        steeringLastEnableTime = 0,
    }
    function vehicle:getIsAIAutomaticSteeringAllowed()
        local course = self.spec_aiAutomaticSteering.steeringFieldCourse
        if course == nil then
            return false, "no course"
        end
        if course.currentSegment == nil then
            return false, "no segment"
        end
        return true
    end
    function vehicle:setAIAutomaticSteeringEnabled(isEnabled)
        local spec = self.spec_aiAutomaticSteering
        if isEnabled == nil then
            isEnabled = not spec.steeringEnabled
        end
        if isEnabled ~= spec.steeringEnabled then
            spec.steeringEnabled = isEnabled
            if isEnabled then
                spec.steeringLastEnableTime = g_time
            end
        end
    end
end

-- A drivable tractor as the ledger describes it. def: id, name, maxKph, maxReverseKph, manual,
-- motor ("on"|"off"), canRun, lightStates, beacons, cameras, rotatable, assist, course, mode
-- ("worker"|"assist"), canStart, startable, permission.
function Driving.tractor(def)
    def = def or {}
    def.maxKph = def.maxKph or 50
    local vehicle = FakeEngine.vehicle({ id = def.id or "t1", name = def.name or "Fendt 942" })
    vehicle.def = def
    addAi(vehicle, def)
    addDrivable(vehicle, def)
    addMotorized(vehicle, def)
    addLights(vehicle, def)
    addEnterable(vehicle, def)
    if def.assist ~= false then
        addAssist(vehicle, def)
    end
    return vehicle
end

-- Register the action events the game registers for an entered vehicle (onRegisterActionEvents
-- of Lights, Motorized, AIModeSelection, AIAutomaticSteering), each calling the game's handler.
local function registerVehicleActions(vehicle)
    -- control.md section G: Raise the game's light actions
    FakeEngine.action("TOGGLE_LIGHTS", vehicle, function(self)
        if self:getCanToggleLight() then
            self:setNextLightsState(1)
        end
    end)
    FakeEngine.action("TOGGLE_BEACON_LIGHTS", vehicle, function(self)
        if self:getCanToggleLight() then
            self:setBeaconLightsVisibility(not self.spec_lights.beaconLightsActive)
        end
    end)
    -- control.md: Motorized.actionEventDirectionChange / ReverseDriving (manual mode only)
    if vehicle.def.manual then
        local function shift(direction)
            return function(self)
                local motor = self.motor
                motor.currentDirection = direction or -motor.currentDirection
            end
        end
        FakeEngine.action("DIRECTION_CHANGE", vehicle, shift(nil))
        FakeEngine.action("DIRECTION_CHANGE_POS", vehicle, shift(1))
        FakeEngine.action("DIRECTION_CHANGE_NEG", vehicle, shift(-1))
    end
    FakeEngine.action("TOGGLE_AI", vehicle, vehicle.actionEventToggleAIState)
    -- control.md: Steering assist guide lines setting
    if vehicle.spec_aiAutomaticSteering ~= nil then
        FakeEngine.action("TOGGLE_AI_STEERING_LINES", vehicle, function()
            local key = GameSettings.SETTING.STEERING_ASSIST_LINES
            g_gameSettings:setValue(key, not g_gameSettings:getValue(key), true)
        end)
    end
end

-- Enter a vehicle the way the game does: its active camera activates and its actions register.
function Driving.enter(vehicle)
    FakeEngine.enter(vehicle)
    FakeEngine.input.events = {}
    FakeEngine.actions = {}
    vehicle:setActiveCameraIndex(vehicle.spec_enterable.camIndex)
    registerVehicleActions(vehicle)
end

-- Leave to the ground: the camera deactivates and cruise goes off (Drivable:onLeaveVehicle).
function Driving.leave()
    local vehicle = FakeEngine.current
    FakeEngine.enter(nil)
    FakeEngine.input.events = {}
    if vehicle ~= nil then
        vehicle.spec_enterable.activeCamera:onDeactivate()
        vehicle.spec_enterable.activeCamera = nil
        vehicle:setCruiseControlState(CRUISE.OFF, true)
    end
end

-- The game moving the mouse or a stick on the active camera's registered look callback.
function Driving.look(camera, inputValue, isMouse)
    camera.callbacks.leftRight(
        camera,
        "AXIS_LOOK_LEFTRIGHT_VEHICLE",
        inputValue,
        nil,
        true,
        isMouse
    )
    camera.callbacks.upDown(camera, "AXIS_LOOK_UPDOWN_VEHICLE", inputValue, nil, true, isMouse)
end

-- The game's zoom action on the active camera (Enterable.actionEventCameraZoomInOut calls the
-- camera's zoomSmoothly method; control.md: VehicleCamera:zoomSmoothly).
function Driving.zoom(camera, offset)
    camera:zoomSmoothly(offset)
end

-- One on-foot frame: PlayerOnFootStateMachine:updateAsCurrent runs the input component update.
function Driving.footFrame()
    g_localPlayer.inputComponent:update(Driving.FRAME_MS)
end

return Driving
