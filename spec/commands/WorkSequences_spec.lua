local Helper = require("spec.commands.helper")

describe("WorkSequences", function()
    local h, world, vehicle

    local FRAME_MS = 100

    before_each(function()
        -- The real rate limit, so a sequence copes with it as it must in the game.
        h = Helper.new({ minIntervalMs = 250 })
        world = h.world
        vehicle = h.tractor()
    end)

    local function expectFail(reason, result)
        assert.is_false(result.ok)
        assert.equals(reason, result.reason)
    end

    local function seeder(def)
        local spec = {
            id = "s1",
            name = "Seeder",
            kind = "seeder",
            canFold = true,
            workKph = 15,
        }
        for key, value in pairs(def or {}) do
            spec[key] = value
        end
        return world:addTool("t1", spec)
    end

    local function lastFinish()
        return h.finished[#h.finished]
    end

    local function setpoint()
        return h.services.speed:signedKph()
    end

    -- PRD §8 M2: "Start work" on a tractor with a folding seeder ends with the tool unfolded,
    -- lowered and on, at work speed, with steering assist engaged. "Stop work" reverses it.
    describe("M2 acceptance", function()
        local tool

        before_each(function()
            tool = seeder()
            world.foldDelayMs = 3000
        end)

        it("Start work gets a folding seeder ready and driving", function()
            assert.is_true(h.run("work.start").ok)
            assert.same(
                { id = "work.start", index = 1, count = 5, label = "seq.step.unfold" },
                h.services.sequencer:status()
            )
            assert.is_true(tool.folding)

            h.settle(FRAME_MS, 10000)

            assert.is_true(tool.unfolded)
            assert.is_false(tool.folding)
            assert.is_true(tool.lowered)
            assert.is_true(tool.on)
            assert.equals(15, setpoint())
            assert.is_true(vehicle.assistActive)
            assert.same({
                id = "work.start",
                ok = true,
                index = 5,
                count = 5,
                cancelled = false,
            }, lastFinish())
        end)

        it("waits for the fold before lowering", function()
            h.run("work.start")
            h.tick(2900)
            assert.is_false(tool.lowered)
            h.tick(100)
            h.tick(FRAME_MS)
            assert.is_true(tool.lowered)
        end)

        it("Stop work reverses it", function()
            h.run("work.start")
            h.settle(FRAME_MS, 10000)
            world:vehicle().speedKph = 15
            h.tick(1000)

            assert.is_true(h.run("work.stop").ok)
            h.settle(FRAME_MS, 10000)

            assert.is_false(vehicle.assistActive)
            assert.equals(0, setpoint())
            assert.equals(0, vehicle.speedKph)
            assert.is_false(tool.on)
            assert.is_false(tool.lowered)
            assert.is_false(tool.unfolded)
            assert.is_false(tool.folding)
            local finish = lastFinish()
            assert.equals("work.stop", finish.id)
            assert.is_true(finish.ok)
            assert.is_false(finish.cancelled)
        end)

        it("Stop work runs its steps in reverse order", function()
            h.run("work.start")
            h.settle(FRAME_MS, 10000)
            h.tick(1000)
            world:clearCalls()
            h.run("work.stop")
            h.settle(FRAME_MS, 10000)
            assert.same({
                "assist.setSteer",
                "vehicle.stop",
                "tool.setOn",
                "tool.setLowered",
                "tool.setUnfolded",
            }, world:callNames())
        end)

        it("a forced failure stops the sequence and names the step", function()
            world.blocked.power = "empty"
            h.run("work.start")
            h.settle(FRAME_MS, 10000)
            local finish = lastFinish()
            assert.is_false(finish.ok)
            assert.equals("empty", finish.reason)
            assert.equals("seq.step.power", finish.failedLabel)
            assert.equals(3, finish.index)
            assert.equals("Turn the tool on", Taca.Strings.label(finish.failedLabel))
            -- Nothing after the failed step ran.
            assert.equals(0, setpoint())
            assert.is_false(vehicle.assistActive)
            assert.is_false(h.services.sequencer:isRunning())
        end)

        it("a fold that never finishes times out on its step", function()
            world.foldDelayMs = 60000
            h.run("work.start")
            h.settle(1000, 40000)
            assert.equals("timeout", lastFinish().reason)
            assert.equals("seq.step.unfold", lastFinish().failedLabel)
        end)
    end)

    describe("Stop always wins (CTL-3)", function()
        before_each(function()
            seeder()
            world.foldDelayMs = 3000
        end)

        it("vehicle.stop during a running sequence cancels it", function()
            h.run("work.start")
            h.tick(FRAME_MS)
            assert.is_true(h.run("vehicle.stop", nil, "mouse").ok)
            assert.is_false(h.services.sequencer:isRunning())
            assert.is_true(lastFinish().cancelled)
            h.settle(FRAME_MS, 5000)
            assert.is_false(world:tool("t1", "s1").lowered)
            assert.equals(0, setpoint())
        end)

        it("vehicle.stop with a worker driving stops the worker", function()
            h.run("assist.worker", { on = true })
            assert.is_true(vehicle.workerActive)
            assert.is_true(h.run("vehicle.stop").ok)
            assert.is_false(vehicle.workerActive)
        end)
    end)

    describe("steps fit the tools attached now", function()
        it("skips unfolding for a tool that does not fold", function()
            seeder({ canFold = false })
            h.run("work.start")
            h.settle(FRAME_MS, 5000)
            assert.is_nil(world:lastCall("tool.setUnfolded"))
            assert.is_true(world:tool("t1", "s1").lowered)
            assert.is_true(lastFinish().ok)
        end)

        it("skips steps that are already done", function()
            seeder({ unfolded = true, lowered = true })
            h.run("work.start")
            h.settle(FRAME_MS, 5000)
            assert.is_nil(world:lastCall("tool.setUnfolded"))
            assert.is_nil(world:lastCall("tool.setLowered"))
            assert.is_true(world:tool("t1", "s1").on)
            assert.is_true(lastFinish().ok)
        end)

        it("skips the steering assist when the vehicle has none or it is on", function()
            seeder({ canFold = false })
            vehicle.assistAvailable = false
            h.run("work.start")
            h.settle(FRAME_MS, 5000)
            assert.is_true(lastFinish().ok)
            assert.is_nil(world:lastCall("assist.setSteer"))
        end)

        it("drives at the lowest work speed of the attached tools", function()
            seeder({ canFold = false, workKph = 15 })
            world:addTool("t1", { id = "x2", workKph = 9 })
            h.run("work.start")
            h.settle(FRAME_MS, 5000)
            assert.equals(9, setpoint())
        end)

        it("falls back to 10 km/h when no tool names a work speed", function()
            seeder({ canFold = false, workKph = false })
            h.run("work.start")
            h.settle(FRAME_MS, 5000)
            assert.equals(10, setpoint())
        end)

        it("handles every capable tool, not only the selected one", function()
            seeder()
            world:addTool("t1", { id = "x2", canFold = true })
            world.foldDelayMs = 1000
            h.run("work.start")
            h.settle(FRAME_MS, 10000)
            for _, id in ipairs({ "s1", "x2" }) do
                local tool = world:tool("t1", id)
                assert.is_true(tool.unfolded and tool.lowered and tool.on, id)
            end
        end)

        it("Stop work skips what is not running", function()
            seeder({ canFold = false })
            h.run("work.stop")
            h.settle(FRAME_MS, 5000)
            assert.is_true(lastFinish().ok)
            assert.same({ "vehicle.stop" }, world:callNames("vehicle.stop"))
            assert.is_nil(world:lastCall("tool.setOn"))
            assert.is_nil(world:lastCall("assist.setSteer"))
        end)
    end)

    describe("canRun", function()
        it("says no_tool with nothing attached", function()
            expectFail("no_tool", h.run("work.start"))
            expectFail("no_tool", h.run("work.stop"))
        end)

        it("says busy while a sequence runs", function()
            seeder()
            world.foldDelayMs = 3000
            h.run("work.start")
            h.tick(300)
            expectFail("busy", h.run("work.stop"))
            expectFail("busy", h.run("work.start"))
        end)

        it("says worker_active when a worker drives", function()
            seeder()
            h.run("assist.worker", { on = true })
            expectFail("worker_active", h.run("work.start"))
        end)

        it("is a vehicle command", function()
            world:leave()
            expectFail("wrong_context", h.run("work.start"))
        end)
    end)

    describe("strings", function()
        it(
            "has a label of at most 4 words and a speak variant for every step and outcome",
            function()
                local ids = {
                    "seq.step.unfold",
                    "seq.step.lower",
                    "seq.step.power",
                    "seq.step.speed",
                    "seq.step.assist",
                    "seq.step.assistoff",
                    "seq.step.stop",
                    "seq.step.poweroff",
                    "seq.step.raise",
                    "seq.step.fold",
                    "seq.done.start",
                    "seq.done.stop",
                    "seq.failed",
                }
                for _, id in ipairs(ids) do
                    local entry = Taca.Strings.TABLES.en[id]
                    assert.is_not_nil(entry, id)
                    assert.is_true(Taca.Util.wordCount(entry.label) <= 4, id)
                    assert.is_true(#entry.speak > 0, id)
                end
            end
        )

        it("labels every step the sequences build", function()
            seeder()
            local state = h.services.state()
            local steps = {}
            for _, step in ipairs(Taca.WorkSequences.startSteps(state)) do
                steps[#steps + 1] = step
            end
            for _, step in ipairs(Taca.WorkSequences.stopSteps(state)) do
                steps[#steps + 1] = step
            end
            for _, step in ipairs(steps) do
                assert.is_true(Taca.Strings.has(step.label), step.label)
                assert.is_not_nil(h.reg:get(step.command), step.command)
            end
        end)

        it("names the failed step in plain words", function()
            assert.equals(
                "Stopped at: Turn the tool on",
                Taca.Strings.label("seq.failed", { step = Taca.Strings.label("seq.step.power") })
            )
        end)
    end)
end)
