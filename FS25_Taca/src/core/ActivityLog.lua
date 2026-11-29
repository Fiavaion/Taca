-- A short ring buffer of what the player did, so the resume card can say where they left
-- off (FLT-5) and survive a save (FLT-6). Time is always passed in.

local ActivityLog = {}
ActivityLog.__index = ActivityLog

local DEFAULT_CAPACITY = 50

-- Command id -> log entry. `worker` is resolved from the vehicle's state before the command.
local ENTRIES = {
    ["fleet.enter"] = { kind = "enter", stringId = "act.entered" },
    ["fleet.next"] = { kind = "enter", stringId = "act.entered" },
    ["fleet.prev"] = { kind = "enter", stringId = "act.entered" },
    ["work.start"] = { kind = "work", stringId = "act.work.start" },
    ["work.stop"] = { kind = "work", stringId = "act.work.stop" },
    ["tool.attach"] = { kind = "attach", stringId = "act.attach" },
    ["game.save"] = { kind = "save", stringId = "act.saved" },
}

function ActivityLog.new(options)
    local self = setmetatable({}, ActivityLog)
    local capacity = options and options.capacity
    if type(capacity) ~= "number" or capacity < 1 then
        capacity = DEFAULT_CAPACITY
    end
    self.capacity = math.floor(capacity)
    self.entries = {}
    return self
end

-- Only strings, numbers and booleans survive: the log is written to the save as plain data.
local function cleanArgs(args)
    local out = {}
    if type(args) == "table" then
        for key, value in pairs(args) do
            local kind = type(value)
            if
                type(key) == "string"
                and (kind == "string" or kind == "number" or kind == "boolean")
            then
                out[key] = value
            end
        end
    end
    return out
end

local function copyEntry(entry)
    return {
        kind = entry.kind,
        stringId = entry.stringId,
        args = Taca.Util.copy(entry.args),
        vehicleId = entry.vehicleId,
        day = entry.day,
        minute = entry.minute,
    }
end

function ActivityLog:trim()
    while #self.entries > self.capacity do
        table.remove(self.entries, 1)
    end
end

-- Doing the same thing to the same vehicle again on the same day only moves its time, so a
-- run of repeats cannot push the real history out of a short log.
function ActivityLog:add(entry, day, minuteOfDay)
    if type(entry) ~= "table" or type(entry.stringId) ~= "string" or entry.stringId == "" then
        return false
    end
    if type(day) ~= "number" or type(minuteOfDay) ~= "number" then
        return false
    end
    local vehicleId = type(entry.vehicleId) == "string" and entry.vehicleId or nil
    local newest = self.entries[#self.entries]
    if
        newest ~= nil
        and newest.stringId == entry.stringId
        and newest.vehicleId == vehicleId
        and newest.day == day
    then
        newest.minute = minuteOfDay
        return true
    end
    self.entries[#self.entries + 1] = {
        kind = type(entry.kind) == "string" and entry.kind or "other",
        stringId = entry.stringId,
        args = cleanArgs(entry.args),
        vehicleId = vehicleId,
        day = day,
        minute = minuteOfDay,
    }
    self:trim()
    return true
end

function ActivityLog:last(count)
    local out = {}
    if type(count) ~= "number" or count < 1 then
        return out
    end
    for index = #self.entries, math.max(1, #self.entries - count + 1), -1 do
        out[#out + 1] = copyEntry(self.entries[index])
    end
    return out
end

-- The vehicle the player last did something with (FLT-5).
function ActivityLog:lastVehicleId()
    for index = #self.entries, 1, -1 do
        if self.entries[index].vehicleId ~= nil then
            return self.entries[index].vehicleId
        end
    end
    return nil
end

function ActivityLog:count()
    return #self.entries
end

-- FLT-6: oldest first.
function ActivityLog:serialize()
    local out = {}
    for index = 1, #self.entries do
        out[index] = copyEntry(self.entries[index])
    end
    return { entries = out }
end

function ActivityLog:restore(data)
    self.entries = {}
    local list = type(data) == "table" and type(data.entries) == "table" and data.entries or {}
    local dropped = 0
    for _, saved in ipairs(list) do
        if type(saved) == "table" and type(saved.stringId) == "string" and saved.stringId ~= "" then
            self.entries[#self.entries + 1] = {
                kind = type(saved.kind) == "string" and saved.kind or "other",
                stringId = saved.stringId,
                args = cleanArgs(saved.args),
                vehicleId = type(saved.vehicleId) == "string" and saved.vehicleId or nil,
                day = type(saved.day) == "number" and saved.day or 0,
                minute = type(saved.minute) == "number" and saved.minute or 0,
            }
        else
            dropped = dropped + 1
        end
    end
    self:trim()
    if dropped > 0 then
        Taca.Log.warn("ActivityLog: dropped %d invalid saved entries", dropped)
    end
end

-- Turns a successful command result into a log entry; anything else is not worth logging.
-- `state` is the snapshot from before the command ran.
function ActivityLog.fromResult(result, state, displayName)
    if type(result) ~= "table" or result.ok ~= true then
        return nil
    end
    local vehicle = type(state) == "table" and state.vehicle or nil
    local mapped = ENTRIES[result.id]
    if result.id == "assist.worker" then
        local running = type(vehicle) == "table" and vehicle.workerActive == true
        mapped = {
            kind = "worker",
            stringId = running and "act.worker.stop" or "act.worker.start",
        }
    end
    if mapped == nil then
        return nil
    end
    return {
        kind = mapped.kind,
        stringId = mapped.stringId,
        args = { vehicle = displayName },
        vehicleId = type(vehicle) == "table" and vehicle.id or nil,
    }
end

Taca.ActivityLog = ActivityLog
