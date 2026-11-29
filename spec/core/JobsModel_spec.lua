local Load = require("spec.support.load")

describe("JobsModel", function()
    local jobs
    -- pairs() skips nil values, so a field is set to nil by passing this marker
    local NIL = {}

    local function card(overrides)
        local base = {
            jobId = 7,
            vehicleId = "v1",
            vehicleName = "Fendt 942 Vario",
            kind = "fieldwork",
            fieldName = "7",
        }
        for key, value in pairs(overrides or {}) do
            if value == NIL then
                base[key] = nil
            else
                base[key] = value
            end
        end
        return base
    end

    local function ids(list)
        local out = {}
        for index, entry in ipairs(list) do
            out[index] = entry.jobId
        end
        return out
    end

    before_each(function()
        Load.core()
        jobs = Taca.JobsModel.new()
    end)

    it("starts empty", function()
        assert.equals(0, jobs:count())
        assert.same({}, jobs:list())
    end)

    describe("describing a job", function()
        it("shows a field job with its field", function()
            jobs:started(card(), 100)
            assert.same({
                jobId = 7,
                vehicleId = "v1",
                vehicleName = "Fendt 942 Vario",
                kind = "fieldwork",
                fieldName = "7",
                sinceMs = 100,
                icon = "job_field",
                stringId = "job.fieldwork.field",
                args = { vehicle = "Fendt 942", field = "7" },
            }, jobs:list()[1])
        end)

        it("falls back to the plain field job when the field is not known", function()
            jobs:started(card({ fieldName = NIL }), 0)
            local entry = jobs:list()[1]
            assert.equals("job.fieldwork", entry.stringId)
            assert.is_nil(entry.args.field)
        end)

        it("gives each kind its own icon and string, and unknown kinds the generic ones", function()
            local expected = {
                { "goto", "job_drive", "job.goto" },
                { "deliver", "job_deliver", "job.deliver" },
                { "conveyor", "job_other", "job.conveyor" },
                { "other", "job_other", "job.other" },
                { "mystery", "job_other", "job.other" },
            }
            for index, row in ipairs(expected) do
                jobs:started(card({ jobId = index, kind = row[1], fieldName = NIL }), 0)
            end
            local list = jobs:list()
            for index, row in ipairs(expected) do
                assert.equals(row[2], list[index].icon, row[1])
                assert.equals(row[3], list[index].stringId, row[1])
            end
        end)

        it("shortens long vehicle names to two words", function()
            jobs:started(card({ vehicleName = "John Deere 8R 410 Black" }), 0)
            assert.equals("John Deere", jobs:list()[1].args.vehicle)
        end)

        it("only emits string ids that exist", function()
            local kinds = { "fieldwork", "goto", "deliver", "conveyor", "other" }
            for index, kind in ipairs(kinds) do
                jobs:started(card({ jobId = index, kind = kind }), 0)
            end
            jobs:started(card({ jobId = 10, fieldName = NIL }), 0)
            for _, entry in ipairs(jobs:list()) do
                assert.is_true(Taca.Strings.has(entry.stringId), entry.stringId)
            end
        end)
    end)

    describe("sync", function()
        it("replaces the set from a full list", function()
            jobs:sync({ card({ jobId = 1 }), card({ jobId = 2 }) }, 100)
            jobs:sync({ card({ jobId = 2 }), card({ jobId = 3 }) }, 200)
            assert.same({ 2, 3 }, ids(jobs:list()))
            assert.equals(2, jobs:count())
        end)

        it("keeps the original start time of a job that is still running", function()
            jobs:sync({ card({ jobId = 1 }) }, 100)
            jobs:sync({ card({ jobId = 1 }), card({ jobId = 2 }) }, 900)
            local list = jobs:list()
            assert.equals(100, list[1].sinceMs)
            assert.equals(900, list[2].sinceMs)
        end)

        it("takes new details for a job that is still running", function()
            jobs:sync({ card({ jobId = 1, fieldName = NIL }) }, 100)
            jobs:sync({ card({ jobId = 1, fieldName = "12" }) }, 200)
            assert.equals("job.fieldwork.field", jobs:list()[1].stringId)
            assert.equals(100, jobs:list()[1].sinceMs)
        end)

        it("empties the set from an empty list", function()
            jobs:started(card(), 0)
            jobs:sync({}, 10)
            assert.equals(0, jobs:count())
        end)

        it("restarts the clock for a job that left and came back", function()
            jobs:sync({ card() }, 100)
            jobs:sync({}, 200)
            jobs:sync({ card() }, 300)
            assert.equals(300, jobs:list()[1].sinceMs)
        end)
    end)

    describe("started and stopped", function()
        it("adds and removes single jobs", function()
            jobs:started(card({ jobId = 1 }), 0)
            jobs:started(card({ jobId = 2 }), 0)
            jobs:stopped(1)
            assert.same({ 2 }, ids(jobs:list()))
            jobs:stopped(99)
            assert.equals(1, jobs:count())
        end)

        it("keeps the start time when a job is reported started twice", function()
            jobs:started(card(), 100)
            jobs:started(card(), 500)
            assert.equals(1, jobs:count())
            assert.equals(100, jobs:list()[1].sinceMs)
        end)

        it("does not let the caller change a stored job through the input card", function()
            local input = card()
            jobs:started(input, 0)
            input.vehicleName = "Changed"
            assert.equals("Fendt 942", jobs:list()[1].args.vehicle)
        end)
    end)

    describe("order", function()
        it("sorts by start time, then job id, whatever order they were added in", function()
            jobs:started(card({ jobId = 9 }), 100)
            jobs:started(card({ jobId = 3 }), 300)
            jobs:started(card({ jobId = 5 }), 100)
            jobs:started(card({ jobId = 4 }), 300)
            jobs:started(card({ jobId = 1 }), 200)
            assert.same({ 5, 9, 1, 3, 4 }, ids(jobs:list()))
        end)

        it("returns copies that cannot change the model", function()
            jobs:started(card(), 0)
            local entry = jobs:list()[1]
            entry.args.vehicle = "Changed"
            entry.sinceMs = 999
            assert.equals("Fendt 942", jobs:list()[1].args.vehicle)
            assert.equals(0, jobs:list()[1].sinceMs)
        end)
    end)

    describe("byVehicle", function()
        it("lists the jobs of one vehicle in order and none for a stranger", function()
            jobs:started(card({ jobId = 1, vehicleId = "a" }), 300)
            jobs:started(card({ jobId = 2, vehicleId = "b" }), 100)
            jobs:started(card({ jobId = 3, vehicleId = "a" }), 200)
            assert.same({ 3, 1 }, ids(jobs:byVehicle("a")))
            assert.same({ 2 }, ids(jobs:byVehicle("b")))
            assert.same({}, jobs:byVehicle("c"))
        end)
    end)
end)
