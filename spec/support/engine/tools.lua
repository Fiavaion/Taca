-- Stand-ins for implements, built from docs/engine/control.md sections B and G. Each function
-- takes the ledger's arguments in the ledger's order and asserts their types, so an adapter that
-- calls it wrongly fails a spec. Quirks the ledger records are reproduced: the fold animation
-- takes time and its working direction can be inverted, a tool with needsLowering="false",
-- lowering that needs the attacher joint index, a header lowered by attacher joint control.
--
--   local FakeEngine = require("spec.support.fake_engine")
--   local Tools = require("spec.support.engine.tools")
--   Tools.install(FakeEngine)
--   local tractor = Tools.tractor({ id = "t1" })
--   local seeder = Tools.implement({ id = "s1", specs = { "spec_sowingMachine" } })
--   Tools.withFold(seeder)
--   Tools.attach(tractor, seeder)

local Tools = {}

local FakeEngine
local foldables = {}

local function attachedEntry(vehicle, object)
    for index, implement in ipairs(vehicle.spec_attacherJoints.attachedImplements) do
        if implement.object == object then
            return implement, index
        end
    end
    return nil
end

local function root(vehicle)
    return vehicle.rootVehicle or vehicle
end

-- control.md: Vehicle.actionEventToggleSelection. Steps to the next selectable object.
local function toggleSelection(self)
    local list = self.selectableObjects
    if #list == 0 then
        return
    end
    local index = self.currentSelection.index + 1
    if index > #list then
        index = 1
    end
    self.currentSelection.index = index
    self.currentSelection.object = list[index]
end

-- control.md: Pipe.actionEventTogglePipe
local function togglePipe(self)
    local spec = self.spec_pipe
    local nextState = spec.targetState + 1
    if nextState > spec.numStates then
        nextState = 1
    end
    if self:getIsPipeStateChangeAllowed(nextState) then
        self:setPipeState(nextState)
    elseif nextState ~= 1 and self:getIsPipeStateChangeAllowed(1) then
        self:setPipeState(1)
    end
end

-- control.md: Cover.actionEventToggleCover
local function toggleCover(self)
    local spec = self.spec_cover
    local newState = spec.state + 1
    if newState > #spec.covers then
        newState = 0
    end
    if self:getIsNextCoverStateAllowed(newState) then
        self:setCoverState(newState)
    end
end

-- control.md: AttacherJointControl lowering
local function controlSetPoint(self)
    local spec = self.spec_attacherJointControl
    if spec.jointDesc ~= nil then
        if self:getControlAttacherJointDirection() then
            spec.heightTargetAlpha = spec.jointDesc.lowerAlpha
        else
            spec.heightTargetAlpha = spec.jointDesc.upperAlpha
        end
    end
end

-- G. Tool axes: Cylindered.actionEventInput
local function axisInput(self, actionName, inputValue, callbackState, isAnalog, isMouse)
    assert(type(inputValue) == "number", "actionEventInput: inputValue is not a number")
    assert(type(callbackState) == "number", "actionEventInput: callbackState is not an index")
    assert(isAnalog == true, "actionEventInput: isAnalog must be true for an axis")
    assert(isMouse == false, "actionEventInput: mouse scaling is not wanted")
    assert(inputValue >= -1 and inputValue <= 1, "actionEventInput: inputValue out of range")
    local tool = self.spec_cylindered.movingTools[callbackState]
    assert(tool ~= nil, "actionEventInput: no moving tool " .. tostring(callbackState))
    assert(actionName == tool.axis, "actionEventInput: action name does not match the tool")
    if tool.invertAxis then
        tool.move = -inputValue
    else
        tool.move = inputValue
    end
end

