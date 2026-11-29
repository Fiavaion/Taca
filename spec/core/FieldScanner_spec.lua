local Load = require("spec.support.load")

describe("FieldScanner", function()
    local scanner, scanned, logLines

    local function fields(count)
        local out = {}
        for index = 1, count do
            out[index] = { id = index, name = tostring(index), areaHa = 1, x = index, z = index }
        end
        return out
    end

    -- Every call of update from `first` to `last` (inclusive) is one frame at 16 ms apart.
    local function run(first, last, scanFn)
        for frame = first, last do
            scanner:update(frame * 16, scanFn)
        end
    end

    local function scan(field)
        scanned[#scanned + 1] = field.id
        return { id = field.id, stage = "growing" }
    end

    local function complete(scanner)
        local scanned, total = scanner:progress()
        return scanned == total
    end

    local function ids(list)
        local out = {}
        for index, snapshot in ipairs(list) do
            out[index] = snapshot.id
        end
        return out
    end

    before_each(function()
        Load.core()
        logLines = Load.captureLog("debug")
        scanned = {}
        scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 4, staleMs = 60000 })
    end)

    describe("budget", function()
        it("scans nothing until the everyFrames-th call", function()
            scanner:setFields(fields(3))
            run(1, 3, scan)
            assert.same({}, scanned)
            run(4, 4, scan)
            assert.same({ 1 }, scanned)
        end)

        it("scans one field every fourth call by default", function()
            scanner:setFields(fields(10))
            run(1, 12, scan)
            assert.same({ 1, 2, 3 }, scanned)
        end)

        it("never scans more than perFrame fields in one call", function()
            scanner = Taca.FieldScanner.new({ perFrame = 2, everyFrames = 1 })
            scanner:setFields(fields(7))
            for frame = 1, 5 do
                local count = scanner:update(frame, scan)
                assert.is_true(count <= 2)
            end
            assert.same({ 1, 2, 3, 4, 5, 6, 7 }, scanned)
        end)

        it("reports how many fields a call scanned", function()
            scanner = Taca.FieldScanner.new({ perFrame = 3, everyFrames = 2 })
            scanner:setFields(fields(2))
            assert.equals(0, scanner:update(0, scan))
            assert.equals(2, scanner:update(1, scan))
            assert.equals(0, scanner:update(2, scan))
            assert.equals(0, scanner:update(3, scan))
        end)

        it("uses defaults when given no options", function()
            scanner = Taca.FieldScanner.new()
            scanner:setFields(fields(2))
            run(1, 3, scan)
            assert.same({}, scanned)
            run(4, 4, scan)
            assert.same({ 1 }, scanned)
        end)

        it("does nothing with no fields", function()
            run(1, 8, scan)
            assert.same({}, scanned)
            assert.is_true(complete(scanner))
            assert.same({ 0, 0 }, { scanner:progress() })
        end)
    end)

    describe("round robin", function()
        it("visits every field once before any is visited again", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1, staleMs = 100 })
            scanner:setFields(fields(4))
            for frame = 1, 4 do
                scanner:update(frame, scan)
            end
            assert.same({ 1, 2, 3, 4 }, scanned)
            scanned = {}
            for frame = 1, 8 do
                scanner:update(1000 + frame * 200, scan)
            end
            assert.same({ 1, 2, 3, 4, 1, 2, 3, 4 }, scanned)
        end)

        it("keeps going where it left off after the board asks for a refresh", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            scanner:setFields(fields(4))
            run(1, 2, scan)
            scanner:requestAll()
            scanned = {}
            run(3, 8, scan)
            assert.same({ 3, 4, 1, 2 }, scanned)
        end)

        it("skips fields that are fresh", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1, staleMs = 1000 })
            scanner:setFields(fields(3))
            scanner:update(0, scan)
            scanner:update(10, scan)
            scanner:update(20, scan)
            scanned = {}
            assert.equals(0, scanner:update(30, scan))
            assert.same({}, scanned)
        end)
    end)

    describe("staleness", function()
        it("scans a field again only once its result is older than staleMs", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1, staleMs = 1000 })
            scanner:setFields(fields(1))
            scanner:update(0, scan)
            assert.equals(0, scanner:update(1000, scan))
            assert.equals(1, scanner:update(1001, scan))
            assert.same({ 1, 1 }, scanned)
        end)

        it("shows the old result while a refresh is waiting", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1, staleMs = 1000 })
            scanner:setFields(fields(1))
            scanner:update(0, function()
                return { id = 1, stage = "growing" }
            end)
            scanner:requestAll()
            assert.equals("growing", scanner:results()[1].stage)
        end)

        it("replaces the old result with the new one", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1, staleMs = 10 })
            scanner:setFields(fields(1))
            scanner:update(0, function()
                return { id = 1, stage = "growing" }
            end)
            scanner:update(100, function()
                return { id = 1, stage = "ready" }
            end)
            assert.equals("ready", scanner:results()[1].stage)
        end)
    end)

    describe("requestAll", function()
        it("marks everything stale but still scans at the budgeted rate", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            scanner:setFields(fields(3))
            run(1, 3, scan)
            assert.is_true(complete(scanner))
            scanner:requestAll()
            assert.is_false(complete(scanner))
            assert.same({ 0, 3 }, { scanner:progress() })
            scanned = {}
            scanner:update(100, scan)
            assert.equals(1, #scanned)
            assert.same({ 1, 3 }, { scanner:progress() })
            run(101, 102, scan)
            assert.is_true(complete(scanner))
        end)
    end)

    describe("setFields", function()
        it("keeps results of fields still present and drops the others", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            scanner:setFields(fields(3))
            run(1, 3, scan)
            scanner:setFields({ fields(3)[2], fields(3)[3] })
            assert.same({ 2, 3 }, ids(scanner:results()))
            assert.same({ 2, 2 }, { scanner:progress() })
        end)

        it("scans only the new field when one is added", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            scanner:setFields(fields(2))
            run(1, 2, scan)
            scanned = {}
            scanner:setFields(fields(3))
            assert.same({ 2, 3 }, { scanner:progress() })
            run(3, 6, scan)
            assert.same({ 3 }, scanned)
            assert.is_true(complete(scanner))
        end)

        it("copes with the list shrinking below the position of the queue", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            scanner:setFields(fields(5))
            run(1, 4, scan)
            scanner:setFields(fields(2))
            scanner:requestAll()
            scanned = {}
            run(5, 6, scan)
            assert.same({ 1, 2 }, scanned)
        end)

        it("forgets a dropped field's result when it comes back", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            scanner:setFields(fields(2))
            run(1, 2, scan)
            scanner:setFields({ fields(2)[1] })
            scanner:setFields(fields(2))
            assert.same({ 1 }, ids(scanner:results()))
            assert.is_false(complete(scanner))
        end)
    end)

    describe("results", function()
        it("lists snapshots sorted by field id, whatever order they were scanned in", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            local list = { fields(3)[3], fields(3)[1], fields(3)[2], { id = 10, name = "10" } }
            scanner:setFields(list)
            run(1, 4, scan)
            assert.same({ 1, 2, 3, 10 }, ids(scanner:results()))
        end)

        it("returns copies that cannot change the stored results", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            scanner:setFields(fields(1))
            run(1, 1, scan)
            scanner:results()[1].stage = "changed"
            assert.equals("growing", scanner:results()[1].stage)
        end)

        it("is empty before any scan", function()
            scanner:setFields(fields(2))
            assert.same({}, scanner:results())
            assert.same({ 0, 2 }, { scanner:progress() })
            assert.is_false(complete(scanner))
        end)
    end)

    describe("a bad field", function()
        local function flaky(field)
            scanned[#scanned + 1] = field.id
            if field.id == 2 then
                error("engine said no")
            end
            return { id = field.id, stage = "growing" }
        end

        it("cannot stall the queue when the scan throws", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            scanner:setFields(fields(4))
            run(1, 4, flaky)
            assert.same({ 1, 2, 3, 4 }, scanned)
            assert.same({ 1, 3, 4 }, ids(scanner:results()))
            assert.is_true(complete(scanner))
        end)

        it("treats a nil result the same way", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1 })
            scanner:setFields(fields(3))
            run(1, 3, function(field)
                scanned[#scanned + 1] = field.id
                if field.id == 1 then
                    return nil
                end
                return { id = field.id }
            end)
            assert.same({ 1, 2, 3 }, scanned)
            assert.same({ 2, 3 }, ids(scanner:results()))
            assert.is_true(complete(scanner))
        end)

        it("logs once per field, not on every retry", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1, staleMs = 10 })
            scanner:setFields(fields(3))
            for round = 0, 4 do
                run(round * 3 + 1, round * 3 + 3, flaky)
                scanner:update(round * 1000 + 500, flaky)
            end
            local warnings = 0
            for _, line in ipairs(logLines) do
                if line:find("WARN", 1, true) and line:find("field 2", 1, true) then
                    warnings = warnings + 1
                end
            end
            assert.equals(1, warnings)
        end)

        it("logs a field that failed again after it had recovered", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1, staleMs = 10 })
            scanner:setFields(fields(1))
            local failing = true
            local function scanFn()
                if failing then
                    error("no")
                end
                return { id = 1 }
            end
            scanner:update(0, scanFn)
            failing = false
            scanner:update(100, scanFn)
            failing = true
            scanner:update(200, scanFn)
            local warnings = 0
            for _, line in ipairs(logLines) do
                if line:find("WARN", 1, true) then
                    warnings = warnings + 1
                end
            end
            assert.equals(2, warnings)
        end)

        it("keeps the old result when a refresh fails", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1, staleMs = 10 })
            scanner:setFields(fields(1))
            scanner:update(0, function()
                return { id = 1, stage = "growing" }
            end)
            scanner:update(100, function()
                error("no")
            end)
            assert.equals("growing", scanner:results()[1].stage)
        end)

        it("does not retry a bad field until it is stale again", function()
            scanner = Taca.FieldScanner.new({ perFrame = 1, everyFrames = 1, staleMs = 1000 })
            scanner:setFields(fields(2))
            scanner:update(0, flaky)
            scanner:update(1, flaky)
            scanned = {}
            for frame = 2, 10 do
                scanner:update(frame, flaky)
            end
            assert.same({}, scanned)
            scanner:update(1500, flaky)
            assert.same({ 1 }, scanned)
        end)
    end)
end)
