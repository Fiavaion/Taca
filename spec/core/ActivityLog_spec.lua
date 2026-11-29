local Load = require("spec.support.load")

describe("ActivityLog", function()
    local log, logLines

    local function entry(stringId, vehicleId, extra)
        local out = {
            kind = "enter",
            stringId = stringId,
            args = { vehicle = "Fendt" },
            vehicleId = vehicleId,
        }
        for key, value in pairs(extra or {}) do
            out[key] = value
        end
        return out
    end

    before_each(function()
        Load.core()
        logLines = Load.captureLog("debug")
        log = Taca.ActivityLog.new({ capacity = 5 })
    end)

    describe("add and last", function()
        it("lists the newest entry first with its time", function()
            log:add(entry("act.entered", "v1"), 3, 480)
            log:add(entry("act.work.start", "v1", { kind = "work" }), 3, 490)
            local last = log:last(5)
            assert.equals(2, #last)
            assert.equals("act.work.start", last[1].stringId)
            assert.equals("work", last[1].kind)
            assert.equals(3, last[1].day)
            assert.equals(490, last[1].minute)
            assert.equals("act.entered", last[2].stringId)
            assert.same({ vehicle = "Fendt" }, last[2].args)
            assert.equals("v1", last[2].vehicleId)
        end)

        it("returns at most n entries, and none for a bad n", function()
            for index = 1, 4 do
                log:add(entry("act." .. index, "v" .. index), 1, index)
            end
            assert.equals(3, #log:last(3))
            assert.equals("act.4", log:last(3)[1].stringId)
            assert.equals("act.2", log:last(3)[3].stringId)
            assert.equals(4, #log:last(10))
            assert.same({}, log:last(0))
            assert.same({}, log:last(nil))
            assert.same({}, log:last("3"))
        end)

        it("returns copies", function()
            log:add(entry("act.entered", "v1"), 1, 1)
            local first = log:last(1)
            first[1].stringId = "changed"
            first[1].args.vehicle = "changed"
            assert.equals("act.entered", log:last(1)[1].stringId)
            assert.equals("Fendt", log:last(1)[1].args.vehicle)
        end)

        it("copies the arguments it is given", function()
            local args = { vehicle = "A" }
            log:add({ stringId = "act.entered", args = args }, 1, 1)
            args.vehicle = "B"
            assert.equals("A", log:last(1)[1].args.vehicle)
        end)

        it("drops argument values that are not plain data", function()
            log:add(
                { stringId = "x", args = { a = "s", b = 2, c = true, d = {}, e = function() end } },
                1,
                1
            )
            assert.same({ a = "s", b = 2, c = true }, log:last(1)[1].args)
        end)

        it("refuses an entry with no string id or a time that is not a number", function()
            assert.is_false(log:add(nil, 1, 1))
            assert.is_false(log:add({}, 1, 1))
            assert.is_false(log:add({ stringId = "" }, 1, 1))
            assert.is_false(log:add({ stringId = 4 }, 1, 1))
            assert.is_false(log:add({ stringId = "x" }, nil, 1))
            assert.is_false(log:add({ stringId = "x" }, 1, "noon"))
            assert.equals(0, log:count())
        end)

        it("gives an entry with no kind the kind 'other'", function()
            log:add({ stringId = "x" }, 1, 1)
            assert.equals("other", log:last(1)[1].kind)
        end)
    end)

    describe("collapsing repeats", function()
        it(
            "merges the same action on the same vehicle on the same day and updates the time",
            function()
                log:add(entry("act.entered", "v1"), 2, 100)
                log:add(entry("act.entered", "v1"), 2, 130)
                assert.equals(1, log:count())
                assert.equals(130, log:last(1)[1].minute)
            end
        )

        it("keeps both when the vehicle differs", function()
            log:add(entry("act.entered", "v1"), 2, 100)
            log:add(entry("act.entered", "v2"), 2, 101)
            assert.equals(2, log:count())
        end)

        it("keeps both when the action differs", function()
            log:add(entry("act.entered", "v1"), 2, 100)
            log:add(entry("act.work.start", "v1"), 2, 101)
            assert.equals(2, log:count())
        end)

        it("keeps both on different days", function()
            log:add(entry("act.entered", "v1"), 2, 1400)
            log:add(entry("act.entered", "v1"), 3, 10)
            assert.equals(2, log:count())
        end)

        it("only merges with the newest entry", function()
            log:add(entry("act.entered", "v1"), 2, 100)
            log:add(entry("act.work.start", "v1"), 2, 101)
            log:add(entry("act.entered", "v1"), 2, 102)
            assert.equals(3, log:count())
        end)

        it("merges entries with no vehicle", function()
            log:add({ stringId = "act.saved" }, 2, 100)
            log:add({ stringId = "act.saved" }, 2, 200)
            assert.equals(1, log:count())
        end)
    end)

    describe("capacity", function()
        it("drops the oldest entries first", function()
            for index = 1, 8 do
                log:add(entry("act." .. index, nil), 1, index)
            end
            assert.equals(5, log:count())
            local last = log:last(10)
            assert.equals("act.8", last[1].stringId)
            assert.equals("act.4", last[5].stringId)
        end)

        it("defaults to 50", function()
            local big = Taca.ActivityLog.new()
            for index = 1, 60 do
                big:add({ stringId = "act." .. index }, 1, index)
            end
            assert.equals(50, big:count())
        end)

        it("falls back to the default for a bad capacity", function()
            local other = Taca.ActivityLog.new({ capacity = 0 })
            for index = 1, 60 do
                other:add({ stringId = "act." .. index }, 1, index)
            end
            assert.equals(50, other:count())
        end)
    end)

    describe("lastVehicleId (FLT-5)", function()
        it("is nil when empty or when no entry names a vehicle", function()
            assert.is_nil(log:lastVehicleId())
            log:add({ stringId = "act.saved" }, 1, 1)
            assert.is_nil(log:lastVehicleId())
        end)

        it("is the newest entry's vehicle, skipping entries without one", function()
            log:add(entry("act.entered", "v1"), 1, 1)
            log:add(entry("act.entered", "v2"), 1, 2)
            log:add({ stringId = "act.saved" }, 1, 3)
            assert.equals("v2", log:lastVehicleId())
        end)
    end)

    describe("serialize and restore (FLT-6)", function()
        it("round-trips in order", function()
            log:add(entry("act.entered", "v1"), 1, 10)
            log:add(entry("act.work.start", "v1", { kind = "work" }), 1, 20)
            local saved = log:serialize()
            assert.equals("act.entered", saved.entries[1].stringId)
            local again = Taca.ActivityLog.new({ capacity = 5 })
            again:restore(saved)
            assert.same(log:last(5), again:last(5))
            assert.equals("v1", again:lastVehicleId())
        end)

        it("writes only plain data", function()
            log:add(entry("act.entered", "v1"), 1, 10)
            local saved = log:serialize()
            saved.entries[1].args.vehicle = "changed"
            assert.equals("Fendt", log:last(1)[1].args.vehicle)
        end)

        it("replaces earlier entries", function()
            log:add(entry("act.entered", "v1"), 1, 10)
            log:restore({ entries = {} })
            assert.equals(0, log:count())
        end)

        it("keeps the newest entries when the saved log is longer than the capacity", function()
            local saved = { entries = {} }
            for index = 1, 9 do
                saved.entries[index] = { stringId = "act." .. index, day = 1, minute = index }
            end
            log:restore(saved)
            assert.equals(5, log:count())
            assert.equals("act.9", log:last(1)[1].stringId)
            assert.equals("act.5", log:last(5)[5].stringId)
        end)

        it("fills in missing fields and drops entries it cannot use, with one warning", function()
            log:restore({
                entries = {
                    { stringId = "act.ok" },
                    {
                        stringId = "act.args",
                        args = { a = 1, b = {} },
                        vehicleId = 5,
                        day = "x",
                        kind = 3,
                    },
                    { day = 1 },
                    { stringId = "" },
                    "junk",
                    9,
                },
            })
            assert.equals(2, log:count())
            local last = log:last(2)
            assert.same({ a = 1 }, last[1].args)
            assert.is_nil(last[1].vehicleId)
            assert.equals(0, last[1].day)
            assert.equals("other", last[1].kind)
            assert.equals(0, last[2].minute)
            assert.equals(1, #logLines)
            assert.is_truthy(logLines[1]:find("%[Taca%] WARN ActivityLog"))
        end)

        it("restores from nothing or the wrong type without throwing or warning", function()
            for _, junk in ipairs({ "x", 3, true, {}, { entries = "x" }, { entries = 4 } }) do
                log:restore(junk)
                assert.equals(0, log:count())
            end
            log:restore(nil)
            assert.equals(0, log:count())
            assert.equals(0, #logLines)
        end)
    end)

    describe("fromResult", function()
        local function ok(id)
            return { id = id, ok = true, source = "wheel", nowMs = 5 }
        end

        local state = { vehicle = { id = "v7", workerActive = false } }

        it("maps vehicle changes to 'entered'", function()
            for _, id in ipairs({ "fleet.enter", "fleet.next", "fleet.prev" }) do
                local made = Taca.ActivityLog.fromResult(ok(id), state, "Fendt 942")
                assert.equals("act.entered", made.stringId)
                assert.equals("enter", made.kind)
                assert.same({ vehicle = "Fendt 942" }, made.args)
                assert.equals("v7", made.vehicleId)
            end
        end)

        it("maps work and attach and save", function()
            assert.equals(
                "act.work.start",
                Taca.ActivityLog.fromResult(ok("work.start"), state, "A").stringId
            )
            assert.equals(
                "act.work.stop",
                Taca.ActivityLog.fromResult(ok("work.stop"), state, "A").stringId
            )
            assert.equals(
                "act.attach",
                Taca.ActivityLog.fromResult(ok("tool.attach"), state, "A").stringId
            )
            assert.equals(
                "act.saved",
                Taca.ActivityLog.fromResult(ok("game.save"), state, "A").stringId
            )
        end)

        it("decides worker start or stop from the state before the command", function()
            local idle = { vehicle = { id = "v1", workerActive = false } }
            local busy = { vehicle = { id = "v1", workerActive = true } }
            assert.equals(
                "act.worker.start",
                Taca.ActivityLog.fromResult(ok("assist.worker"), idle, "A").stringId
            )
            assert.equals(
                "act.worker.stop",
                Taca.ActivityLog.fromResult(ok("assist.worker"), busy, "A").stringId
            )
            assert.equals(
                "act.worker.start",
                Taca.ActivityLog.fromResult(ok("assist.worker"), { vehicle = { id = "v1" } }, "A").stringId
            )
            assert.equals(
                "worker",
                Taca.ActivityLog.fromResult(ok("assist.worker"), idle, "A").kind
            )
        end)

        it("ignores failed results and other commands", function()
            local failed = { id = "work.start", ok = false, reason = "no_tool" }
            assert.is_nil(Taca.ActivityLog.fromResult(failed, state, "A"))
            assert.is_nil(Taca.ActivityLog.fromResult(ok("vehicle.lights"), state, "A"))
            assert.is_nil(Taca.ActivityLog.fromResult(ok("fleet.leave"), state, "A"))
            assert.is_nil(Taca.ActivityLog.fromResult({ id = "work.start" }, state, "A"))
        end)

        it("copes with no state or no vehicle", function()
            local made = Taca.ActivityLog.fromResult(ok("game.save"), nil, nil)
            assert.equals("act.saved", made.stringId)
            assert.is_nil(made.vehicleId)
            assert.is_nil(Taca.ActivityLog.fromResult(nil, state, "A"))
            assert.is_nil(Taca.ActivityLog.fromResult("x", state, "A"))
            assert.is_nil(
                Taca.ActivityLog.fromResult(ok("work.start"), { vehicle = false }, "A").vehicleId
            )
        end)

        it("makes entries that add accepts, and every id has text", function()
            local ids = {
                "fleet.enter",
                "work.start",
                "work.stop",
                "assist.worker",
                "tool.attach",
                "game.save",
            }
            for _, id in ipairs(ids) do
                local made = Taca.ActivityLog.fromResult(ok(id), state, "Fendt")
                assert.is_true(log:add(made, 1, 1))
                assert.is_true(Taca.Strings.has(made.stringId), made.stringId)
            end
            assert.is_true(Taca.Strings.has("act.worker.stop"))
        end)
    end)
end)
