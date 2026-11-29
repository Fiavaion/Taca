-- Shared helpers for the engine adapters: guarded calls, the controlled vehicle, vehicle
-- identity, raising a game input action, and the two registries (hooks, message
-- subscriptions) that `Taca.Mod` undoes on unload (D10).
--
-- Like every file in this folder it reads game globals only inside functions.

local Engine = {}
Engine.__index = Engine

function Engine.new()
    local self = setmetatable({}, Engine)
    self.hooks = Taca.HookLedger.new()
    -- The one target handed to the message centre, so every subscription goes in one call.
    self.subscriber = {}
    self.subscriptions = 0
    -- Where the input adapter sends what the player did; `Taca.Mod` points it at the app.
    self.sink = {
        input = function()
            return false
        end,
        pointer = function() end,
    }
    -- What was registered with the game, by name, for the self-test block (DIA-1).
    self.registered = { actions = {}, specializations = {} }
    -- Folders already asked for in this run.
    self.folders = {}
    return self
end

function Engine:has(obj, method)
    return type(obj) == "table" and type(obj[method]) == "function"
end

-- Guarded method call for anything the ledger marks PARTIAL: a missing method is "this
-- machine cannot do that", a throw is logged once per method and reported as a game problem.
function Engine:call(obj, method, ...)
    if not self:has(obj, method) then
        return false, "not_supported"
    end
    local results = { Taca.Safe.call("engine." .. method, obj[method], obj, ...) }
    if not results[1] then
        return false, "engine_error"
    end
    return unpack(results, 1, table.maxn(results))
end

-- The first result of a guarded call, or nil when the method is missing or threw. For reads,
-- where "the game cannot say" and "there is no value" mean the same to the caller.
function Engine:value(obj, method, ...)
    local ok, result = self:call(obj, method, ...)
    if ok then
        return result
    end
    return nil
end

-- state.md: Writable locations and the Lua sandbox (getUserProfileAppPath). Ends in "/".
-- Nil when the game cannot say.
function Engine:profilePath()
    if type(getUserProfileAppPath) ~= "function" then
        return nil
    end
    local ok, path = Taca.Safe.call("getUserProfileAppPath", getUserProfileAppPath)
    if ok and type(path) == "string" then
        return path
    end
    return nil
end

-- state.md: Writable locations and the Lua sandbox (createFolder). Once per path per run.
function Engine:ensureFolder(path)
    if self.folders[path] then
        return
    end
    self.folders[path] = true
    if type(createFolder) == "function" then
        Taca.Safe.call("createFolder", createFolder, path)
    end
end

-- state.md: Writable locations (getUserProfileAppPath() .. "modSettings/FS25_Taca/";
-- g_modSettingsDirectory is unverified and not used). Created parent first. Nil when the
-- profile path is unknown.
function Engine:settingsDir()
    local profile = self:profilePath()
    if profile == nil then
        return nil
    end
    local modSettings = profile .. "modSettings/"
    local own = modSettings .. "FS25_Taca/"
    self:ensureFolder(modSettings)
    self:ensureFolder(own)
    return own
end

-- Taca's drawing space: always 1920 wide, height from the aspect ratio, origin top-left, y
-- down. The game's is 0..1 on both axes, origin bottom-left, y up (shell-ui.md: Screen
-- metrics globals; Mouse event units and origin).
Engine.REFERENCE_WIDTH = 1920

function Engine:screen()
    local aspect = g_screenAspectRatio
    if type(aspect) ~= "number" or aspect <= 0 then
        aspect = 16 / 9
    end
    return Engine.REFERENCE_WIDTH, Engine.REFERENCE_WIDTH / aspect
end

function Engine:toReference(xNorm, yNorm)
    local width, height = self:screen()
    return xNorm * width, (1 - yNorm) * height
end

function Engine:mission()
    return g_currentMission
end

-- state.md: Current farm id
function Engine:farmId()
    local ok, farmId = self:call(g_currentMission, "getFarmId")
    if ok then
        return farmId
    end
    return nil
end

-- control.md: g_localPlayer:getCurrentVehicle (PARTIAL: usage only, so guarded)
function Engine:controlledVehicle()
    local ok, vehicle = self:call(g_localPlayer, "getCurrentVehicle")
    if ok then
        return vehicle
    end
    return nil
end

-- state.md: vehicle identity. The unique id is the only key that survives a save; the display
-- name is never used as one. Nil means this vehicle cannot be organised (multiplayer client).
function Engine:vehicleId(vehicle)
    if type(vehicle) ~= "table" then
        return nil
    end
    local ok, id = self:call(vehicle, "getUniqueId")
    if not ok or id == nil then
        id = vehicle.uniqueId
    end
    if id == nil then
        return nil
    end
    return tostring(id)
end

-- state.md: g_currentMission.vehicleSystem (getVehicleByUniqueId)
function Engine:vehicleById(id)
    local mission = g_currentMission
    if id == nil or mission == nil then
        return nil
    end
    local ok, vehicle = self:call(mission.vehicleSystem, "getVehicleByUniqueId", id)
    if ok then
        return vehicle
    end
    return nil
end

-- state.md: vehicle identity (getFullName = brand plus name)
function Engine:vehicleName(vehicle)
    local ok, name = self:call(vehicle, "getFullName")
    if ok and name ~= nil then
        return tostring(name)
    end
    return ""
end

-- control.md: Dispatch via g_inputBinding.events. Runs the callback the game itself would run
-- for a key press, on the event's own target, so the game's rules for that action still apply.
-- `release` also sends the key-up, for actions that act on a tap (control.md: TOGGLE_AI).
-- Technique adapted from Farmhand (MIT, (c) 2026 FlowKits), scripts/Commands.lua.
function Engine:raiseAction(actionName, release)
    local binding = g_inputBinding
    if binding == nil or type(binding.events) ~= "table" then
        return false, "not_supported"
    end
    for _, event in pairs(binding.events) do
        if
            type(event) == "table"
            and event.actionName == actionName
            and type(event.callback) == "function"
        then
            local target = event.targetObject
            local ok = Taca.Safe.call("action." .. actionName, function()
                event.callback(target, actionName, 1, nil, false)
                if release then
                    event.callback(target, actionName, 0, nil, false)
                end
            end)
            if ok then
                return true
            end
            return false, "engine_error"
        end
    end
    return false, "not_supported"
end

-- state.md: g_messageCenter:subscribe. The centre calls `callback(target, ...payload)`.
function Engine:subscribe(messageType, fn)
    local centre = g_messageCenter
    if messageType == nil or centre == nil then
        return false, "not_supported"
    end
    local ok = self:call(centre, "subscribe", messageType, function(_, ...)
        Taca.Safe.call("message", fn, ...)
    end, self.subscriber)
    if not ok then
        return false, "engine_error"
    end
    self.subscriptions = self.subscriptions + 1
    return true
end

-- state.md: g_messageCenter:unsubscribeAll (the safe teardown)
function Engine:unsubscribeAll()
    if self.subscriptions == 0 then
        return
    end
    self:call(g_messageCenter, "unsubscribeAll", self.subscriber)
    self.subscriptions = 0
end

Taca.Engine = Engine
