-- Implements on the controlled vehicle: what is attached and in what state (`describe`, used by
-- the vehicle snapshot), the `tool` port group (lower, fold, power, attach, detach, select, tip,
-- pipe, cover) and the tool-mode axes of the `vehicle` group (CTL-8).
--
-- Ledger: docs/engine/control.md section B "Implements" and section G "Tool axes". Every call
-- goes through `engine:call` or `staticCall`, so a missing function degrades to `not_supported`
-- and a throw to `engine_error`. Game globals are read only inside functions.
--
-- Technique for lowering, folding and turning on learnt from FS25_additionalInputs (all rights
-- reserved, read only) and Farmhand (MIT, (c) 2026 FlowKits); no code is copied from either.

local ToolAdapter = {}

-- A game function stored on a class table and called with an explicit object, such as
-- `Pipe.actionEventTogglePipe(vehicle)`: the same code the game's key runs, on a target we choose.
local function staticCall(class, name, ...)
    if type(class) ~= "table" or type(class[name]) ~= "function" then
        return false, "not_supported"
    end
    if not Taca.Safe.call("engine." .. name, class[name], ...) then
        return false, "engine_error"
    end
    return true
end

local function specOf(obj, name)
    local spec = obj[name]
    if type(spec) == "table" then
        return spec
    end
    return nil
end

