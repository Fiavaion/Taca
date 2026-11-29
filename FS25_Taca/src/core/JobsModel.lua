-- "Working now" (BRD-3): the AI jobs that are running. Jobs keep the time they first appeared,
-- so the column order stays stable while they run (D11).

local JobsModel = {}
JobsModel.__index = JobsModel

local ICONS = {
    fieldwork = "job_field",
    ["goto"] = "job_drive",
    deliver = "job_deliver",
    conveyor = "job_other",
    other = "job_other",
}

local STRINGS = {
    ["goto"] = "job.goto",
    deliver = "job.deliver",
    conveyor = "job.conveyor",
    other = "job.other",
}

function JobsModel.new()
    local self = setmetatable({}, JobsModel)
    self.jobs = {}
    return self
end

local function stamp(card, sinceMs)
    local entry = Taca.Util.copy(card)
    entry.sinceMs = sinceMs
    return entry
end

-- Replace the whole set from a full list. A job that is still running keeps its original
-- start time; one that is gone from the list is dropped.
function JobsModel:sync(cards, nowMs)
    local previous = self.jobs
    self.jobs = {}
    for index = 1, #cards do
        local card = cards[index]
        local existing = previous[card.jobId]
        self.jobs[card.jobId] = stamp(card, existing and existing.sinceMs or nowMs)
    end
end

function JobsModel:started(card, nowMs)
    local existing = self.jobs[card.jobId]
    self.jobs[card.jobId] = stamp(card, existing and existing.sinceMs or nowMs)
end

function JobsModel:stopped(jobId)
    self.jobs[jobId] = nil
end

local function describe(entry)
    local out = Taca.Util.copy(entry)
    out.icon = ICONS[entry.kind] or ICONS.other
    if entry.kind == "fieldwork" then
        out.stringId = entry.fieldName == nil and "job.fieldwork" or "job.fieldwork.field"
    else
        out.stringId = STRINGS[entry.kind] or STRINGS.other
    end
    out.args =
        { vehicle = Taca.Util.shortName(entry.vehicleName or "", 2), field = entry.fieldName }
    return out
end

local function before(a, b)
    if a.sinceMs ~= b.sinceMs then
        return a.sinceMs < b.sinceMs
    end
    return a.jobId < b.jobId
end

function JobsModel:list()
    local out = {}
    for _, entry in pairs(self.jobs) do
        out[#out + 1] = describe(entry)
    end
    table.sort(out, before)
    return out
end

function JobsModel:count()
    local total = 0
    for _ in pairs(self.jobs) do
        total = total + 1
    end
    return total
end

function JobsModel:byVehicle(vehicleId)
    local out = {}
    for _, entry in ipairs(self:list()) do
        if entry.vehicleId == vehicleId then
            out[#out + 1] = entry
        end
    end
    return out
end

Taca.JobsModel = JobsModel
