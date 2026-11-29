-- The game's own driving help on the controlled vehicle: the hired worker, the steering assist
-- (GPS) and its guide lines. Port group `assist` (docs/ARCHITECTURE.md §5), plus `describe`
-- for the assist part of the vehicle snapshot.
--
-- Starting a worker makes the game charge its normal helper wages (state.md: AIJob:updateCost).
-- That is the game's own hired-worker feature, run only by an explicit player command; this
-- file makes no other call that touches money.

local AssistAdapter = {}

-- state.md: vehicle:getAIModeSelection and setAIModeSelection; control.md: TOGGLE_AI. The
-- game's worker key starts a worker only in the WORKER mode; in the steering assist mode the
-- same key toggles the assist.
local function workerMode(engine, vehicle)
    local selection = AIModeSelection
    if type(selection) ~= "table" or type(selection.MODE) ~= "table" then
        return nil
    end
    local mode = engine:value(vehicle, "getAIModeSelection")
    if mode == nil or selection.MODE.WORKER == nil then
        return nil
    end
    return mode == selection.MODE.WORKER
end

-- control.md: Steering assist guide lines setting
local function linesShown(engine)
    if type(GameSettings) ~= "table" or type(GameSettings.SETTING) ~= "table" then
        return nil
    end
    local key = GameSettings.SETTING.STEERING_ASSIST_LINES
    if key == nil then
        return nil
    end
    local shown = engine:value(g_gameSettings, "getValue", key)
    if shown == nil then
        return nil
    end
    return shown == true
end

-- The assist part of `state.vehicle`. A fact that cannot be read is nil.
function AssistAdapter.describe(engine, vehicle)
    local facts = {}
    -- state.md: vehicle:getIsAIActive
    local active = engine:value(vehicle, "getIsAIActive")
    if active ~= nil then
        facts.workerActive = active == true
    end
    -- state.md: vehicle:getCanStartAIVehicle
    local canStart = engine:value(vehicle, "getCanStartAIVehicle")
    local mode = workerMode(engine, vehicle)
    if facts.workerActive == true then
        facts.canStartWorker = false
    elseif canStart ~= nil and mode ~= nil then
        facts.canStartWorker = canStart == true and mode
    end
    local spec = type(vehicle) == "table" and vehicle.spec_aiAutomaticSteering or nil
    if spec == nil then
        facts.assistAvailable = false
        facts.assistActive = false
    else
        -- control.md: AIAutomaticSteering:getIsAIAutomaticSteeringAllowed
        local allowed = engine:value(vehicle, "getIsAIAutomaticSteeringAllowed")
        if allowed ~= nil then
            facts.assistAvailable = allowed == true
        end
        -- control.md: AIAutomaticSteering:setAIAutomaticSteeringEnabled (spec.steeringEnabled)
        facts.assistActive = spec.steeringEnabled == true
    end
    facts.assistLines = linesShown(engine)
    return facts
end

function AssistAdapter.new(engine)
    local assist = {}

    -- control.md: TOGGLE_AI. A tap (press then release) runs the game's own toggle, which
    -- checks the hire permission and then starts or stops the worker (AIJobVehicle:toggleAIVehicle).
    function assist.setWorker(on)
        local vehicle = engine:controlledVehicle()
        if vehicle == nil then
            return false, "no_vehicle"
        end
        local ok, active = engine:call(vehicle, "getIsAIActive")
        if not ok then
            return false, active
        end
        if on and active then
            return false, "already"
        end
        if not on and not active then
            return false, "no_worker"
        end
        local mode = workerMode(engine, vehicle)
        if mode == nil then
            return false, "not_supported"
        end
        if on then
            local canOk, canStart = engine:call(vehicle, "getCanStartAIVehicle")
            if not canOk then
                return false, canStart
            end
            -- control.md: AIJobVehicle:getHasStartableAIJob (PARTIAL: guarded). Without a
            -- startable job the game's key opens the menu instead, so Taca does not press it.
            local jobOk, hasJob = engine:call(vehicle, "getHasStartableAIJob")
            if not jobOk then
                return false, hasJob
            end
            if not canStart or not mode or not hasJob then
                return false, "not_ready"
            end
        elseif not mode then
            -- A running worker keeps the WORKER mode, so this only guards against pressing the
            -- key that would toggle the assist instead
            -- (state.md: vehicle:getAIModeSelection and setAIModeSelection).
            return false, "not_supported"
        end
        return engine:raiseAction("TOGGLE_AI", true)
    end

    -- control.md: AIAutomaticSteering:setAIAutomaticSteeringEnabled
    function assist.setSteer(on)
        local vehicle = engine:controlledVehicle()
        if vehicle == nil then
            return false, "no_vehicle"
        end
        if vehicle.spec_aiAutomaticSteering == nil then
            return false, "assist_unavailable"
        end
        if on then
            -- control.md: AIAutomaticSteering:getIsAIAutomaticSteeringAllowed
            local ok, allowed = engine:call(vehicle, "getIsAIAutomaticSteeringAllowed")
            if not ok then
                return false, allowed
            end
            if not allowed then
                return false, "assist_unavailable"
            end
        end
        local ok, reason = engine:call(vehicle, "setAIAutomaticSteeringEnabled", on == true)
        if not ok then
            return false, reason
        end
        return true
    end

    -- control.md: Steering assist guide lines setting (TOGGLE_AI_STEERING_LINES)
    function assist.toggleLines()
        local vehicle = engine:controlledVehicle()
        if vehicle == nil then
            return false, "no_vehicle"
        end
        if vehicle.spec_aiAutomaticSteering == nil then
            return false, "assist_unavailable"
        end
        return engine:raiseAction("TOGGLE_AI_STEERING_LINES")
    end

    return { assist = assist }, nil
end

Taca.AssistAdapter = AssistAdapter
