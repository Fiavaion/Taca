-- What needs the player (BRD-2, BRD-8). Pure state: engine adapters feed it worker events and
-- periodic snapshots of vehicles and animals; the board and the toasts read it.

local AttentionModel = {}
AttentionModel.__index = AttentionModel

AttentionModel.DEFAULT_THRESHOLDS = {
    fuelLowPct = 15,
    seedLowPct = 10,
    sprayLowPct = 10,
    fertiliserLowPct = 10,
    grainFullPct = 90,
    animalFoodLowPct = 20,
    animalWaterLowPct = 20,
    damageHighPct = 80,
    hysteresisPct = 5,
}

local URGENCY_WORKER_STOPPED = 100
local URGENCY_FULL = 80
local URGENCY_WORKING = 70
local URGENCY_ANIMAL = 60
local URGENCY_DAMAGE = 50
local URGENCY_PARKED = 40

-- A stop for one of these reasons needs the player; the others are routine and only notify.
local ERROR_CLASSES = {
    out_of_fill = true,
    out_of_fuel = true,
    tank_full = true,
    blocked = true,
    out_of_money = true,
    field_not_ready = true,
    vehicle_broken = true,
    unknown = true,
}

local NOTICE_STRINGS = {
    finished = "notice.worker.finished",
    stopped_by_user = "notice.worker.stopped",
}

local REFILL_KINDS = { "seed", "spray", "fertiliser" }

-- Two words keep a card within six words (BRD-5).
local function shortName(name)
    return Taca.Util.shortName(name or "", 2)
end

function AttentionModel.new(thresholds)
    local self = setmetatable({}, AttentionModel)
    self.thresholds = Taca.Util.copy(AttentionModel.DEFAULT_THRESHOLDS)
    self.records = {}
    self.pending = {}
    self.newListeners = {}
    self.noticeListeners = {}
    if thresholds ~= nil then
        self:setThresholds(thresholds)
    end
    return self
end

-- Only known keys with numeric values are merged, so a typo cannot silently disable a rule.
function AttentionModel:setThresholds(values)
    for key, value in pairs(values) do
        if self.thresholds[key] ~= nil and type(value) == "number" then
            self.thresholds[key] = value
        end
    end
end

