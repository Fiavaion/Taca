local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local State = require("spec.support.engine.state")

describe("AiAdapter", function()
    local engine, ai, lifecycle, world, events, logLines

    local function listener()
        return {
            started = function(card)
                events[#events + 1] = { "started", card }
            end,
            stopped = function(info)
                events[#events + 1] = { "stopped", info }
            end,
        }
    end

    local function tractor(id, name)
        return State.vehicle({ id = id, name = name or ("Tractor " .. id) })
    end

    before_each(function()
        Load.groups({ "core", "engine" })
        logLines = Load.captureLog("info")
        FakeEngine.install()
        world = State.install()
        engine = Taca.Engine.new()
        local groups
        groups, lifecycle = Taca.AiAdapter.new(engine)
        ai = groups.ai
        events = {}
    end)

    after_each(FakeEngine.uninstall)

    describe("activeJobs", function()
        it("lists the farm's running jobs with vehicle, kind, field and worker", function()
            world:addField({ id = 7, farmId = 1, x = 700, z = 700 })
            local seeder = tractor("t1", "Fendt 942 Vario")
            world:startJob({ vehicle = seeder, target = { x = 705, z = 690 } })
            world:startJob({ vehicle = tractor("t2"), type = "GOTO", target = { x = 0, z = 0 } })
            world:startJob({ vehicle = tractor("t3"), type = "DELIVER" })

            local jobs = ai.activeJobs()
            assert.equals(3, #jobs)
            assert.same({
                jobId = 1,
                vehicleId = "t1",
                vehicleName = "Fendt 942 Vario",
                kind = "fieldwork",
                fieldId = 7,
                fieldName = "7",
                helperName = "Worker 1",
            }, jobs[1])
            assert.equals("goto", jobs[2].kind)
            assert.is_nil(jobs[2].fieldId)
            assert.equals("deliver", jobs[3].kind)
        end)

        it("names every base job type and calls the rest other", function()
            world:startJob({ vehicle = tractor("a"), type = "LOAD_AND_DELIVER" })
            world:startJob({ vehicle = tractor("b"), type = "CONVEYOR" })
            local modJob = world:startJob({ vehicle = tractor("c") })
            modJob.jobTypeIndex = 99
            local kinds = {}
            for _, job in ipairs(ai.activeJobs()) do
                kinds[#kinds + 1] = job.kind
            end
            assert.same({ "deliver", "conveyor", "other" }, kinds)
        end)

        -- Courseplay registers its job classes with the game's job type manager and starts
        -- them with the game's own start event, so they sit in the same list with a type
        -- index the base game has no name for.
        it("lists a job of a type another mod registered, with its vehicle (CMP-2)", function()
            local registered = world:startJob({ vehicle = tractor("cp1", "Fendt 942 Vario") })
            registered.jobTypeIndex = 40
            local untyped = world:startJob({ vehicle = tractor("cp2") })
            untyped.jobTypeIndex = nil
            local jobs = ai.activeJobs()
            assert.equals(2, #jobs)
            assert.equals("other", jobs[1].kind)
            assert.equals("cp1", jobs[1].vehicleId)
            assert.equals("Fendt 942 Vario", jobs[1].vehicleName)
            assert.equals("other", jobs[2].kind)
            assert.equals("cp2", jobs[2].vehicleId)
        end)

        it("leaves out other farms' jobs and a stopped job the game has not removed yet", function()
            world:startJob({ vehicle = tractor("mine") })
            world:startJob({ vehicle = tractor("theirs"), farmId = 2 })
            local done = world:startJob({ vehicle = tractor("done") })
            world:failJob(done, "AIMessageSuccessFinishedJob")
            assert.equals(3, #world.aiSystem.activeJobs)
            local jobs = ai.activeJobs()
            assert.equals(1, #jobs)
            assert.equals("mine", jobs[1].vehicleId)
        end)

        it("degrades instead of throwing when the game lacks a method", function()
            local job = world:startJob({ vehicle = tractor("t") })
            job.vehicleParameter = nil
            job.getHelperName = function()
                error("no helper")
            end
            local jobs = ai.activeJobs()
            assert.equals(1, #jobs)
            assert.is_nil(jobs[1].vehicleId)
            assert.equals("", jobs[1].vehicleName)
            assert.is_nil(jobs[1].helperName)

            world.aiSystem.getActiveJobs = nil
            assert.same({}, ai.activeJobs())
            FakeEngine.mission.aiSystem = nil
            assert.same({}, ai.activeJobs())
        end)
    end)

    describe("events", function()
        it("reports a start and a stop, with the reason, from the game's messages", function()
            ai.subscribe(listener())
            local seeder = tractor("t1", "Fendt 942 Vario")
            local job = world:startJob({ vehicle = seeder })
            world:failJob(job, "AIMessageErrorOutOfFill")

            assert.equals(2, #events)
            assert.equals("started", events[1][1])
            assert.equals("t1", events[1][2].vehicleId)
            assert.same({
                "stopped",
                {
                    jobId = job.jobId,
                    vehicleId = "t1",
                    vehicleName = "Fendt 942 Vario",
                    reasonClass = "out_of_fill",
                },
            }, events[2])
            assert.truthy(logLines[1]:find("INFO", 1, true))
            assert.truthy(logLines[1]:find("AI_JOB_STOPPED", 1, true))
        end)

        it("tells a finished job from a stopped one", function()
            ai.subscribe(listener())
            local job = world:startJob({ vehicle = tractor("t") })
            world:failJob(job, "AIMessageSuccessFinishedJob")
            assert.equals("finished", events[2][2].reasonClass)
        end)

        it("maps every message class the game registers", function()
            local expected = {
                ERROR_BLOCKED_BY_OBJECT = "blocked",
                ERROR_COULD_NOT_PREPARE = "unknown",
                ERROR_FIELD_NOT_OWNED = "unknown",
                ERROR_FIELD_NOT_READY = "field_not_ready",
                ERROR_GRAINTANK_IS_FULL = "tank_full",
                ERROR_IMPLEMENT_WRONG_WAY = "unknown",
                ERROR_LOADING_STATION_DELETED = "unknown",
                ERROR_NO_FIELD_FOUND = "unknown",
                ERROR_NO_PALLETS_LOADED = "unknown",
                ERROR_NO_VALID_FILLTYPE_LOADED = "out_of_fill",
                ERROR_NO_VINE_FOUND = "unknown",
                ERROR_NOT_REACHABLE = "blocked",
                ERROR_OUT_OF_FILL = "out_of_fill",
                ERROR_OUT_OF_FUEL = "out_of_fuel",
                ERROR_OUT_OF_MONEY = "out_of_money",
                ERROR_PALLETS_FULL = "unknown",
                ERROR_THRESHING_NOT_ALLOWED = "field_not_ready",
                ERROR_UNKNOWN = "unknown",
                ERROR_UNLOADING_STATION_DELETED = "unknown",
                ERROR_UNLOADINGSTATION_FULL = "unknown",
                ERROR_WRONG_SEASON = "field_not_ready",
                ERROR_VEHICLE_BROKEN = "vehicle_broken",
                ERROR_VEHICLE_DELETED = "unknown",
                ERROR_VINEYARD_NOT_SUPPORTED = "unknown",
                SUCCESS_FINISHED_JOB = "finished",
                SUCCESS_SILO_EMPTY = "finished",
                SUCCESS_STOPPED_BY_USER = "stopped_by_user",
            }
            ai.subscribe(listener())
            local seen = 0
            for _, entry in ipairs(State.MESSAGES) do
                events = {}
                local job = world:startJob({ vehicle = tractor(entry[1]) })
                world:failJob(job, entry[2])
                assert.equals(expected[entry[1]], events[2][2].reasonClass, entry[2])
                seen = seen + 1
            end
            assert.equals(27, seen)
            assert.same(expected, Taca.AiAdapter.REASONS)
        end)

        it("calls a stop with no message, or a mod's own message, unknown", function()
            ai.subscribe(listener())
            local job = world:startJob({ vehicle = tractor("a") })
            world:failJob(job, nil)
            assert.equals("unknown", events[2][2].reasonClass)
            local other = world:startJob({ vehicle = tractor("b") })
            world.aiSystem:stopJob(other, { getType = function() end })
            assert.equals("unknown", events[4][2].reasonClass)
        end)

        it("names the vehicle from the start when the stop can no longer resolve it", function()
            ai.subscribe(listener())
            local job = world:startJob({ vehicle = tractor("t", "Deutz") })
            job.vehicleParameter.vehicle = nil
            world:failJob(job, "AIMessageErrorOutOfFuel")
            assert.equals("t", events[2][2].vehicleId)
            assert.equals("Deutz", events[2][2].vehicleName)
        end)

        it("ignores other farms and stops after unsubscribe", function()
            ai.subscribe(listener())
            local theirs = world:startJob({ vehicle = tractor("x"), farmId = 2 })
            world:failJob(theirs, "AIMessageErrorOutOfFill")
            assert.same({}, events)
            ai.unsubscribe()
            world:failJob(world:startJob({ vehicle = tractor("y") }), "AIMessageErrorOutOfFill")
            assert.same({}, events)
        end)

        it("subscribes to the game once however often it is asked", function()
            ai.subscribe(listener())
            ai.subscribe(listener())
            assert.equals(2, #FakeEngine.messages.subscribers)
        end)
    end)

    describe("polling fallback", function()
        it("polls once a second when the stop message is missing", function()
            MessageType.AI_JOB_STOPPED = nil
            local job = world:startJob({ vehicle = tractor("t1", "Fendt") })
            ai.subscribe(listener())
            assert.truthy(logLines[1]:find("polling", 1, true))

            world:failJob(job, "AIMessageErrorOutOfFill")
            world:tick()
            local fresh = world:startJob({ vehicle = tractor("t2") })
            lifecycle.update(500)
            assert.same({}, events)
            lifecycle.update(500)
            assert.equals(2, #events)
            assert.same({
                "stopped",
                {
                    jobId = job.jobId,
                    vehicleId = "t1",
                    vehicleName = "Fendt",
                    reasonClass = "unknown",
                },
            }, events[1])
            assert.equals("started", events[2][1])
            assert.equals(fresh.jobId, events[2][2].jobId)
            lifecycle.update(1000)
            assert.equals(2, #events)
        end)

        it("polls when the message centre is missing too", function()
            FakeEngine.uninstall()
            FakeEngine.install()
            world = State.install()
            _G.g_messageCenter = nil
            ai.subscribe(listener())
            local job = world:startJob({ vehicle = tractor("t") })
            lifecycle.update(1000)
            assert.equals(job.jobId, events[1][2].jobId)
        end)

        it("forgets its route on stop", function()
            MessageType.AI_JOB_STOPPED = nil
            ai.subscribe(listener())
            lifecycle.stop()
            world:startJob({ vehicle = tractor("t") })
            lifecycle.update(1000)
            assert.same({}, events)
        end)
    end)

    describe("stopJob", function()
        it("stops the right one of three jobs, as the player dismissing it", function()
            ai.subscribe(listener())
            world:startJob({ vehicle = tractor("a") })
            local middle = world:startJob({ vehicle = tractor("b") })
            world:startJob({ vehicle = tractor("c") })
            events = {}

            assert.same({ true }, { ai.stopJob(middle.jobId) })
            assert.equals(1, #world.aiSystem.stopped)
            assert.equals(middle, world.aiSystem.stopped[1].job)
            assert.same({
                "stopped",
                {
                    jobId = middle.jobId,
                    vehicleId = "b",
                    vehicleName = "Tractor b",
                    reasonClass = "stopped_by_user",
                },
            }, events[1])
            world:tick()
            local left = {}
            for _, job in ipairs(ai.activeJobs()) do
                left[#left + 1] = job.vehicleId
            end
            assert.same({ "a", "c" }, left)
        end)

        it("refuses a job that is not running for this farm", function()
            local done = world:startJob({ vehicle = tractor("a") })
            world:failJob(done, "AIMessageSuccessFinishedJob")
            local theirs = world:startJob({ vehicle = tractor("b"), farmId = 2 })
            assert.same({ false, "no_job" }, { ai.stopJob(999) })
            assert.same({ false, "no_job" }, { ai.stopJob(done.jobId) })
            assert.same({ false, "no_job" }, { ai.stopJob(theirs.jobId) })
            assert.equals(1, #world.aiSystem.stopped)
        end)

        it("degrades when the game lacks the stop call", function()
            local job = world:startJob({ vehicle = tractor("a") })
            world.aiSystem.stopJob = nil
            assert.same({ false, "not_supported" }, { ai.stopJob(job.jobId) })
        end)
    end)

    it("keeps remote start off until spike S8 passes", function()
        world:addField({ id = 1, farmId = 1 })
        tractor("t")
        assert.is_false(ai.canSendToField())
        assert.same({ false, "not_supported" }, { ai.sendToField("t", 1) })
        assert.equals(0, #world.aiSystem.activeJobs)
    end)

    it("feeds the jobs and attention models (M3)", function()
        local jobs = Taca.JobsModel.new()
        local attention = Taca.AttentionModel.new()
        ai.subscribe({
            started = function(card)
                jobs:started(card, 0)
                attention:workerStarted(card)
            end,
            stopped = function(info)
                jobs:stopped(info.jobId)
                attention:workerStopped(info, 0)
            end,
        })
        local seeder = world:startJob({ vehicle = tractor("t1", "Fendt 942 Vario") })
        local harvester = world:startJob({ vehicle = tractor("h1", "Claas Lexion") })
        jobs:sync(ai.activeJobs(), 0)
        assert.equals(2, jobs:count())

        world:failJob(seeder, "AIMessageErrorOutOfFill")
        world:failJob(harvester, "AIMessageSuccessFinishedJob")
        assert.equals(0, jobs:count())
        local items = attention:items()
        assert.equals(1, #items)
        assert.equals("attn.worker.out_of_fill", items[1].stringId)
        assert.same({ vehicle = "Fendt 942" }, items[1].args)
    end)
end)