function Tools.install(fakeEngine)
    FakeEngine = fakeEngine
    foldables = {}
    FakeEngine.extend("Vehicle", { actionEventToggleSelection = toggleSelection })
    FakeEngine.define("Pipe", { actionEventTogglePipe = togglePipe })
    FakeEngine.define("Cover", { actionEventToggleCover = toggleCover })
    FakeEngine.define(
        "AttacherJointControl",
        { actionEventAttacherJointControlSetPoint = controlSetPoint }
    )
    FakeEngine.define("Cylindered", { actionEventInput = axisInput })
    -- The real values are not on disk; strings make an adapter that relies on numbers fail.
    FakeEngine.define("Trailer", {
        TIPSTATE_CLOSED = "closed",
        TIPSTATE_OPENING = "opening",
        TIPSTATE_OPEN = "open",
        TIPSTATE_CLOSING = "closing",
    })
    FakeEngine.define("AttacherJoints", { JOINTTYPE_ATTACHABLEFRONTLOADER = "frontloader" })
    FakeEngine.extend("FillType", { HERBICIDE = 8, LIME = 9 })
    FakeEngine.extend("GameSettings", { SETTING = { EASY_ARM_CONTROL = "easyArmControl" } })
    local settings = { values = { easyArmControl = false } }
    function settings:getValue(name)
        return self.values[name]
    end
    Tools.settings = FakeEngine.extend("g_gameSettings", settings)
end

local function addSpecs(vehicle, specs)
    for _, name in ipairs(specs or {}) do
        vehicle[name] = vehicle[name] or {}
    end
end

-- AttacherJoints: anything implements hang on (a tractor, a trailer pulling a trailer).
function Tools.makeAttacher(vehicle)
    vehicle.spec_attacherJoints = {
        attachedImplements = {},
        attacherJoints = {},
        attachableInfo = {},
    }
    vehicle.isServer = true

    function vehicle:getAttachedImplements()
        return self.spec_attacherJoints.attachedImplements
    end
    function vehicle:getAttacherJointIndexFromObject(object)
        local implement = attachedEntry(self, object)
        return implement and implement.jointDescIndex or nil
    end
    function vehicle:getAttacherJointDescFromObject(object)
        local implement = attachedEntry(self, object)
        if implement == nil then
            return nil
        end
        return self.spec_attacherJoints.attacherJoints[implement.jointDescIndex]
    end
    function vehicle:getJointMoveDown(jointDescIndex)
        local joint = self.spec_attacherJoints.attacherJoints[jointDescIndex]
        return joint.allowsLowering and joint.moveDown or false
    end
    function vehicle:setJointMoveDown(jointDescIndex, moveDown, noEventSend)
        assert(type(moveDown) == "boolean", "setJointMoveDown: moveDown is not a boolean")
        local joint = self.spec_attacherJoints.attacherJoints[jointDescIndex]
        if joint ~= nil and joint.allowsLowering then
            joint.moveDown = moveDown
        end
        return true
    end
    -- Does nothing without a joint index, as in the game.
    function vehicle:handleLowerImplementByAttacherJointIndex(attacherJointIndex, direction)
        if attacherJointIndex == nil then
            return
        end
        for _, implement in ipairs(self.spec_attacherJoints.attachedImplements) do
            if implement.jointDescIndex == attacherJointIndex then
                local joint = self.spec_attacherJoints.attacherJoints[attacherJointIndex]
                if implement.object:getAllowsLowering() and joint.allowsLowering then
                    if direction == nil then
                        direction = not joint.moveDown
                    end
                    self:setJointMoveDown(attacherJointIndex, direction, false)
                end
            end
        end
    end
    function vehicle:detachImplementByObject(object, noEventSend)
        local _, index = attachedEntry(self, object)
        if index ~= nil then
            table.remove(self.spec_attacherJoints.attachedImplements, index)
            object.spec_attachable.attacherVehicle = nil
            local top = root(self)
            for at, selectable in ipairs(top.selectableObjects) do
                if selectable == object.selectionObject then
                    table.remove(top.selectableObjects, at)
                end
            end
            top.currentSelection.object = top.selectableObjects[1]
            top.currentSelection.index = 1
        end
        return true
    end
    return vehicle
