-- Port group `ai` (BRD-2, BRD-3, BRD-9; spikes S6, S8): the farm's running AI workers, why one
-- stopped, and stopping one the way the game's own dismiss does.
-- Ledger: docs/engine/state.md section A.
--
-- Stops arrive as game messages when the game publishes them (S6). When the stop message type
-- is missing, `lifecycle.update` polls the job list about once a second instead and reports a
-- job that disappeared as stopped for an unknown reason (the PRD fallback for S6).

local AiAdapter = {}

AiAdapter.POLL_MS = 1000

-- S6: every AI message class the game registers, by its registry name (state.md: "AIMessage
-- classes (full list) and registry names"), mapped to the board's reason class (ARCHITECTURE
-- §10). A class missing here, or a mod's own class, reads as "unknown".
AiAdapter.REASONS = {
    ERROR_BLOCKED_BY_OBJECT = "blocked",
    ERROR_COULD_NOT_PREPARE = "unknown",
    ERROR_FIELD_NOT_OWNED = "unknown",
    ERROR_FIELD_NOT_READY = "field_not_ready",
    ERROR_GRAINTANK_IS_FULL = "tank_full",
    ERROR_IMPLEMENT_WRONG_WAY = "unknown",
    ERROR_LOADING_STATION_DELETED = "unknown",
    ERROR_NO_FIELD_FOUND = "unknown",
    ERROR_NO_PALLETS_LOADED = "unknown",
    ERROR_NO_VALID_FILLTYPE_LOADED = "out_of_fill",
    ERROR_NO_VINE_FOUND = "unknown",
    ERROR_NOT_REACHABLE = "blocked",
    ERROR_OUT_OF_FILL = "out_of_fill",
    ERROR_OUT_OF_FUEL = "out_of_fuel",
    ERROR_OUT_OF_MONEY = "out_of_money",
    ERROR_PALLETS_FULL = "unknown",
    ERROR_THRESHING_NOT_ALLOWED = "field_not_ready",
    ERROR_UNKNOWN = "unknown",
    ERROR_UNLOADING_STATION_DELETED = "unknown",
    ERROR_UNLOADINGSTATION_FULL = "unknown",
    ERROR_WRONG_SEASON = "field_not_ready",
    ERROR_VEHICLE_BROKEN = "vehicle_broken",
    ERROR_VEHICLE_DELETED = "unknown",
    ERROR_VINEYARD_NOT_SUPPORTED = "unknown",
    SUCCESS_FINISHED_JOB = "finished",
    SUCCESS_SILO_EMPTY = "finished",
    SUCCESS_STOPPED_BY_USER = "stopped_by_user",
}

-- state.md: AIJobType and aiJobTypeManager (the five base job types, by registry name)
AiAdapter.KINDS = {
    FIELDWORK = "fieldwork",
    GOTO = "goto",
    DELIVER = "deliver",
    LOAD_AND_DELIVER = "deliver",
    CONVEYOR = "conveyor",
}

local function aiSystem()
    return g_currentMission ~= nil and g_currentMission.aiSystem or nil
end

-- state.md: Job object fields (jobTypeIndex) against AIJobType
local function kindOf(job)
    if AIJobType ~= nil then
        for name, kind in pairs(AiAdapter.KINDS) do
            if AIJobType[name] ~= nil and AIJobType[name] == job.jobTypeIndex then
                return kind
            end
        end
    end
    return "other"
end

