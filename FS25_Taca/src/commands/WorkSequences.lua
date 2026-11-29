-- "Start work" and "Stop work" (ACT-7, CMD-5): one press runs the steps the attached tools
-- need, each through the registry, each with a wait and a timeout, and the first failure
-- names its step.

local WorkSequences = {}

WorkSequences.FALLBACK_WORK_KPH = 10

local FOLD_TIMEOUT_MS = 30000
local LOWER_TIMEOUT_MS = 15000
local POWER_TIMEOUT_MS = 8000

local function capable(state, capability)
    return Taca.StateBuilder.tools(state, capability)
end

-- True when every tool with `capability` has `field == value` and none is mid-fold.
local function allSettled(state, capability, field, value)
    for _, tool in ipairs(capable(state, capability)) do
        if (tool[field] == true) ~= value or tool.folding then
            return false
        end
    end
    return true
end

-- Skip a tool step when no tool can do it, or every capable tool is already there.
local function notNeeded(capability, field, value)
    return function(state)
        return #capable(state, capability) == 0 or allSettled(state, capability, field, value)
    end
end

local function settled(capability, field, value)
    return function(state)
        return allSettled(state, capability, field, value)
    end
end

local function toolStep(command, capability, field, value, timeoutMs, label)
    return {
        command = command,
        args = { on = value, all = true },
        skipIf = notNeeded(capability, field, value),
        waitFor = settled(capability, field, value),
        timeoutMs = timeoutMs,
        label = label,
    }
end

-- The slowest tool sets the pace: the lowest work speed of the attached tools.
function WorkSequences.workKph(state)
    local lowest = nil
    for _, tool in ipairs(capable(state)) do
        if type(tool.workKph) == "number" and tool.workKph > 0 then
            lowest = math.min(lowest or tool.workKph, tool.workKph)
        end
    end
    return lowest or WorkSequences.FALLBACK_WORK_KPH
end

function WorkSequences.startSteps(state)
    return {
        toolStep("tool.fold", "canFold", "unfolded", true, FOLD_TIMEOUT_MS, "seq.step.unfold"),
        toolStep("tool.lower", "canLower", "lowered", true, LOWER_TIMEOUT_MS, "seq.step.lower"),
        toolStep("tool.power", "canPower", "on", true, POWER_TIMEOUT_MS, "seq.step.power"),
        {
            command = "vehicle.speed.set",
            args = { kph = WorkSequences.workKph(state), direction = 1 },
            label = "seq.step.speed",
        },
        {
            command = "assist.steer",
            args = { on = true },
            skipIf = function(now)
                return not now.vehicle.assistAvailable or now.vehicle.assistActive
            end,
            label = "seq.step.assist",
        },
    }
end

function WorkSequences.stopSteps()
    return {
        {
            command = "assist.steer",
            args = { on = false },
            skipIf = function(now)
                return not now.vehicle.assistActive
            end,
            label = "seq.step.assistoff",
        },
        { command = "vehicle.stop", label = "seq.step.stop" },
        toolStep("tool.power", "canPower", "on", false, POWER_TIMEOUT_MS, "seq.step.poweroff"),
        toolStep("tool.lower", "canLower", "lowered", false, LOWER_TIMEOUT_MS, "seq.step.raise"),
        toolStep("tool.fold", "canFold", "unfolded", false, FOLD_TIMEOUT_MS, "seq.step.fold"),
    }
end

function WorkSequences.register(reg, services)
    local sequencer = services.sequencer
    sequencer:define("work.start", WorkSequences.startSteps)
    sequencer:define("work.stop", WorkSequences.stopSteps)

    local function canRun(state)
        if #capable(state) == 0 then
            return false, "no_tool"
        end
        if sequencer:isRunning() then
            return false, "busy"
        end
        if state.vehicle.workerActive then
            return false, "worker_active"
        end
        return true
    end

    for _, id in ipairs({ "work.start", "work.stop" }) do
        reg:register({
            id = id,
            group = "work",
            icon = id == "work.start" and "work_start" or "work_stop",
            string = "cmd." .. id,
            context = "vehicle",
            canRun = canRun,
            run = function(state)
                return sequencer:start(id, state)
            end,
        })
    end
end

Taca.WorkSequences = WorkSequences