end

local function selectable(vehicle)
    vehicle.selectionObject = { vehicle = vehicle, subSelections = {} }
    function vehicle:getSelectedObject()
        return root(self).currentSelection.object
    end
    function vehicle:getSelectedVehicle()
        local object = self:getSelectedObject()
        return object and object.vehicle or nil
    end
    function vehicle:getRawSpeedLimit()
        return self.speedLimit
    end
end

-- The driven vehicle: identity, attacher joints, selection, motor.
function Tools.tractor(def)
    def = def or {}
    local vehicle = FakeEngine.vehicle(def)
    addSpecs(vehicle, def.specs)
    Tools.makeAttacher(vehicle)
    selectable(vehicle)
    vehicle.speedLimit = math.huge
    vehicle.powered = def.powered ~= false
    vehicle.selectableObjects = { vehicle.selectionObject }
    vehicle.currentSelection = { object = vehicle.selectionObject, index = 1, subIndex = 1 }
    function vehicle:getIsPowered()
        return self.powered
    end
    function vehicle:getActiveFarm()
        return self.ownerFarmId
    end
    function vehicle:attachImplementFromInfo(info)
        assert(type(info) == "table", "attachImplementFromInfo: info is not a table")
        if info.attachable == nil then
            return false
        end
        Tools.attach(info.attacherVehicle, info.attachable)
        info.attachable = nil
        info.attacherVehicle = nil
        return true
    end
    return vehicle
end

-- An implement (Attachable). `def.needsLowering = false` and `def.allowsLowering = false`
-- set its input joint; `def.speedLimit` its working speed.
function Tools.implement(def)
    def = def or {}
    local vehicle = FakeEngine.vehicle(def)
    addSpecs(vehicle, def.specs)
    selectable(vehicle)
    vehicle.speedLimit = def.speedLimit or math.huge
    vehicle.spec_attachable = {
        attacherJoint = {
            needsLowering = def.needsLowering ~= false,
            allowsLowering = def.allowsLowering ~= false,
        },
        detachAllowed = true,
        attachAllowed = true,
    }
    function vehicle:getAttacherVehicle()
        return self.spec_attachable.attacherVehicle
    end
    function vehicle:getActiveInputAttacherJoint()
        return self.spec_attachable.attacherJoint
    end
    function vehicle:getAllowsLowering()
        return self.spec_attachable.attacherJoint.allowsLowering and not self.loweringBlocked
    end
    function vehicle:getIsLowered(defaultIsLowered)
        if self.spec_pickup ~= nil and self.spec_pickup.isLowered ~= nil then
            return self.spec_pickup.isLowered
        end
        local attacher = self:getAttacherVehicle()
        if attacher ~= nil then
            local joint = attacher:getAttacherJointDescFromObject(self)
            if joint ~= nil and joint.allowsLowering then
                return joint.moveDown
            end
        end
        return defaultIsLowered or false
    end
    function vehicle:setLoweredAll(doLowering, jointDescIndex)
        assert(type(doLowering) == "boolean", "setLoweredAll: doLowering is not a boolean")
        if self.ignoresLowerAll then
            return
        end
        self:getAttacherVehicle()
            :handleLowerImplementByAttacherJointIndex(jointDescIndex, doLowering)
        if self.spec_pickup ~= nil then
            self:setPickupState(doLowering)
        end
    end
    function vehicle:getIsPowered()
        local attacher = self:getAttacherVehicle()
        if attacher == nil then
            return false
        end
        return attacher:getIsPowered()
    end
    function vehicle:isAttachAllowed(farmId, attacherVehicle)
        assert(type(farmId) == "number", "isAttachAllowed: farmId is not a number")
        assert(type(attacherVehicle) == "table", "isAttachAllowed: attacherVehicle missing")
        return self.spec_attachable.attachAllowed, nil
    end
    function vehicle:isDetachAllowed()
        return self.spec_attachable.detachAllowed, nil
    end
    function vehicle:startDetachProcess(noEventSend)
        self:getAttacherVehicle():detachImplementByObject(self)
        return true
    end
    return vehicle