function AttentionModel:onNew(fn)
    self.newListeners[#self.newListeners + 1] = fn
end

function AttentionModel:onNotice(fn)
    self.noticeListeners[#self.noticeListeners + 1] = fn
end

-- Listeners run after the model has finished changing, so one that reads the model sees a
-- consistent state. A listener that throws must not break the game loop or its neighbours.
local function flush(self)
    local queue = self.pending
    self.pending = {}
    for index = 1, #queue do
        local entry = queue[index]
        local listeners = entry.isNotice and self.noticeListeners or self.newListeners
        for at = 1, #listeners do
            local ok, problem = pcall(listeners[at], Taca.Util.deepCopy(entry.payload))
            if not ok then
                Taca.Log.error("attention listener threw: %s", tostring(problem))
            end
        end
    end
end

-- Create the item, or refresh a live one in place. A refresh keeps `sinceMs` so the order
-- stays stable (D11) and never announces the item a second time.
local function upsert(self, spec, meta, nowMs)
    local record = self.records[spec.key]
    if record == nil then
        spec.sinceMs = nowMs
        self.records[spec.key] = {
            item = spec,
            scope = meta.scope,
            owner = meta.owner,
            signature = meta.signature,
            dismissed = false,
        }
        self.pending[#self.pending + 1] = { payload = spec }
        return
    end
    spec.sinceMs = record.item.sinceMs
    record.item = spec
end

local function lowHolds(value, limit, hysteresis, wasRaised)
    if value <= limit then
        return true
    end
    return wasRaised and value <= limit + hysteresis
end

local function highHolds(value, limit, hysteresis, wasRaised)
    if value >= limit then
        return true
    end
    return wasRaised and value >= limit - hysteresis
end

-- A level condition that raises at the limit clears only once the value is past the limit by
-- more than the hysteresis, so a reading hovering at the limit does not flicker.
local function level(self, spec, meta, value, holds, limit, nowMs)
    local wasRaised = self.records[spec.key] ~= nil
    if holds(value, limit, self.thresholds.hysteresisPct, wasRaised) then
        upsert(self, spec, meta, nowMs)
    else
        self.records[spec.key] = nil
    end
end

local function sweep(self, scope, seen)
    for _, key in ipairs(Taca.Util.sortedKeys(self.records)) do
        local record = self.records[key]
        if record.scope == scope and not seen[record.owner] then
            self.records[key] = nil
        end
    end
end

function AttentionModel:workerStopped(event, nowMs)
    local vehicleId = event.vehicleId
    local key = "worker:" .. tostring(vehicleId)
    local reason = event.reasonClass
    local args = { vehicle = shortName(event.vehicleName) }

    local noticeId = NOTICE_STRINGS[reason]
    if noticeId ~= nil then
        -- M3: a finished job is a different, non-urgent notice, never a card. Whatever error
        -- that vehicle showed before is out of date now.
        self.records[key] = nil
        self.pending[#self.pending + 1] = {
            isNotice = true,
            payload = {
                key = "notice:" .. tostring(vehicleId),
                icon = "attn_done",
                stringId = noticeId,
                args = args,
            },
        }
        flush(self)
        return
    end

    if not ERROR_CLASSES[reason] then
        reason = "unknown"
    end
    -- The engine can report one stop twice; the same job stopping for the same reason is one item.
    local signature = tostring(event.jobId) .. ":" .. reason
    local existing = self.records[key]
    if existing ~= nil and existing.signature == signature then
        return
    end
    self.records[key] = nil
    upsert(self, {
        key = key,
        kind = "worker",
        urgency = URGENCY_WORKER_STOPPED,
        icon = "attn_worker",
        stringId = "attn.worker." .. reason,
        args = args,
        action = { command = "fleet.enter", args = { id = vehicleId } },
    }, { scope = "worker", owner = vehicleId, signature = signature }, nowMs)
    flush(self)
end

function AttentionModel:workerStarted(event)
    self.records["worker:" .. tostring(event.vehicleId)] = nil
end

-- Lowest level per refill kind and highest grain level on one card. A card can carry several
-- tanks of one kind; the emptiest (or fullest) one is what the player must act on.
local function summariseFills(fills)
    local present, lowest, highest = {}, {}, nil
    for index = 1, #fills do
        local fill = fills[index]
        present[fill.kind] = true
        if fill.pct ~= nil then
            if fill.kind == "grain" then
                highest = math.max(highest or fill.pct, fill.pct)
            else
                lowest[fill.kind] = math.min(lowest[fill.kind] or fill.pct, fill.pct)
            end
        end
    end
    return present, lowest, highest
end

function AttentionModel:observeVehicles(cards, nowMs)
    local limits = self.thresholds
    local seen = {}
    for index = 1, #cards do
        local card = cards[index]
        local id = card.id
        seen[id] = true
        local urgency = card.workerActive and URGENCY_WORKING or URGENCY_PARKED
        local args = { vehicle = shortName(card.name) }
        local action = { command = "fleet.enter", args = { id = id } }
        local meta = { scope = "vehicle", owner = id }

        if card.fuelPct ~= nil then
            level(self, {
                key = "fuel:" .. id,
                kind = "fuel",
                urgency = urgency,
                icon = "attn_fuel",
                stringId = "attn.fuel",
                args = args,
                action = action,
            }, meta, card.fuelPct, lowHolds, limits.fuelLowPct, nowMs)
        end

        local present, lowest, highest = summariseFills(card.fills or {})

        -- A tank that is gone from the card (tool detached) has nothing left to report.
        for at = 1, #REFILL_KINDS do
            local kind = REFILL_KINDS[at]
            local key = "fill:" .. id .. ":" .. kind
            if not present[kind] then
                self.records[key] = nil
            elseif lowest[kind] ~= nil then
                level(self, {
                    key = key,
                    kind = "fill",
                    urgency = urgency,
                    icon = "attn_fill_" .. kind,
                    stringId = "attn.fill." .. kind,
                    args = args,
                    action = action,
                }, meta, lowest[kind], lowHolds, limits[kind .. "LowPct"], nowMs)
            end
        end

        if not present.grain then
            self.records["full:" .. id] = nil
        elseif highest ~= nil then
            level(self, {
                key = "full:" .. id,
                kind = "full",
                urgency = URGENCY_FULL,
                icon = "attn_full",
                stringId = "attn.full",
                args = args,
                action = action,
            }, meta, highest, highHolds, limits.grainFullPct, nowMs)
        end

        if card.damagePct ~= nil then
            level(self, {
                key = "damage:" .. id,
                kind = "damage",
                urgency = URGENCY_DAMAGE,
                icon = "attn_damage",
                stringId = "attn.damage",
                args = args,
                action = action,
            }, meta, card.damagePct, highHolds, limits.damageHighPct, nowMs)
        end
    end
    sweep(self, "vehicle", seen)
    flush(self)
end

function AttentionModel:observeAnimals(cards, nowMs)
    local limits = self.thresholds
    local seen = {}
    for index = 1, #cards do
        local card = cards[index]
        local id = card.id
        seen[id] = true
        local args = { animals = shortName(card.name) }
        local meta = { scope = "animal", owner = id }
        local checks = {
            { "food", card.foodPct, limits.animalFoodLowPct },
            { "water", card.waterPct, limits.animalWaterLowPct },
        }
        for at = 1, #checks do
            local kind, value, limit = checks[at][1], checks[at][2], checks[at][3]
            if value ~= nil then
                local key = kind .. ":" .. id
                -- There is nothing to drive to, so the only action is to hide the card.
                level(self, {
                    key = key,
                    kind = kind,
                    urgency = URGENCY_ANIMAL,
                    icon = "attn_" .. kind,
                    stringId = "attn." .. kind,
                    args = args,
                    action = { command = "board.dismiss", args = { key = key } },
                }, meta, value, lowHolds, limit, nowMs)
            end
        end
    end
    sweep(self, "animal", seen)
    flush(self)
end

-- Hides an item until its condition clears. The record stays, so the same unresolved
-- condition neither reappears on the next observe nor announces itself again.
function AttentionModel:dismiss(key)
    local record = self.records[key]
    if record == nil or record.dismissed then
        return false
    end
    record.dismissed = true
    return true
end

local function before(a, b)
    if a.urgency ~= b.urgency then
        return a.urgency > b.urgency
    end
    if a.sinceMs ~= b.sinceMs then
        return a.sinceMs < b.sinceMs
    end
    return a.key < b.key
end

function AttentionModel:items()
    local out = {}
    for _, key in ipairs(Taca.Util.sortedKeys(self.records)) do
        local record = self.records[key]
        if not record.dismissed then
            out[#out + 1] = Taca.Util.deepCopy(record.item)
        end
    end
    table.sort(out, before)
    return out
end

function AttentionModel:count()
    return #self:items()
end

function AttentionModel:top(n)
    local all = self:items()
    local out = {}
    for index = 1, math.min(n, #all) do
        out[index] = all[index]
    end
    return out
end

Taca.AttentionModel = AttentionModel
