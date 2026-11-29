-- Spreads the expensive per-field scans over frames so the game never stutters (BRD-9, D13).
-- The model only decides which field to scan and when; the engine adapter supplies `scanFn`.

local FieldScanner = {}
FieldScanner.__index = FieldScanner

function FieldScanner.new(options)
    options = options or {}
    local self = setmetatable({}, FieldScanner)
    self.perFrame = options.perFrame or 1
    self.everyFrames = options.everyFrames or 4
    self.staleMs = options.staleMs or 60000
    self.fields = {}
    self.snapshots = {}
    self.attemptedAt = {}
    self.pending = {}
    self.warned = {}
    self.frames = 0
    self.cursor = 1
    return self
end

-- Keep what is known about fields that are still there; fields that are new need a scan.
function FieldScanner:setFields(list)
    local present = {}
    self.fields = {}
    for index = 1, #list do
        local field = list[index]
        present[field.id] = true
        self.fields[index] = field
        if self.attemptedAt[field.id] == nil then
            self.pending[field.id] = true
        end
    end
    for _, store in ipairs({ self.snapshots, self.attemptedAt, self.pending, self.warned }) do
        for id in pairs(store) do
            if not present[id] then
                store[id] = nil
            end
        end
    end
    if self.cursor > #self.fields then
        self.cursor = 1
    end
end

local function attempt(self, field, nowMs, scanFn)
    local ok, snapshot = pcall(scanFn, field)
    self.attemptedAt[field.id] = nowMs
    self.pending[field.id] = nil
    -- A bad field keeps its old result and is not retried until it is stale again, so it
    -- can neither stall the queue nor spend the frame budget on every pass.
    if ok and snapshot ~= nil then
        self.snapshots[field.id] = snapshot
        self.warned[field.id] = nil
    elseif not self.warned[field.id] then
        self.warned[field.id] = true
        Taca.Log.warn(
            "FieldScanner: scan of field %s failed: %s",
            tostring(field.id),
            ok and "no result" or tostring(snapshot)
        )
    end
end

-- Call every frame. Scans happen only on every `everyFrames`-th call, at most `perFrame` fields,
-- round-robin from where the last scan stopped. Returns how many fields it scanned.
function FieldScanner:update(nowMs, scanFn)
    self.frames = self.frames + 1
    if self.frames % self.everyFrames ~= 0 then
        return 0
    end

    local count = #self.fields
    for index = 1, count do
        local id = self.fields[index].id
        if self.attemptedAt[id] ~= nil and nowMs - self.attemptedAt[id] > self.staleMs then
            self.pending[id] = true
        end
    end

    local scanned = 0
    local last = nil
    for step = 0, count - 1 do
        if scanned == self.perFrame then
            break
        end
        local index = (self.cursor - 1 + step) % count + 1
        local field = self.fields[index]
        if self.pending[field.id] then
            attempt(self, field, nowMs, scanFn)
            scanned = scanned + 1
            last = index
        end
    end
    if last ~= nil then
        self.cursor = last % count + 1
    end
    return scanned
end

-- The board opened: refresh everything, still at the budgeted rate.
function FieldScanner:requestAll()
    for index = 1, #self.fields do
        self.pending[self.fields[index].id] = true
    end
end

function FieldScanner:results()
    local ids = {}
    for id in pairs(self.snapshots) do
        ids[#ids + 1] = id
    end
    table.sort(ids, function(a, b)
        if type(a) == "number" and type(b) == "number" then
            return a < b
        end
        return tostring(a) < tostring(b)
    end)
    local out = {}
    for index = 1, #ids do
        out[index] = Taca.Util.deepCopy(self.snapshots[ids[index]])
    end
    return out
end

-- scanned, total: fields not waiting for a scan, and all fields.
function FieldScanner:progress()
    local waiting = 0
    for _ in pairs(self.pending) do
        waiting = waiting + 1
    end
    local total = #self.fields
    return total - waiting, total
end

function FieldScanner:isComplete()
    local scanned, total = self:progress()
    return scanned == total
end

Taca.FieldScanner = FieldScanner