end

-- Hang `implement` on `parent` at a new attacher joint. `joint` fields: allowsLowering
-- (default true), jointType.
function Tools.attach(parent, implement, joint)
    joint = joint or {}
    local joints = parent.spec_attacherJoints.attacherJoints
    local jointDescIndex = #joints + 1
    joints[jointDescIndex] = {
        allowsLowering = joint.allowsLowering ~= false,
        moveDown = false,
        jointType = joint.jointType,
    }
    local list = parent.spec_attacherJoints.attachedImplements
    list[#list + 1] = { object = implement, jointDescIndex = jointDescIndex }
    implement.spec_attachable.attacherVehicle = parent
    implement.rootVehicle = root(parent)
    local top = root(parent)
    top.selectableObjects[#top.selectableObjects + 1] = implement.selectionObject
    return implement
end

-- Put the selection on `vehicle` (the root itself or one of its implements).
function Tools.select(top, vehicle)
    for index, object in ipairs(top.selectableObjects) do
        if object.vehicle == vehicle then
            top.currentSelection.object = object
            top.currentSelection.index = index
        end
    end
end

-- Something attachable is in range of `attacherVehicle` (default: the tractor itself).
function Tools.inRange(top, implement, attacherVehicle)
    local info = top.spec_attacherJoints.attachableInfo
    info.attachable = implement
    info.attacherVehicle = attacherVehicle or top
    info.attacherVehicleJointDescIndex = #(attacherVehicle or top).spec_attacherJoints.attacherJoints
        + 1
    info.attachableJointDescIndex = 1
end

-- Foldable. `opts.turnOnFoldDirection` (1 or -1) is the working direction; the tool starts
-- folded, at the opposite end. `opts.durationMs` is how long a full fold takes.
function Tools.withFold(vehicle, opts)
    opts = opts or {}
    local direction = opts.turnOnFoldDirection or 1
    vehicle.spec_foldable = {
        hasFoldingParts = true,
        foldingParts = { {} },
        turnOnFoldDirection = direction,
        foldAnimTime = direction > 0 and 0 or 1,
        foldMoveDirection = 0,
        moveToMiddle = false,
        isFoldAllowed = opts.allowed ~= false,
        foldMiddleAnimTime = opts.foldMiddleAnimTime,
        durationMs = opts.durationMs or 1000,
    }
    if opts.unfolded then
        vehicle.spec_foldable.foldAnimTime = direction > 0 and 1 or 0
    end
    function vehicle:getIsUnfolded()
        local spec = self.spec_foldable
        return (spec.turnOnFoldDirection == -1 and spec.foldAnimTime == 0)
            or (spec.turnOnFoldDirection == 1 and spec.foldAnimTime == 1)
    end
    function vehicle:getFoldAnimTime()
        return self.spec_foldable.foldAnimTime
    end
    function vehicle:getIsFoldAllowed(foldDirection, onAiTurnOn)
        assert(foldDirection == 1 or foldDirection == -1, "getIsFoldAllowed: bad direction")
        assert(type(onAiTurnOn) == "boolean", "getIsFoldAllowed: onAiTurnOn is not a boolean")
        return self.spec_foldable.isFoldAllowed, nil
    end
    function vehicle:getIsFoldMiddleAllowed()
        local spec = self.spec_foldable
        return spec.isFoldAllowed and spec.foldMiddleAnimTime ~= nil
    end
    function vehicle:setFoldState(foldDirection, moveToMiddle, noEventSend)
        assert(foldDirection == 1 or foldDirection == -1, "setFoldState: bad direction")
        assert(type(moveToMiddle) == "boolean", "setFoldState: moveToMiddle is not a boolean")
        local spec = self.spec_foldable
        spec.foldMoveDirection = foldDirection
        spec.moveToMiddle = moveToMiddle and spec.foldMiddleAnimTime ~= nil
    end
    foldables[#foldables + 1] = vehicle
    return vehicle
end

-- Run every fold animation on by `ms`.
function Tools.advance(ms)
    for _, vehicle in ipairs(foldables) do
        local spec = vehicle.spec_foldable
        if math.abs(spec.foldMoveDirection) > 0.1 then
            local t = spec.foldAnimTime + spec.foldMoveDirection * ms / spec.durationMs
            spec.foldAnimTime = math.max(0, math.min(1, t))
            if spec.foldAnimTime == 0 or spec.foldAnimTime == 1 then
                spec.foldMoveDirection = 0
            end
        end
    end
end

-- TurnOnVehicle. `opts.byAttacher`: turned on by the vehicle it hangs on (a combine header).
function Tools.withPower(vehicle, opts)
    opts = opts or {}
    vehicle.spec_turnOnVehicle = {
        isTurnedOn = false,
        turnedOnByAttacherVehicle = opts.byAttacher == true,
    }
    function vehicle:getCanToggleTurnedOn()
        return not self.spec_turnOnVehicle.turnedOnByAttacherVehicle
    end
    function vehicle:getCanBeTurnedOn()
        if not self:getIsPowered() then
            return false
        end
        if self.spec_foldable ~= nil and not self:getIsUnfolded() then
            return false
        end
        local sprayer = self.spec_sprayer
        if sprayer ~= nil and sprayer.needsToBeFilledToTurnOn then
            if self:getFillUnitFillLevel(self:getSprayerFillUnitIndex()) <= 0 then
                return false
            end
        end
        return true
    end
    function vehicle:getIsTurnedOn()
        return self.spec_turnOnVehicle.isTurnedOn
    end
    function vehicle:setIsTurnedOn(isTurnedOn, noEventSend)
        assert(type(isTurnedOn) == "boolean", "setIsTurnedOn: isTurnedOn is not a boolean")
        self.spec_turnOnVehicle.isTurnedOn = isTurnedOn
    end
    return vehicle
end

-- Sprayer with one fill unit holding `opts.level` litres. `opts.takes` lists the fill type
-- names the tank supports (a field sprayer's herbicide when not given).
function Tools.withSprayer(vehicle, opts)
    opts = opts or {}
    local supported = {}
    for _, name in ipairs(opts.takes or { "HERBICIDE" }) do
        supported[FillType[name]] = true
    end
    vehicle.spec_sprayer = {
        needsToBeFilledToTurnOn = true,
        isManureSpreader = opts.manure == true,
        isSlurryTanker = opts.slurry == true,
        fillUnitIndex = 1,
        level = opts.level or 1000,
    }
    function vehicle:getSprayerFillUnitIndex()
        return self.spec_sprayer.fillUnitIndex
    end
    function vehicle:getFillUnitSupportsFillType(fillUnitIndex, fillType)
        assert(fillUnitIndex == 1, "getFillUnitSupportsFillType: bad fill unit index")
        assert(fillType ~= nil, "getFillUnitSupportsFillType: fillType is nil")
        return supported[fillType]
    end
    function vehicle:getFillUnitFillLevel(fillUnitIndex)
        assert(fillUnitIndex == 1, "getFillUnitFillLevel: bad fill unit index")
        return self.spec_sprayer.level
    end
    return vehicle
end

function Tools.withTrailer(vehicle)
    vehicle.spec_trailer = {
        tipState = Trailer.TIPSTATE_CLOSED,
        tipSides = { {} },
        preferedTipSideIndex = 1,
    }
    function vehicle:getTipState()
        return self.spec_trailer.tipState
    end
    function vehicle:startTipping(tipSideIndex, noEventSend)
        local spec = self.spec_trailer
        local index = tipSideIndex or spec.preferedTipSideIndex
        if spec.tipSides[index] ~= nil then
            spec.currentTipSideIndex = index
            spec.tipState = Trailer.TIPSTATE_OPENING
        end
    end
    function vehicle:stopTipping(noEventSend)
        local spec = self.spec_trailer
        if spec.tipSides[spec.currentTipSideIndex] ~= nil then
            spec.tipState = Trailer.TIPSTATE_CLOSING
        end
    end
    return vehicle
end

function Tools.withPipe(vehicle)
    vehicle.spec_pipe =
        { numStates = 2, targetState = 1, currentState = 1, isStateChangeAllowed = true }
    function vehicle:getIsPipeStateChangeAllowed(pipeState)
        assert(type(pipeState) == "number", "getIsPipeStateChangeAllowed: bad state")
        return self.spec_pipe.isStateChangeAllowed
    end
    function vehicle:setPipeState(pipeState, noEventSend)
        assert(type(pipeState) == "number", "setPipeState: bad state")
        self.spec_pipe.targetState = math.min(pipeState, self.spec_pipe.numStates)
        self.spec_pipe.currentState = 0
    end
    return vehicle
end

function Tools.withCover(vehicle)
    vehicle.spec_cover = { hasCovers = true, covers = { {} }, state = 0, runningAnimations = {} }
    function vehicle:getIsNextCoverStateAllowed(nextState)
        return #self.spec_cover.runningAnimations <= 1
    end
    function vehicle:setCoverState(state, noEventSend)
        assert(type(state) == "number", "setCoverState: bad state")
        self.spec_cover.state = state
    end
    return vehicle
end

-- A combine header: lowered by attacher joint control, turned on by the combine.
function Tools.withHeightControl(vehicle)
    vehicle.spec_attacherJointControl = {
        heightController = { moveAlpha = 0 },
        jointDesc = { lowerAlpha = 1, upperAlpha = 0 },
        heightTargetAlpha = -1,
    }
    function vehicle:getControlAttacherJointDirection()
        local spec = self.spec_attacherJointControl
        if spec.heightTargetAlpha ~= -1 then
            return spec.heightTargetAlpha == spec.jointDesc.upperAlpha
        end
        local lastAlpha = spec.heightController.moveAlpha
        return math.abs(lastAlpha - spec.jointDesc.lowerAlpha)
            > math.abs(lastAlpha - spec.jointDesc.upperAlpha)
    end
    return vehicle
end

function Tools.withPickup(vehicle)
    vehicle.spec_pickup = { isLowered = false }
    function vehicle:getCanChangePickupState(spec, newState)
        assert(spec == self.spec_pickup, "getCanChangePickupState: spec is not spec_pickup")
        assert(type(newState) == "boolean", "getCanChangePickupState: bad state")
        return true
    end
    function vehicle:setPickupState(isPickupLowered, noEventSend)
        assert(type(isPickupLowered) == "boolean", "setPickupState: bad state")
        self.spec_pickup.isLowered = isPickupLowered
    end
    if vehicle.getIsLowered == nil then
        function vehicle:getIsLowered()
            return self.spec_pickup.isLowered
        end
    end
    return vehicle
end

-- Cylindered moving tools, each { axis = "AXIS_..." } plus optional controlGroupIndex,
-- invertAxis, isActive.
function Tools.withMovingTools(vehicle, tools)
    local list = {}
    for index, def in ipairs(tools) do
        list[index] = {
            axis = def.axis,
            axisActionIndex = def.axis,
            controlGroupIndex = def.controlGroupIndex or 0,
            invertAxis = def.invertAxis == true,
            isActive = def.isActive ~= false,
            hasRequiredConfigurations = true,
            move = 0,
        }
    end
    vehicle.spec_cylindered = { movingTools = list, currentControlGroupIndex = 1 }
    function vehicle:getIsMovingToolActive(movingTool)
        return movingTool.isActive and movingTool.hasRequiredConfigurations
    end
    return vehicle
end

return Tools
