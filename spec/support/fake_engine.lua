-- Stand-ins for the game globals the engine adapters use, built from docs/engine/*.md. A
-- stand-in implements exactly what its ledger entry says, with the ledger's argument order,
-- so a spec fails when an adapter and the ledger disagree. It cannot prove the ledger right.
--
-- This file holds only what every area shares. Each area keeps its own stand-ins in
-- spec/support/engine/<area>.lua and adds them with FakeEngine.define.
--
--   before_each(function() Load.groups({ "core", "engine" }); fake = FakeEngine.install() end)
--   after_each(FakeEngine.uninstall)

local FakeEngine = {}

local defined = {}

-- Set a game global for the length of one spec.
function FakeEngine.define(name, value)
    defined[name] = true
    _G[name] = value
    return value
end

local function merge(into, from)
    for key, item in pairs(from) do
        if type(item) == "table" and type(into[key]) == "table" then
            merge(into[key], item)
        else
            into[key] = item
        end
    end
end

-- Like define, for a global that more than one stand-in fills (a class table, the settings
-- object): the first call defines it and later calls add their keys to the same table, so
-- the stand-ins can be installed together in any order.
function FakeEngine.extend(name, value)
    local existing = defined[name] and _G[name] or nil
    if type(existing) ~= "table" then
        return FakeEngine.define(name, value)
    end
    merge(existing, value)
    return existing
end

function FakeEngine.uninstall()
    for name in pairs(defined) do
        _G[name] = nil
    end
    defined = {}
end

-- state.md: g_messageCenter. Calls `callback(target, ...)` and removes by target.
local function messageCentre()
    local centre = { subscribers = {} }

    function centre:subscribe(messageType, callback, callbackTarget)
        assert(messageType ~= nil, "subscribe: messageType is nil")
        assert(type(callback) == "function", "subscribe: callback is not a function")
        self.subscribers[#self.subscribers + 1] = {
            messageType = messageType,
            callback = callback,
            target = callbackTarget,
        }
    end

    function centre:unsubscribeAll(callbackTarget)
        local kept = {}
        for _, entry in ipairs(self.subscribers) do
            if entry.target ~= callbackTarget then
                kept[#kept + 1] = entry
            end
        end
        self.subscribers = kept
    end

    function centre:publish(messageType, ...)
        for _, entry in ipairs(self.subscribers) do
            if entry.messageType == messageType then
                entry.callback(entry.target, ...)
            end
        end
    end

    return centre
end

-- Install the shared globals and return the fake, whose fields the spec then shapes.
function FakeEngine.install()
    FakeEngine.uninstall()
    FakeEngine.farmId = 1
    FakeEngine.current = nil
    FakeEngine.actions = {}

    local vehicleSystem = { vehicles = {} }
    function vehicleSystem:getVehicleByUniqueId(id)
        for _, vehicle in ipairs(self.vehicles) do
            if vehicle.uniqueId == id then
                return vehicle
            end
        end
        return nil
    end

    local mission = {
        vehicleSystem = vehicleSystem,
        missionInfo = {},
        accessHandler = {},
        time = 0,
    }
    function mission:getFarmId()
        return FakeEngine.farmId
    end
    function mission.accessHandler:canPlayerAccess(_)
        return true
    end

    local player = { farmId = FakeEngine.farmId }
    function player:getCurrentVehicle()
        return FakeEngine.current
    end

    FakeEngine.mission = FakeEngine.define("g_currentMission", mission)
    FakeEngine.player = FakeEngine.define("g_localPlayer", player)
    FakeEngine.input = FakeEngine.define("g_inputBinding", { events = {} })
    FakeEngine.messages = FakeEngine.define("g_messageCenter", messageCentre())
    FakeEngine.define("MessageType", {})
    return FakeEngine
end

-- A bare vehicle: identity only (state.md: vehicle identity). Areas add the spec_* tables
-- and methods they need to the returned table.
function FakeEngine.vehicle(def)
    def = def or {}
    local vehicle = {
        uniqueId = def.id,
        fullName = def.name or "Vehicle",
        ownerFarmId = def.farmId or FakeEngine.farmId,
    }
    function vehicle:getUniqueId()
        return self.uniqueId
    end
    function vehicle:getFullName()
        return self.fullName
    end
    function vehicle:getOwnerFarmId()
        return self.ownerFarmId
    end
    local list = FakeEngine.mission.vehicleSystem.vehicles
    list[#list + 1] = vehicle
    return vehicle
end

-- Put the player in a vehicle, or on foot with nil.
function FakeEngine.enter(vehicle)
    FakeEngine.current = vehicle
end

-- Register a game input action as the game does (control.md: Dispatch via
-- g_inputBinding.events). Every callback call is recorded in FakeEngine.actions[name].
function FakeEngine.action(actionName, target, onCall)
    local calls = {}
    FakeEngine.actions[actionName] = calls
    local event = {
        actionName = actionName,
        targetObject = target,
        callback = function(callTarget, name, inputValue, callbackState, isAnalog)
            calls[#calls + 1] = {
                target = callTarget,
                name = name,
                value = inputValue,
                state = callbackState,
                isAnalog = isAnalog,
            }
            if onCall ~= nil then
                onCall(callTarget, name, inputValue, callbackState, isAnalog)
            end
        end,
    }
    local events = FakeEngine.input.events
    events[#events + 1] = event
    return event
end

return FakeEngine
