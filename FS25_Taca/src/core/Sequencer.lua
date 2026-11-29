-- Runs a chore as an ordered list of registry commands, one press for the whole list
-- (CMD-5, ACT-7). Every step goes through the registry with source "sequence", so a step has
-- no private path to the game.

local Sequencer = {}
Sequencer.__index = Sequencer

local DEFAULT_TIMEOUT_MS = 15000

function Sequencer.new(registry)
    local self = setmetatable({}, Sequencer)
    self.registry = registry
    self.builders = {}
    self.listeners = {}
    self.current = nil

    -- CTL-3: Stop always wins. Once Stop has run, the player has asked for everything to
    -- stop, whether or not the brake itself worked; only a press the registry turned away
    -- (not in a vehicle, a filtered repeat) leaves the sequence alone. A Stop from the
    -- sequence itself is just one of its steps.
    registry:onResult(function(result)
        local ran = result.ok or (result.reason ~= "wrong_context" and result.reason ~= "too_soon")
        if result.id == "vehicle.stop" and ran and result.source ~= "sequence" then
            self:cancel()
        end
    end)
    return self
end

-- `builder(state)` runs at start so the steps fit the tools attached right now.
function Sequencer:define(id, builder)
    self.builders[id] = builder
end

function Sequencer:onFinish(fn)
    self.listeners[#self.listeners + 1] = fn
end

function Sequencer:isRunning()
    return self.current ~= nil
end

function Sequencer:status()
    local run = self.current
    if run == nil then
        return nil
    end
    return {
        id = run.id,
        index = run.index,
        count = run.count,
        label = run.steps[run.index].label,
    }
end

-- Ends the running sequence and tells every listener exactly once.
function Sequencer:finish(run, ok, reason, failedLabel, cancelled)
    self.current = nil
    local result = {
        id = run.id,
        ok = ok,
        reason = reason,
        failedLabel = failedLabel,
        index = math.min(run.index, run.count),
        count = run.count,
        cancelled = cancelled,
    }
    for index = 1, #self.listeners do
        local called, problem = pcall(self.listeners[index], result)
        if not called then
            Taca.Log.error("sequence listener threw: %s", tostring(problem))
        end
    end
end

function Sequencer:fail(run, step, reason)
    self:finish(run, false, reason, step.label, false)
end

-- CMD-6 would refuse the same command twice inside its interval, yet one sequence may use a
-- command for several tools. The step waits out the interval instead of failing.
function Sequencer:held(step, nowMs)
    local def = self.registry:get(step.command)
    if def == nil or def.repeatable then
        return false
    end
    local last = self.registry.lastAccepted[step.command]
    return last ~= nil and (nowMs - last) < self.registry.minIntervalMs
end

-- Handles the current step. Returns true when it is complete and the next one should be
-- handled in the same update; false when the sequence waits or has ended.
function Sequencer:work(run, state)
    local step = run.steps[run.index]
    local nowMs = state.nowMs or 0

    if not run.dispatched then
        if step.skipIf ~= nil then
            local called, skip = pcall(step.skipIf, state)
            if not called then
                Taca.Log.error("sequence %s skipIf threw: %s", run.id, tostring(skip))
                self:fail(run, step, "engine_error")
                return false
            end
            if skip then
                run.index = run.index + 1
                return true
            end
        end

        if self:held(step, nowMs) then
            return false
        end

        local result = self.registry:dispatch(step.command, state, step.args, "sequence")
        -- A listener of that dispatch may have cancelled or replaced this run.
        if self.current ~= run then
            return false
        end
        -- "already": the tool is in the wanted state, which is what the step is for.
        if not result.ok and result.reason ~= "already" then
            self:fail(run, step, result.reason)
            return false
        end
        run.dispatched = true
        run.startMs = nowMs
    end

    if step.waitFor ~= nil then
        local called, done = pcall(step.waitFor, state)
        if not called then
            Taca.Log.error("sequence %s waitFor threw: %s", run.id, tostring(done))
            self:fail(run, step, "engine_error")
            return false
        end
        if not done then
            if nowMs - run.startMs >= (step.timeoutMs or DEFAULT_TIMEOUT_MS) then
                self:fail(run, step, "timeout")
            end
            return false
        end
    end

    run.index = run.index + 1
    run.dispatched = false
    return true
end

-- Each pass completes one step, so count + 1 passes (the last one finishes the run) bound the
-- loop: a chain of instant steps ends within one call and can never spin.
function Sequencer:pump(run, state)
    for _ = 1, run.count + 1 do
        if self.current ~= run then
            return
        end
        if run.index > run.count then
            self:finish(run, true, nil, nil, false)
            return
        end
        if not self:work(run, state) then
            return
        end
    end
end

-- Returns ok, reason. A sequence that fails on its first step still counts as started: the
-- failure is reported through onFinish like any other.
function Sequencer:start(id, state)
    local builder = self.builders[id]
    if builder == nil then
        return false, "not_found"
    end
    if self.current ~= nil then
        return false, "busy"
    end

    local called, steps = pcall(builder, state)
    if not called then
        Taca.Log.error("sequence %s builder threw: %s", id, tostring(steps))
        return false, "engine_error"
    end
    if type(steps) ~= "table" or #steps == 0 then
        return false, "no_tool"
    end

    local run = {
        id = id,
        steps = steps,
        index = 1,
        count = #steps,
        dispatched = false,
        startMs = 0,
    }
    self.current = run
    self:pump(run, state)
    return true
end

function Sequencer:update(state)
    local run = self.current
    if run == nil then
        return
    end
    -- The player left the vehicle: the remaining steps have nothing to act on.
    if state.vehicle == nil then
        self:fail(run, run.steps[run.index], "no_vehicle")
        return
    end
    self:pump(run, state)
end

-- Completed steps are not undone.
function Sequencer:cancel()
    local run = self.current
    if run == nil then
        return
    end
    self:finish(run, false, "blocked", nil, true)
end

Taca.Sequencer = Sequencer