-- state.md: Identify the class of an aiMessage (the registry route: getMessageIndex, then the
-- record's name)
local function reasonOf(engine, aiMessage)
    if aiMessage == nil then
        return "unknown"
    end
    local manager = g_currentMission ~= nil and g_currentMission.aiMessageManager or nil
    local index = engine:value(manager, "getMessageIndex", aiMessage)
    if index == nil or type(manager.messages) ~= "table" then
        return "unknown"
    end
    local entry = manager.messages[index]
    if type(entry) ~= "table" then
        return "unknown"
    end
    return AiAdapter.REASONS[entry.name] or "unknown"
end

-- state.md: job.vehicleParameter:getVehicle
local function jobVehicle(engine, job)
    local vehicle = engine:value(job.vehicleParameter, "getVehicle")
    if type(vehicle) == "table" then
        return vehicle
    end
    return nil
end

-- state.md: AIJob:getTarget (FieldWork only here); Farmland lookups by position; Farmland to
-- field link
local function fieldOf(engine, job)
    local ok, x, z = engine:call(job, "getTarget")
    if not ok or type(x) ~= "number" or type(z) ~= "number" then
        return nil
    end
    local farmland = engine:value(g_farmlandManager, "getFarmlandAtWorldPosition", x, z)
    if type(farmland) ~= "table" then
        return nil
    end
    return engine:value(farmland.field, "getId")
end

-- state.md: Job object fields, AIJob:getHelperName
local function card(engine, job)
    local vehicle = jobVehicle(engine, job)
    local kind = kindOf(job)
    local fieldId = nil
    if kind == "fieldwork" then
        fieldId = fieldOf(engine, job)
    end
    return {
        jobId = job.jobId,
        vehicleId = engine:vehicleId(vehicle),
        vehicleName = engine:vehicleName(vehicle),
        kind = kind,
        fieldId = fieldId,
        fieldName = fieldId ~= nil and tostring(fieldId) or nil,
        helperName = engine:value(job, "getHelperName"),
    }
end

local function ofFarm(job, farmId)
    return type(job) == "table"
        and job.jobId ~= nil
        and farmId ~= nil
        and job.startedFarmId == farmId
end

function AiAdapter.new(engine)
    local ai = {}
    local state = {
        listener = nil,
        route = nil, -- "events" or "poll" once wired
        cards = {}, -- jobId -> last card seen, to name a vehicle the stop can no longer resolve
        polled = nil, -- jobId -> card at the last poll
        elapsedMs = 0,
    }

    local function remember(entry)
        state.cards[entry.jobId] = entry
        return entry
    end

    local function notify(name, payload)
        local listener = state.listener
        if listener ~= nil and type(listener[name]) == "function" then
            Taca.Safe.call("ai." .. name, listener[name], payload)
        end
    end

    -- state.md: AISystem:getActiveJobs (a stopped job lingers one frame: filter isRunning)
    function ai.activeJobs()
        local cards = {}
        local farmId = engine:farmId()
        local jobs = engine:value(aiSystem(), "getActiveJobs")
        if farmId == nil or type(jobs) ~= "table" then
            return cards
        end
        for _, job in ipairs(jobs) do
            if ofFarm(job, farmId) and job.isRunning == true then
                local ok, entry = Taca.Safe.call("ai.card", card, engine, job)
                if ok then
                    cards[#cards + 1] = Taca.Util.copy(remember(entry))
                end
            end
        end
        return cards
    end

    -- state.md: MessageType.AI_JOB_STARTED, callback (job, startFarmId)
    local function onStarted(job)
        if not ofFarm(job, engine:farmId()) then
            return
        end
        local entry = remember(card(engine, job))
        notify("started", Taca.Util.copy(entry))
    end

    local function stopInfo(jobId, vehicle, reasonClass)
        local known = state.cards[jobId] or {}
        state.cards[jobId] = nil
        local info = {
            jobId = jobId,
            vehicleId = known.vehicleId,
            vehicleName = known.vehicleName or "",
            reasonClass = reasonClass,
        }
        if vehicle ~= nil then
            info.vehicleId = engine:vehicleId(vehicle) or info.vehicleId
            info.vehicleName = engine:vehicleName(vehicle)
        end
        return info
    end

    -- state.md: MessageType.AI_JOB_STOPPED, callback (job, aiMessage)
    local function onStopped(job, aiMessage)
        if not ofFarm(job, engine:farmId()) then
            return
        end
        local reasonClass = reasonOf(engine, aiMessage)
        notify("stopped", stopInfo(job.jobId, jobVehicle(engine, job), reasonClass))
    end

    local function snapshot()
        local byId = {}
        for _, entry in ipairs(ai.activeJobs()) do
            byId[entry.jobId] = entry
        end
        return byId
    end

    -- The S6 fallback: what changed since the last poll.
    local function poll()
        local previous = state.polled or {}
        local current = snapshot()
        state.polled = current
        for _, jobId in ipairs(Taca.Util.sortedKeys(previous)) do
            if current[jobId] == nil then
                state.cards[jobId] = previous[jobId]
                notify("stopped", stopInfo(jobId, nil, "unknown"))
            end
        end
        for _, jobId in ipairs(Taca.Util.sortedKeys(current)) do
            if previous[jobId] == nil then
                notify("started", Taca.Util.copy(current[jobId]))
            end
        end
    end

    -- state.md: g_messageCenter:subscribe (through engine:subscribe, removed on unload)
    local function wire()
        local types = MessageType
        local stopped = types ~= nil and types.AI_JOB_STOPPED or nil
        if stopped ~= nil and engine:subscribe(stopped, onStopped) then
            state.route = "events"
            if types.AI_JOB_STARTED ~= nil then
                engine:subscribe(types.AI_JOB_STARTED, onStarted)
            end
            Taca.Log.info("ai: worker stops come from the game's AI_JOB_STOPPED message")
        else
            state.route = "poll"
            state.polled = snapshot()
            state.elapsedMs = 0
            Taca.Log.info("ai: no AI_JOB_STOPPED message, polling the job list every second")
        end
    end

    function ai.subscribe(listener)
        state.listener = listener
        if state.route == nil then
            wire()
        end
        return true
    end

    -- The message centre subscription stays until unload (engine:unsubscribeAll); without a
    -- listener its events are dropped here.
    function ai.unsubscribe()
        state.listener = nil
        return true
    end

    -- state.md: AISystem:getJobById, AIMessageSuccessStoppedByUser.new, AISystem:stopJob. The
    -- same message the game's own hire toggle sends, so the stop reads "stopped by user".
    function ai.stopJob(jobId)
        local system = aiSystem()
        local job = engine:value(system, "getJobById", jobId)
        if not ofFarm(job, engine:farmId()) or job.isRunning ~= true then
            return false, "no_job"
        end
        local message = nil
        local class = AIMessageSuccessStoppedByUser
        if class ~= nil then
            local ok, created = Taca.Safe.call("ai.stopMessage", class.new)
            if ok then
                message = created
            end
        end
        local ok, reason = engine:call(system, "stopJob", job, message)
        if not ok then
            return false, reason
        end
        return true
    end

    -- BRD-10 ships only if spike S8 passes. The ledger has no evidence that a FieldWork job
    -- sent to a distant field point works that field (state.md: "Send a vehicle to a field
    -- point, then work" is PARTIAL), so remote start stays off.
    function ai.canSendToField()
        return false
    end

    function ai.sendToField()
        return false, "not_supported"
    end

    local lifecycle = {
        update = function(dtMs)
            if state.route ~= "poll" or state.listener == nil then
                return
            end
            state.elapsedMs = state.elapsedMs + (dtMs or 0)
            if state.elapsedMs >= AiAdapter.POLL_MS then
                state.elapsedMs = 0
                poll()
            end
        end,
        stop = function()
            state.listener = nil
            state.route = nil
            state.polled = nil
            state.cards = {}
            state.elapsedMs = 0
        end,
    }

    return { ai = ai }, lifecycle
end

Taca.AiAdapter = AiAdapter
