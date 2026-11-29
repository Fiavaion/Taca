-- The single path from any input to the game (CMD-1, CMD-2, D3). Mouse bindings, the Action
-- Wheel, the Farm Board, console commands and the bridge all dispatch through one registry.

local CommandRegistry = {}
CommandRegistry.__index = CommandRegistry

local CONTEXTS = { vehicle = true, foot = true, any = true }

function CommandRegistry.new(options)
    local self = setmetatable({}, CommandRegistry)
    self.defs = {}
    self.order = {}
    self.lastAccepted = {}
    self.listeners = {}
    self.minIntervalMs = (options and options.minIntervalMs) or 250
    self.ports = nil
    return self
end

-- Returns ok, problem. A malformed definition is refused so it fails at load, not at use.
function CommandRegistry:register(def)
    if type(def) ~= "table" or type(def.id) ~= "string" or def.id == "" then
        return false, "id"
    end
    if self.defs[def.id] ~= nil then
        return false, "duplicate"
    end
    if not CONTEXTS[def.context] then
        return false, "context"
    end
    if type(def.run) ~= "function" then
        return false, "run"
    end
    if def.canRun ~= nil and type(def.canRun) ~= "function" then
        return false, "canRun"
    end
    if type(def.icon) ~= "string" or type(def.string) ~= "string" then
        return false, "presentation"
    end
    self.defs[def.id] = def
    self.order[#self.order + 1] = def.id
    return true
end

function CommandRegistry:get(id)
    return self.defs[id]
end

function CommandRegistry:list()
    local out = {}
    for index = 1, #self.order do
        out[index] = self.defs[self.order[index]]
    end
    return out
end

function CommandRegistry:setMinInterval(ms)
    self.minIntervalMs = ms
end

function CommandRegistry:onResult(fn)
    self.listeners[#self.listeners + 1] = fn
end

local function contextMatches(def, state)
    return def.context == "any" or def.context == state.context
end

-- Can this command run now? Includes the context check, excludes the rate limit.
function CommandRegistry:canRun(id, state)
    local def = self.defs[id]
    if def == nil then
        return false, "unknown_command"
    end
    if not contextMatches(def, state) then
        return false, "wrong_context"
    end
    if def.canRun == nil then
        return true
    end
    local called, ok, reason = pcall(def.canRun, state)
    if not called then
        Taca.Log.error("canRun %s threw: %s", id, tostring(ok))
        return false, "engine_error"
    end
    if ok then
        return true
    end
    return false, reason or "failed"
end

function CommandRegistry:finish(result)
    for index = 1, #self.listeners do
        local called, problem = pcall(self.listeners[index], result)
        if not called then
            Taca.Log.error("command listener threw: %s", tostring(problem))
        end
    end
    return result
end

-- Run a command. Never throws (CMD-3). Returns { id, ok, reason, source, nowMs, args }.
function CommandRegistry:dispatch(id, state, args, source)
    local result = {
        id = id,
        ok = false,
        reason = nil,
        source = source or "test",
        nowMs = state.nowMs or 0,
        args = args,
    }

    local def = self.defs[id]
    if def == nil then
        result.reason = "unknown_command"
        return self:finish(result)
    end

    if not contextMatches(def, state) then
        result.reason = "wrong_context"
        return self:finish(result)
    end

    -- CMD-6: accidental repeats of the same command are filtered.
    local last = self.lastAccepted[id]
    if not def.repeatable and last ~= nil and (result.nowMs - last) < self.minIntervalMs then
        result.reason = "too_soon"
        return self:finish(result)
    end

    local allowed, why = self:canRun(id, state)
    if not allowed then
        result.reason = why
        return self:finish(result)
    end

    self.lastAccepted[id] = result.nowMs
    local called, ok, reason = pcall(def.run, state, args or {}, self.ports)
    if not called then
        Taca.Log.error("run %s threw: %s", id, tostring(ok))
        result.reason = "engine_error"
        return self:finish(result)
    end

    if ok then
        result.ok = true
    else
        result.reason = reason or "failed"
    end
    return self:finish(result)
end

Taca.CommandRegistry = CommandRegistry