-- control.md: AttacherJoints:getAttachedImplements. Depth first, in attach order, so a trailer
-- behind a trailer follows the one it hangs on.
local function addAttached(engine, vehicle, out)
    local implements = engine:value(vehicle, "getAttachedImplements")
    if type(implements) ~= "table" then
        return
    end
    for _, implement in ipairs(implements) do
        local object = type(implement) == "table" and implement.object or nil
        if type(object) == "table" then
            out[#out + 1] = object
            addAttached(engine, object, out)
        end
    end
end

-- control.md: Attacher joint lookups
local function attacherJoint(engine, obj)
    local attacher = engine:value(obj, "getAttacherVehicle")
    if type(attacher) ~= "table" then
        return nil, nil
    end
    return attacher, engine:value(attacher, "getAttacherJointDescFromObject", obj)
end

-- control.md: Sprayer kinds. What a sprayer-class tool can put on a field decides which
-- board cards it suits: `spreader` limes, `sprayer` kills weeds, and all three fertilise.
-- When the game cannot say what the tank takes, the tool is offered for fertilising only.
local function sprayerKind(engine, obj, sprayer)
    if sprayer.isManureSpreader == true or sprayer.isSlurryTanker == true then
        return "fertiliser"
    end
    local index = engine:value(obj, "getSprayerFillUnitIndex")
    local fillTypes = FillType
    if index == nil or type(fillTypes) ~= "table" then
        return "fertiliser"
    end
    local function takes(fillType)
        return fillType ~= nil
            and engine:value(obj, "getFillUnitSupportsFillType", index, fillType) == true
    end
    if takes(fillTypes.LIME) then
        return "spreader"
    end
    if takes(fillTypes.HERBICIDE) then
        return "sprayer"
    end
    return "fertiliser"
end

-- control.md: Kind from specializations
local function kindOf(engine, obj, jointDesc)
    if specOf(obj, "spec_sowingMachine") then
        return "seeder"
    end
    if specOf(obj, "spec_plow") then
        return "plough"
    end
    if specOf(obj, "spec_cultivator") then
        return "cultivator"
    end
    local sprayer = specOf(obj, "spec_sprayer")
    if sprayer then
        return sprayerKind(engine, obj, sprayer)
    end
    if specOf(obj, "spec_mower") then
        return "mower"
    end
    if specOf(obj, "spec_cutter") then
        return "header"
    end
    if specOf(obj, "spec_baler") then
        return "baler"
    end
    local joints = AttacherJoints
    local frontloader = type(joints) == "table" and joints.JOINTTYPE_ATTACHABLEFRONTLOADER or nil
    if
        specOf(obj, "spec_shovel")
        or (
            frontloader ~= nil
            and type(jointDesc) == "table"
            and jointDesc.jointType == frontloader
        )
    then
        return "loader"
    end
    if specOf(obj, "spec_trailer") then
        return "trailer"
    end
    return "other"
end

-- Which way this tool lowers (control.md: Lowering routes). nil: it has nothing to lower.
local function lowerRoute(engine, obj, attacher, jointDesc)
    local foldable = specOf(obj, "spec_foldable")
    local hasMiddle = foldable ~= nil
        and foldable.hasFoldingParts == true
        and foldable.foldMiddleAnimTime ~= nil
    if attacher == nil then
        if specOf(obj, "spec_pickup") then
            return "pickup"
        end
        if hasMiddle then
            return "middle"
        end
        return nil
    end
    local control = specOf(obj, "spec_attacherJointControl")
    if control and control.heightController ~= nil and control.jointDesc ~= nil then
        return "control"
    end
    local input = engine:value(obj, "getActiveInputAttacherJoint")
    if type(input) == "table" and input.needsLowering == false then
        return nil
    end
    if specOf(obj, "spec_pickup") or hasMiddle then
        return "all"
    end
    if
        type(input) == "table"
        and input.allowsLowering ~= false
        and type(jointDesc) == "table"
        and jointDesc.allowsLowering == true
    then
        return "all"
    end
    return nil
end

-- control.md: Attachable:getAllowsLowering / getIsLowered; AttacherJointControl lowering
local function isLowered(engine, obj, route)
    if route == "control" then
        local up = engine:value(obj, "getControlAttacherJointDirection")
        if type(up) == "boolean" then
            return not up
        end
        return nil
    end
    local lowered = engine:value(obj, "getIsLowered")
    if type(lowered) == "boolean" then
        return lowered
    end
    return nil
end

-- control.md: Foldable state
local function foldFacts(engine, obj)
    local spec = specOf(obj, "spec_foldable")
    if spec == nil or spec.hasFoldingParts ~= true then
        return false, nil, nil
    end
    local unfolded = engine:value(obj, "getIsUnfolded")
    if type(unfolded) ~= "boolean" then
        unfolded = nil
    end
    local folding = nil
    if type(spec.foldMoveDirection) == "number" then
        folding = math.abs(spec.foldMoveDirection) > 0.1
    end
    return true, unfolded, folding
end

-- control.md: Trailer tipping. The tip state constants are compared by name, never by value.
local function tipFacts(engine, obj)
    local trailer = Trailer
    if
        specOf(obj, "spec_trailer") == nil
        or type(trailer) ~= "table"
        or trailer.TIPSTATE_CLOSED == nil
        or not engine:has(obj, "getTipState")
    then
        return false, nil
    end
    local state = engine:value(obj, "getTipState")
    if state == nil then
        return true, nil
    end
    return true, state == trailer.TIPSTATE_OPENING or state == trailer.TIPSTATE_OPEN
end

-- control.md: Pipe state and Pipe.actionEventTogglePipe
local function pipeFacts(obj)
    local spec = specOf(obj, "spec_pipe")
    if spec == nil or type(spec.numStates) ~= "number" or spec.numStates < 2 then
        return false, nil
    end
    if type(spec.targetState) ~= "number" then
        return true, nil
    end
    return true, spec.targetState > 1
end

-- control.md: Cover state and Cover.actionEventToggleCover
local function coverFacts(obj)
    local spec = specOf(obj, "spec_cover")
    if spec == nil or spec.hasCovers ~= true then
        return false, nil
    end
    if type(spec.state) ~= "number" then
        return true, nil
    end
    return true, spec.state > 0
end

-- control.md: Working speed limit
local function workKph(engine, obj)
    local kph = engine:value(obj, "getRawSpeedLimit")
    if type(kph) == "number" and kph > 0 and kph < math.huge then
        return kph
    end
    return nil
end

-- One entry per tool: the neutral `info` the snapshot carries, plus what the ports need.
local function entryFor(engine, obj)
    local attacher, jointDesc = attacherJoint(engine, obj)
    local route = lowerRoute(engine, obj, attacher, jointDesc)
    local canFold, unfolded, folding = foldFacts(engine, obj)
    local canTip, tipping = tipFacts(engine, obj)
    local hasPipe, pipeOut = pipeFacts(obj)
    local hasCover, coverOpen = coverFacts(obj)
    local canPower = specOf(obj, "spec_turnOnVehicle") ~= nil
        and engine:value(obj, "getCanToggleTurnedOn") == true
    local on = nil
    if canPower then
        on = engine:value(obj, "getIsTurnedOn")
        if type(on) ~= "boolean" then
            on = nil
        end
    end
    local lowered = nil
    if route ~= nil then
        lowered = isLowered(engine, obj, route)
    end
    local info = {
        id = engine:vehicleId(obj),
        name = engine:vehicleName(obj),
        selected = false,
        kind = kindOf(engine, obj, jointDesc),
        canLower = route ~= nil,
        lowered = lowered,
        canFold = canFold,
        unfolded = unfolded,
        folding = folding,
        canPower = canPower,
        on = on,
        canTip = canTip,
        tipping = tipping,
        hasPipe = hasPipe,
        pipeOut = pipeOut,
        hasCover = hasCover,
        coverOpen = coverOpen,
        workKph = workKph(engine, obj),
    }
    return { object = obj, attacher = attacher, route = route, info = info }
end

local CAPABILITIES = { "canLower", "canFold", "canPower", "canTip", "hasPipe", "hasCover" }

-- Every tool of the vehicle. The driven vehicle is listed first when it has tool functions of
-- its own (a combine's pipe, a self-propelled sprayer's fold): control.md "Root vehicle as a tool".
local function scan(engine, vehicle)
    local entries = {}
    local root = entryFor(engine, vehicle)
    for index = 1, #CAPABILITIES do
        if root.info[CAPABILITIES[index]] then
            entries[1] = root
            break
        end
    end
    local objects = {}
    addAttached(engine, vehicle, objects)
    for index = 1, #objects do
        entries[#entries + 1] = entryFor(engine, objects[index])
    end
    -- control.md: Vehicle selection. Like the game's own lower key, a lone tool counts as
    -- selected when the selection rests on a vehicle that is not a tool.
    local selectedObject = engine:value(vehicle, "getSelectedVehicle")
    local selected = nil
    for index = 1, #entries do
        if entries[index].object == selectedObject then
            selected = entries[index]
        end
    end
    if selected == nil and #entries == 1 then
        selected = entries[1]
    end
    if selected ~= nil then
        selected.info.selected = true
    end
    return entries, selected
end

-- control.md: Attach target in range (attachableInfo)
local function attachableInfo(vehicle)
    local spec = specOf(vehicle, "spec_attacherJoints")
    if spec == nil or type(spec.attachableInfo) ~= "table" then
        return nil
    end
    return spec.attachableInfo
end

-- G. Tool axes: the moving tools the game would give an axis input to right now, in vehicle
-- order (control.md: Cylindered moving tools; Easy arm control setting).
local function axisTools(engine, vehicle)
    local objects = { vehicle }
    addAttached(engine, vehicle, objects)
    local settings = GameSettings
    local easyArm = false
    if type(settings) == "table" and type(settings.SETTING) == "table" then
        easyArm = engine:value(g_gameSettings, "getValue", settings.SETTING.EASY_ARM_CONTROL)
            == true
    end
    local list = {}
    for _, obj in ipairs(objects) do
        local spec = specOf(obj, "spec_cylindered")
        if spec ~= nil and type(spec.movingTools) == "table" then
            for index, tool in ipairs(spec.movingTools) do
                local inGroup = tool.controlGroupIndex == 0
                    or tool.controlGroupIndex == spec.currentControlGroupIndex
                local controllable = (easyArm and tool.easyArmControlActive == true)
                    or (not easyArm and tool.isEasyControlTarget ~= true)
                if
                    tool.axisActionIndex ~= nil
                    and inGroup
                    and controllable
                    and engine:value(obj, "getIsMovingToolActive", tool) == true
                then
                    list[#list + 1] = { object = obj, index = index, axis = tool.axis }
                end
            end
        end
    end
    return list
end

function ToolAdapter.describe(engine, vehicle)
    if type(vehicle) ~= "table" then
        return { tools = {}, attachTarget = nil, hasToolAxes = false }
    end
    local entries = scan(engine, vehicle)
    local tools = {}
    for index = 1, #entries do
        tools[index] = entries[index].info
    end
    local attachTarget = nil
    local info = attachableInfo(vehicle)
    if info ~= nil and type(info.attachable) == "table" then
        attachTarget = { name = engine:vehicleName(info.attachable) }
    end
    return {
        tools = tools,
        attachTarget = attachTarget,
        hasToolAxes = #axisTools(engine, vehicle) > 0,
    }
end

-- Same contract as `eachTarget` in spec/support/fake_ports.lua.
local function eachTarget(engine, target, capability, fn)
    local vehicle = engine:controlledVehicle()
    if vehicle == nil then
        return false, "no_vehicle"
    end
    local entries, selected = scan(engine, vehicle)
    if #entries == 0 then
        return false, "no_tool"
    end
    local hit = false
    for index = 1, #entries do
        local entry = entries[index]
        local wanted = (target == "all")
            or (target == nil and entry == selected)
            or (target ~= nil and entry.info.id == target)
        if wanted and entry.info[capability] then
            hit = true
            local ok, reason = fn(entry, entry == selected)
            if not ok then
                return false, reason
            end
        end
    end
    if not hit then
        return false, "not_supported"
    end
    return true
end

-- The selected tool when it can, else the first tool that can.
local function firstCapable(engine, capability, fn)
    local vehicle = engine:controlledVehicle()
    if vehicle == nil then
        return false, "no_vehicle"
    end
    local entries, selected = scan(engine, vehicle)
    if #entries == 0 then
        return false, "no_tool"
    end
    if selected ~= nil and selected.info[capability] then
        return fn(selected)
    end
    for index = 1, #entries do
        if entries[index].info[capability] then
            return fn(entries[index])
        end
    end
    return false, "not_supported"
end

local function setLowered(engine, entry, isSelected, want)
    local obj = entry.object
    local route = entry.route
    if isLowered(engine, obj, route) == want then
        return true
    end
    local ok, reason
    if route == "control" then
        -- control.md: AttacherJointControl lowering (a toggle, so only called when it differs)
        ok, reason =
            staticCall(AttacherJointControl, "actionEventAttacherJointControlSetPoint", obj)
    elseif route == "pickup" then
        -- control.md: Pickup:setPickupState
        if engine:value(obj, "getCanChangePickupState", obj.spec_pickup, want) == false then
            return false, "blocked"
        end
        ok, reason = engine:call(obj, "setPickupState", want)
    elseif route == "middle" then
        -- control.md: Foldable:setFoldMiddleState
        ok, reason = engine:call(obj, "setFoldMiddleState", want)
    else
        -- control.md: Attachable:setLoweredAll (needs the attacher joint index, else a no-op)
        -- A pickup or fold-middle tool lowers through its own route even when the joint
        -- refuses; for every other tool the game's refusal is final.
        local ownRoute = specOf(obj, "spec_pickup") ~= nil
            or engine:value(obj, "getIsFoldMiddleAllowed") == true
        if not ownRoute and engine:value(obj, "getAllowsLowering") == false then
            return false, "blocked"
        end
        local jointIndex = engine:value(entry.attacher, "getAttacherJointIndexFromObject", obj)
        ok, reason = engine:call(obj, "setLoweredAll", want, jointIndex)
    end
    if not ok then
        return false, reason
    end
    if isLowered(engine, obj, route) == want then
        return true
    end
    -- control.md: LOWER_IMPLEMENT action fallback. The game registers the lower key on the
    -- selected implement, so the action reaches this tool only when it is the selected one.
    if route == "all" and isSelected then
        local raised = engine:raiseAction("LOWER_IMPLEMENT")
        if raised then
            return true
        end
    end
    return false, "blocked"
end

-- Where the fold will come to rest: the committed direction while moving, else the state.
local function headedForWork(engine, obj, spec)
    if type(spec.foldMoveDirection) == "number" and math.abs(spec.foldMoveDirection) > 0.1 then
        return (spec.foldMoveDirection > 0) == (spec.turnOnFoldDirection > 0)
    end
    return engine:value(obj, "getIsUnfolded") == true
end

local function setUnfolded(engine, entry, want)
    local obj = entry.object
    local spec = obj.spec_foldable
    if type(spec.turnOnFoldDirection) ~= "number" or spec.turnOnFoldDirection == 0 then
        return false, "not_supported"
    end
    if headedForWork(engine, obj, spec) == want then
        return true
    end
    -- control.md: Foldable state. The working direction is turnOnFoldDirection, which
    -- the vehicle file may invert.
    local direction = spec.turnOnFoldDirection
    if not want then
        direction = -direction
    end
    local ok, allowed = engine:call(obj, "getIsFoldAllowed", direction, false)
    if not ok then
        return false, allowed
    end
    if allowed ~= true then
        return false, "blocked"
    end
    -- control.md: Foldable:setFoldState. Like the game's fold key: unfolding stops at the middle
    -- position where there is one; folding also lifts the hitch of a fold-middle tool.
    local okSet, reason = engine:call(obj, "setFoldState", direction, want)
    if not okSet then
        return false, reason
    end
    if not want and entry.attacher ~= nil and engine:value(obj, "getIsFoldMiddleAllowed") then
        local jointIndex = engine:value(entry.attacher, "getAttacherJointIndexFromObject", obj)
        if
            jointIndex ~= nil
            and engine:value(entry.attacher, "getJointMoveDown", jointIndex) == true
        then
            engine:call(entry.attacher, "setJointMoveDown", jointIndex, false)
        end
    end
    if headedForWork(engine, obj, spec) == want then
        return true
    end
    return false, "blocked"
end

-- control.md: Sprayer empty check
local function isEmpty(engine, obj)
    local sprayer = specOf(obj, "spec_sprayer")
    if sprayer == nil or sprayer.needsToBeFilledToTurnOn ~= true then
        return false
    end
    local fillUnit = engine:value(obj, "getSprayerFillUnitIndex")
    local level = engine:value(obj, "getFillUnitFillLevel", fillUnit)
    return type(level) == "number" and level <= 0
end

local function setOn(engine, entry, want)
    local obj = entry.object
    if engine:value(obj, "getIsTurnedOn") == want then
        return true
    end
    -- control.md: TurnOnVehicle turn on rules
    if want and engine:value(obj, "getCanBeTurnedOn") ~= true then
        if engine:value(obj, "getIsPowered") == false then
            return false, "engine_off"
        end
        if isEmpty(engine, obj) then
            return false, "empty"
        end
        return false, "blocked"
    end
    local ok, reason = engine:call(obj, "setIsTurnedOn", want)
    if not ok then
        return false, reason
    end
    if engine:value(obj, "getIsTurnedOn") == want then
        return true
    end
    return false, "blocked"
end

-- Run a toggle and confirm that `probe` reads differently afterwards.
local function toggled(probe, run)
    local before = probe()
    local ok, reason = run()
    if not ok then
        return false, reason
    end
    if probe() == before then
        return false, "blocked"
    end
    return true
end

function ToolAdapter.new(engine)
    local tool = {}

    function tool.setLowered(target, lowered)
        return eachTarget(engine, target, "canLower", function(entry, isSelected)
            return setLowered(engine, entry, isSelected, lowered == true)
        end)
    end

    function tool.setUnfolded(target, unfolded)
        return eachTarget(engine, target, "canFold", function(entry)
            return setUnfolded(engine, entry, unfolded == true)
        end)
    end

    function tool.setOn(target, on)
        return eachTarget(engine, target, "canPower", function(entry)
            return setOn(engine, entry, on == true)
        end)
    end

    function tool.attachNearest()
        local vehicle = engine:controlledVehicle()
        if vehicle == nil then
            return false, "no_vehicle"
        end
        local info = attachableInfo(vehicle)
        if info == nil or vehicle.isServer == false then
            return false, "not_supported"
        end
        if type(info.attachable) ~= "table" then
            return false, "nothing_in_range"
        end
        -- control.md: Attach the implement in range. Not actionEventAttach, which detaches
        -- the selected tool when nothing is in range.
        local farmId = engine:value(vehicle, "getActiveFarm")
        local ok, allowed =
            engine:call(info.attachable, "isAttachAllowed", farmId, info.attacherVehicle)
        if not ok then
            return false, allowed
        end
        if allowed ~= true then
            return false, "blocked"
        end
        local okAttach, attached = engine:call(vehicle, "attachImplementFromInfo", info)
        if not okAttach then
            return false, attached
        end
        if attached ~= true then
            return false, "blocked"
        end
        return true
    end

    function tool.detachSelected()
        local vehicle = engine:controlledVehicle()
        if vehicle == nil then
            return false, "no_vehicle"
        end
        local _, selected = scan(engine, vehicle)
        if selected == nil then
            return false, "no_tool"
        end
        if selected.attacher == nil then
            return false, "not_supported"
        end
        -- control.md: Detach the selected implement
        local ok, allowed = engine:call(selected.object, "isDetachAllowed")
        if not ok then
            return false, allowed
        end
        if allowed ~= true then
            return false, "blocked"
        end
        local okDetach, reason = engine:call(selected.object, "startDetachProcess")
        if not okDetach then
            return false, reason
        end
        return true
    end

    function tool.selectNext()
        local vehicle = engine:controlledVehicle()
        if vehicle == nil then
            return false, "no_vehicle"
        end
        local entries = scan(engine, vehicle)
        if #entries == 0 then
            return false, "no_tool"
        end
        -- control.md: Vehicle.actionEventToggleSelection (the SWITCH_IMPLEMENT key)
        return staticCall(Vehicle, "actionEventToggleSelection", vehicle)
    end

    function tool.toggleTip()
        return firstCapable(engine, "canTip", function(entry)
            local obj = entry.object
            return toggled(function()
                return engine:value(obj, "getTipState")
            end, function()
                -- control.md: Trailer tipping
                local state = engine:value(obj, "getTipState")
                if state == Trailer.TIPSTATE_CLOSED or state == Trailer.TIPSTATE_CLOSING then
                    return engine:call(obj, "startTipping", nil, false)
                end
                return engine:call(obj, "stopTipping")
            end)
        end)
    end

    function tool.togglePipe()
        return firstCapable(engine, "hasPipe", function(entry)
            local obj = entry.object
            return toggled(function()
                return obj.spec_pipe.targetState
            end, function()
                -- control.md: Pipe.actionEventTogglePipe
                return staticCall(Pipe, "actionEventTogglePipe", obj)
            end)
        end)
    end

    function tool.toggleCover()
        return firstCapable(engine, "hasCover", function(entry)
            local obj = entry.object
            return toggled(function()
                return obj.spec_cover.state
            end, function()
                -- control.md: Cover.actionEventToggleCover
                return staticCall(Cover, "actionEventToggleCover", obj)
            end)
        end)
    end

    local vehicle = {}

    function vehicle.toolAxisPairs()
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return 0
        end
        return math.floor((#axisTools(engine, controlled) + 1) / 2)
    end

    -- Pair n drives moving tools 2n-1 (mouse y) and 2n (mouse x); every other tool gets 0, so
    -- (0, 0) or a change of pair stops everything. G. Tool axes: Cylindered.actionEventInput.
    function vehicle.setToolAxes(x, y, pairIndex)
        local controlled = engine:controlledVehicle()
        if controlled == nil then
            return false, "no_vehicle"
        end
        local list = axisTools(engine, controlled)
        if #list == 0 then
            return false, "not_supported"
        end
        local failure = nil
        for index = 1, #list do
            local entry = list[index]
            local value = 0
            if math.floor((index + 1) / 2) == pairIndex then
                if index % 2 == 1 then
                    value = y
                else
                    value = x
                end
            end
            if type(value) ~= "number" then
                value = 0
            end
            value = math.max(-1, math.min(1, value))
            local ok, reason = staticCall(
                Cylindered,
                "actionEventInput",
                entry.object,
                entry.axis,
                value,
                entry.index,
                true,
                false
            )
            if not ok and failure == nil then
                failure = reason
            end
        end
        if failure ~= nil then
            return false, failure
        end
        return true
    end

    return { tool = tool, vehicle = vehicle }, nil
end

Taca.ToolAdapter = ToolAdapter
