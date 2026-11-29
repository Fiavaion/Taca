local Load = require("spec.support.load")

describe("Sequencer", function()
    local reg, seq, state, order, logLines, finished, heard

    local function register(id, run, canRun, repeatable)
        assert(reg:register({
            id = id,
            group = "test",
            icon = "icon",
            string = "cmd." .. id,
            context = "vehicle",
            canRun = canRun,
            run = run,
            repeatable = repeatable,
        }))
    end

    -- Things the game finishes later (folding, lowering) complete when their time is due.
    local function later(afterMs, fn)
        state.pending[#state.pending + 1] = { due = state.nowMs + afterMs, fn = fn }
    end

    local function tool(args)
        return state.vehicle.tools[args.index or 1]
    end

    local function advance(ms)
        state.nowMs = state.nowMs + ms
        local keep = {}
        for _, item in ipairs(state.pending) do
            if item.due <= state.nowMs then
                item.fn()
            else
                keep[#keep + 1] = item
            end
        end
        state.pending = keep
        seq:update(state)
    end

    local function newState()
        return {
            nowMs = 0,
            context = "vehicle",
            pending = {},
            vehicle = {
                speedKph = 0,
                assistAvailable = true,
                assistActive = false,
                blocked = false,
                tools = {
                    { unfolded = false, lowered = false, on = false },
                    { unfolded = false, lowered = false, on = false },
                },
            },
        }
    end

    local function registerCommands()
        register("tool.fold", function(_, args)
            order[#order + 1] = "fold" .. (args.index or 1)
            local target = tool(args)
            later(1000, function()
                target.unfolded = true
            end)
            return true
        end, function(_, args)
            if tool(args or {}).unfolded then
                return false, "already"
            end
            return true
        end)
        register("tool.lower", function(_, args)
            order[#order + 1] = "lower" .. (args.index or 1)
            local target = tool(args)
            later(500, function()
                target.lowered = true
            end)
            return true
        end, function()
            if state.vehicle.blocked then
                return false, "blocked"
            end
            return true
        end)
        register("tool.power", function(_, args)
            order[#order + 1] = "power" .. (args.index or 1)
            tool(args).on = true
            return true
        end)
        register("vehicle.speed", function(_, args)
            order[#order + 1] = "speed" .. args.kph
            state.vehicle.speedKph = args.kph
            return true
        end)
        register("assist.on", function()
            order[#order + 1] = "assist"
            state.vehicle.assistActive = true
            return true
        end, function()
            if not state.vehicle.assistAvailable then
                return false, "assist_unavailable"
            end
            return true
        end)
        register("vehicle.stop", function()
            order[#order + 1] = "stop"
            if state.vehicle.brakeBroken then
                return false, "engine_error"
            end
            return true
        end)
    end

    -- A 5-step chore like work.start: unfold, lower, power on, set speed, steering assist.
    local function defineWork()
        seq:define("work.start", function()
            return {
                {
                    command = "tool.fold",
                    waitFor = function()
                        return state.vehicle.tools[1].unfolded
                    end,
                    timeoutMs = 5000,
                    label = "seq.step.unfold",
                },
                {
                    command = "tool.lower",
                    waitFor = function()
                        return state.vehicle.tools[1].lowered
                    end,
                    timeoutMs = 5000,
                    label = "seq.step.lower",
                },
                {
                    command = "tool.power",
                    waitFor = function()
                        return state.vehicle.tools[1].on
                    end,
                    label = "seq.step.power",
                },
                {
                    command = "vehicle.speed",
                    args = { kph = 12 },
                    label = "seq.step.speed",
                },
                {
                    command = "assist.on",
                    skipIf = function()
                        return not state.vehicle.assistAvailable
                    end,
                    label = "seq.step.assist",
                },
            }
        end)
    end

    local function lastFinish()
        return finished[#finished]
    end

    before_each(function()
        Load.core()
        logLines = Load.captureLog("debug")
        reg = Taca.CommandRegistry.new({ minIntervalMs = 250 })
        seq = Taca.Sequencer.new(reg)
        state = newState()
        order = {}
        finished = {}
        heard = {}
        reg:onResult(function(result)
            heard[#heard + 1] = result
        end)
        seq:onFinish(function(result)
            finished[#finished + 1] = result
        end)
        registerCommands()
    end)

    describe("start", function()
        it("refuses an unknown id", function()
            assert.same({ false, "not_found" }, { seq:start("nope", state) })
            assert.is_false(seq:isRunning())
        end)

        it("refuses with no_tool when the builder gives an empty list or nil", function()
            seq:define("empty", function()
                return {}
            end)
            seq:define("nothing", function() end)
            assert.same({ false, "no_tool" }, { seq:start("empty", state) })
            assert.same({ false, "no_tool" }, { seq:start("nothing", state) })
            assert.is_false(seq:isRunning())
            assert.equals(0, #finished)
        end)

        it("reports engine_error, logs it and stays idle when the builder throws", function()
            seq:define("bad", function()
                error("builder boom")
            end)
            assert.same({ false, "engine_error" }, { seq:start("bad", state) })
            assert.is_false(seq:isRunning())
            assert.is_truthy(logLines[1]:find("%[Taca%] ERROR sequence bad builder threw"))
            defineWork()
            assert.is_true(seq:start("work.start", state))
        end)

        it("refuses with busy while a sequence runs, and leaves it alone", function()
            defineWork()
            assert.is_true(seq:start("work.start", state))
            assert.same({ false, "busy" }, { seq:start("work.start", state) })
            assert.equals(1, seq:status().index)
            assert.same({ "fold1" }, order)
        end)

        it("checks the id before busy", function()
            defineWork()
            seq:start("work.start", state)
            assert.same({ false, "not_found" }, { seq:start("nope", state) })
        end)

        it("dispatches the first step immediately, with source sequence", function()
            defineWork()
            assert.is_true(seq:start("work.start", state))
            assert.same({ "fold1" }, order)
            assert.equals("sequence", heard[1].source)
            assert.same(
                { id = "work.start", index = 1, count = 5, label = "seq.step.unfold" },
                seq:status()
            )
        end)

        it("calls the builder on every start so the steps fit the tools attached now", function()
            seq:define("each", function(current)
                local steps = {}
                for index = 1, #current.vehicle.tools do
                    steps[index] = {
                        command = "tool.power",
                        args = { index = index },
                        label = "seq.step.power",
                    }
                end
                return steps
            end)
            reg:setMinInterval(0)
            seq:start("each", state)
            assert.equals(2, #order)
            state.vehicle.tools[3] = { on = false }
            order = {}
            seq:start("each", state)
            assert.same({ "power1", "power2", "power3" }, order)
        end)

        it("replaces a definition that is defined again", function()
            seq:define("x", function()
                return { { command = "assist.on", label = "a" } }
            end)
            seq:define("x", function()
                return { { command = "vehicle.speed", args = { kph = 3 }, label = "b" } }
            end)
            seq:start("x", state)
            assert.same({ "speed3" }, order)
        end)

        it(
            "counts a sequence whose first step fails as started and reports it by onFinish",
            function()
                defineWork()
                state.vehicle.blocked = true
                state.vehicle.tools[1].unfolded = true
                assert.is_true(seq:start("work.start", state))
                assert.is_false(seq:isRunning())
                assert.equals(1, #finished)
                assert.equals("blocked", lastFinish().reason)
                assert.equals("seq.step.lower", lastFinish().failedLabel)
            end
        )
    end)

    describe("running a chore", function()
        it("walks all five steps, polling the waits, and finishes ok", function()
            defineWork()
            assert.is_true(seq:start("work.start", state))
            assert.equals(1, seq:status().index)

            advance(500)
            assert.equals(1, seq:status().index)
            assert.is_false(state.vehicle.tools[1].unfolded)

            advance(500)
            assert.is_true(state.vehicle.tools[1].unfolded)
            assert.same(
                { id = "work.start", index = 2, count = 5, label = "seq.step.lower" },
                seq:status()
            )
            assert.same({ "fold1", "lower1" }, order)

            advance(499)
            assert.equals(2, seq:status().index)

            advance(1)
            -- lowered, then power, speed and assist all complete in this one update
            assert.is_false(seq:isRunning())
            assert.is_nil(seq:status())
            assert.same({ "fold1", "lower1", "power1", "speed12", "assist" }, order)
            assert.is_true(state.vehicle.assistActive)
            assert.equals(12, state.vehicle.speedKph)

            assert.equals(1, #finished)
            assert.same({
                id = "work.start",
                ok = true,
                reason = nil,
                failedLabel = nil,
                index = 5,
                count = 5,
                cancelled = false,
            }, lastFinish())
        end)

        it("does nothing when idle", function()
            seq:update(state)
            advance(1000)
            assert.same({}, order)
            assert.same({}, heard)
            assert.equals(0, #finished)
        end)

        it("completes several instant steps within the start call", function()
            seq:define("quick", function()
                return {
                    { command = "tool.power", label = "a" },
                    { command = "vehicle.speed", args = { kph = 5 }, label = "b" },
                    { command = "assist.on", label = "c" },
                }
            end)
            assert.is_true(seq:start("quick", state))
            assert.is_false(seq:isRunning())
            assert.same({ "power1", "speed5", "assist" }, order)
            assert.is_true(lastFinish().ok)
            assert.equals(3, lastFinish().index)
        end)

        it("advances a wait that is already true in the same call", function()
            seq:define("ready", function()
                return {
                    {
                        command = "tool.power",
                        waitFor = function()
                            return state.vehicle.tools[1].on
                        end,
                        label = "a",
                    },
                    { command = "assist.on", label = "b" },
                }
            end)
            seq:start("ready", state)
            assert.is_false(seq:isRunning())
            assert.same({ "power1", "assist" }, order)
        end)

        it("can run again after it finished", function()
            seq:define("quick", function()
                return { { command = "vehicle.speed", args = { kph = 5 }, label = "b" } }
            end)
            assert.is_true(seq:start("quick", state))
            state.nowMs = 300
            assert.is_true(seq:start("quick", state))
            assert.equals(2, #finished)
        end)

        it("lets a finish listener start the next sequence", function()
            seq:define("one", function()
                return { { command = "vehicle.speed", args = { kph = 1 }, label = "a" } }
            end)
            seq:define("two", function()
                return {
                    {
                        command = "tool.fold",
                        waitFor = function()
                            return false
                        end,
                        label = "b",
                    },
                }
            end)
            local started
            seq:onFinish(function(result)
                if result.id == "one" then
                    started = { seq:start("two", state) }
                end
            end)
            seq:start("one", state)
            assert.same({ true }, started)
            assert.equals("two", seq:status().id)
        end)
    end)

    describe("a failed step", function()
        it("stops the sequence and names the step in plain words (M2)", function()
            defineWork()
            state.vehicle.blocked = true
            seq:start("work.start", state)
            advance(1000)
            assert.is_false(seq:isRunning())
            assert.same({ "fold1" }, order)
            assert.equals(1, #finished)
            assert.is_false(lastFinish().ok)
            assert.equals("blocked", lastFinish().reason)
            assert.equals("seq.step.lower", lastFinish().failedLabel)
            assert.equals(2, lastFinish().index)
            assert.equals(5, lastFinish().count)
            assert.is_false(lastFinish().cancelled)

            advance(5000)
            assert.same({ "fold1" }, order)
            assert.equals(1, #finished)
        end)

        it("reports the reason the step's own check gave", function()
            seq:define("assist", function()
                return { { command = "assist.on", label = "seq.step.assist" } }
            end)
            state.vehicle.assistAvailable = false
            seq:start("assist", state)
            assert.equals("assist_unavailable", lastFinish().reason)
            assert.equals("seq.step.assist", lastFinish().failedLabel)
        end)

        it("fails with the registry's reason for an unregistered command", function()
            seq:define("odd", function()
                return { { command = "no.such", label = "seq.step.odd" } }
            end)
            seq:start("odd", state)
            assert.equals("unknown_command", lastFinish().reason)
            assert.equals("seq.step.odd", lastFinish().failedLabel)
        end)

        it("fails with the run reason when a command's run returns false", function()
            register("tool.jam", function()
                return false, "empty"
            end)
            seq:define("jam", function()
                return { { command = "tool.jam", label = "seq.step.jam" } }
            end)
            seq:start("jam", state)
            assert.equals("empty", lastFinish().reason)
        end)

        it(
            "fails with engine_error when a command throws, and keeps the engine out of it",
            function()
                register("tool.boom", function()
                    error("kaboom")
                end)
                seq:define("boom", function()
                    return { { command = "tool.boom", label = "seq.step.boom" } }
                end)
                seq:start("boom", state)
                assert.equals("engine_error", lastFinish().reason)
                assert.equals("seq.step.boom", lastFinish().failedLabel)
            end
        )

        it("treats already as success and still polls the wait", function()
            defineWork()
            state.vehicle.tools[1].unfolded = true
            seq:start("work.start", state)
            -- fold said "already"; the wait is satisfied, so the lower step is running
            assert.same({ "lower1" }, order)
            assert.equals(2, seq:status().index)
            assert.is_true(heard[1].reason == "already" and not heard[1].ok)
        end)

        it("treats already from a run as success", function()
            register("tool.same", function()
                return false, "already"
            end)
            seq:define("same", function()
                return {
                    { command = "tool.same", label = "a" },
                    { command = "vehicle.speed", args = { kph = 2 }, label = "b" },
                }
            end)
            seq:start("same", state)
            assert.is_true(lastFinish().ok)
            assert.same({ "speed2" }, order)
        end)

        it("does not treat already as success for a wait that never turns true", function()
            seq:define("stuck", function()
                return {
                    {
                        command = "tool.fold",
                        waitFor = function()
                            return false
                        end,
                        timeoutMs = 100,
                        label = "seq.step.unfold",
                    },
                }
            end)
            state.vehicle.tools[1].unfolded = true
            seq:start("stuck", state)
            advance(100)
            assert.equals("timeout", lastFinish().reason)
        end)
    end)

    describe("timeouts", function()
        local function neverSequence(timeoutMs)
            seq:define("never", function()
                return {
                    {
                        command = "tool.power",
                        waitFor = function()
                            return false
                        end,
                        timeoutMs = timeoutMs,
                        label = "seq.step.power",
                    },
                    { command = "assist.on", label = "after" },
                }
            end)
        end

        it("fails at exactly timeoutMs after the dispatch, not before", function()
            neverSequence(1000)
            state.nowMs = 100
            seq:start("never", state)
            advance(999)
            assert.is_true(seq:isRunning())
            advance(1)
            assert.is_false(seq:isRunning())
            assert.equals("timeout", lastFinish().reason)
            assert.equals("seq.step.power", lastFinish().failedLabel)
            assert.equals(1, lastFinish().index)
            assert.same({ "power1" }, order)
        end)

        it("defaults to 15000 ms", function()
            neverSequence(nil)
            seq:start("never", state)
            advance(14999)
            assert.is_true(seq:isRunning())
            advance(1)
            assert.equals("timeout", lastFinish().reason)
        end)

        it("lets a wait that turns true on the boundary win", function()
            local ready = false
            seq:define("edge", function()
                return {
                    {
                        command = "tool.power",
                        waitFor = function()
                            return ready
                        end,
                        timeoutMs = 1000,
                        label = "a",
                    },
                }
            end)
            seq:start("edge", state)
            advance(999)
            ready = true
            advance(1)
            assert.is_true(lastFinish().ok)
        end)

        it("times each step from its own dispatch", function()
            local function never()
                return false
            end
            seq:define("two waits", function()
                return {
                    {
                        command = "tool.power",
                        waitFor = function(current)
                            return current.nowMs >= 1000
                        end,
                        timeoutMs = 5000,
                        label = "a",
                    },
                    { command = "assist.on", waitFor = never, timeoutMs = 5000, label = "b" },
                }
            end)
            seq:start("two waits", state)
            advance(1000)
            advance(4999)
            assert.is_true(seq:isRunning())
            advance(1)
            assert.equals("timeout", lastFinish().reason)
            assert.equals("b", lastFinish().failedLabel)
        end)
    end)

    describe("skipIf", function()
        it("skips a step entirely: not dispatched, not waited on", function()
            defineWork()
            state.vehicle.assistAvailable = false
            seq:start("work.start", state)
            advance(1000)
            advance(500)
            assert.same({ "fold1", "lower1", "power1", "speed12" }, order)
            assert.is_true(lastFinish().ok)
            assert.equals(5, lastFinish().index)
            assert.equals(5, lastFinish().count)
            assert.is_false(state.vehicle.assistActive)
        end)

        it("skips a first step and starts on the next", function()
            seq:define("skip", function()
                return {
                    {
                        command = "tool.fold",
                        skipIf = function()
                            return true
                        end,
                        waitFor = function()
                            return false
                        end,
                        label = "a",
                    },
                    { command = "vehicle.speed", args = { kph = 4 }, label = "b" },
                }
            end)
            seq:start("skip", state)
            assert.same({ "speed4" }, order)
            assert.is_true(lastFinish().ok)
        end)

        it("finishes ok when every step is skipped, dispatching nothing", function()
            seq:define("all", function()
                return {
                    {
                        command = "tool.power",
                        skipIf = function()
                            return true
                        end,
                        label = "a",
                    },
                    {
                        command = "assist.on",
                        skipIf = function()
                            return true
                        end,
                        label = "b",
                    },
                }
            end)
            assert.is_true(seq:start("all", state))
            assert.same({}, order)
            assert.same({}, heard)
            assert.is_true(lastFinish().ok)
            assert.equals(2, lastFinish().index)
        end)

        it(
            "passes the current state to skipIf and evaluates it when the step is reached",
            function()
                local seen
                seq:define("late", function()
                    return {
                        {
                            command = "tool.fold",
                            waitFor = function()
                                return state.vehicle.tools[1].unfolded
                            end,
                            label = "a",
                        },
                        {
                            command = "vehicle.speed",
                            args = { kph = 6 },
                            skipIf = function(current)
                                seen = current
                                return current.vehicle.tools[1].unfolded
                            end,
                            label = "b",
                        },
                    }
                end)
                seq:start("late", state)
                assert.is_nil(seen)
                advance(1000)
                assert.equals(state, seen)
                assert.same({ "fold1" }, order)
                assert.is_true(lastFinish().ok)
            end
        )

        it("fails with engine_error when skipIf throws", function()
            seq:define("badskip", function()
                return {
                    {
                        command = "tool.power",
                        skipIf = function()
                            error("skip boom")
                        end,
                        label = "seq.step.power",
                    },
                }
            end)
            seq:start("badskip", state)
            assert.equals("engine_error", lastFinish().reason)
            assert.equals("seq.step.power", lastFinish().failedLabel)
            assert.is_truthy(logLines[1]:find("%[Taca%] ERROR sequence badskip skipIf threw"))
            assert.same({}, order)
        end)
    end)

    describe("waitFor", function()
        it("fails with engine_error, logged, when waitFor throws", function()
            seq:define("badwait", function()
                return {
                    {
                        command = "tool.power",
                        waitFor = function()
                            error("wait boom")
                        end,
                        label = "seq.step.power",
                    },
                    { command = "assist.on", label = "b" },
                }
            end)
            seq:start("badwait", state)
            assert.is_false(seq:isRunning())
            assert.equals("engine_error", lastFinish().reason)
            assert.equals("seq.step.power", lastFinish().failedLabel)
            assert.is_truthy(logLines[1]:find("%[Taca%] ERROR sequence badwait waitFor threw"))
            assert.same({ "power1" }, order)
        end)

        it("fails with engine_error when waitFor throws on a later update", function()
            local calls = 0
            seq:define("laterwait", function()
                return {
                    {
                        command = "tool.power",
                        waitFor = function()
                            calls = calls + 1
                            if calls > 1 then
                                error("late boom")
                            end
                            return false
                        end,
                        label = "seq.step.power",
                    },
                }
            end)
            seq:start("laterwait", state)
            assert.is_true(seq:isRunning())
            advance(10)
            assert.equals("engine_error", lastFinish().reason)
        end)
    end)

    describe("same command used for several tools", function()
        local function twoPower(second)
            seq:define("two", function()
                return {
                    { command = "tool.power", args = { index = 1 }, label = "seq.step.power" },
                    {
                        command = "tool.power",
                        args = { index = 2 },
                        label = "seq.step.power",
                        waitFor = second and second.waitFor,
                        timeoutMs = second and second.timeoutMs,
                    },
                }
            end)
        end

        local function tooSoonCount()
            local count = 0
            for _, result in ipairs(heard) do
                if result.reason == "too_soon" then
                    count = count + 1
                end
            end
            return count
        end

        it("holds the second step until the registry interval has passed", function()
            twoPower()
            seq:start("two", state)
            assert.same({ "power1" }, order)
            assert.equals(2, seq:status().index)

            advance(100)
            advance(149)
            assert.same({ "power1" }, order)
            assert.is_true(seq:isRunning())

            advance(1)
            assert.same({ "power1", "power2" }, order)
            assert.is_true(state.vehicle.tools[2].on)
            assert.is_true(lastFinish().ok)
            assert.equals(0, tooSoonCount())
        end)

        it("follows a changed registry interval", function()
            reg:setMinInterval(1000)
            twoPower()
            seq:start("two", state)
            advance(999)
            assert.is_true(seq:isRunning())
            advance(1)
            assert.is_true(lastFinish().ok)
        end)

        it("does not hold a repeatable command", function()
            register("tool.tick", function()
                order[#order + 1] = "tick"
                return true
            end, nil, true)
            seq:define("ticks", function()
                return {
                    { command = "tool.tick", label = "a" },
                    { command = "tool.tick", label = "b" },
                }
            end)
            seq:start("ticks", state)
            assert.same({ "tick", "tick" }, order)
            assert.is_true(lastFinish().ok)
        end)

        it("counts the timeout from the dispatch, not from the hold", function()
            twoPower({
                waitFor = function()
                    return false
                end,
                timeoutMs = 1000,
            })
            seq:start("two", state)
            advance(250)
            assert.same({ "power1", "power2" }, order)
            advance(999)
            assert.is_true(seq:isRunning())
            advance(1)
            assert.equals("timeout", lastFinish().reason)
        end)

        it("holds behind a command the player accepted just before", function()
            twoPower()
            reg:dispatch("tool.power", state, { index = 2 }, "wheel")
            seq:start("two", state)
            assert.same({ "power2" }, order)
            assert.equals(1, seq:status().index)
            advance(250)
            assert.same({ "power2", "power1" }, order)
            advance(250)
            assert.same({ "power2", "power1", "power2" }, order)
            assert.is_true(lastFinish().ok)
        end)

        it("reports a held step as the current one", function()
            twoPower()
            seq:start("two", state)
            assert.same(
                { id = "two", index = 2, count = 2, label = "seq.step.power" },
                seq:status()
            )
        end)
    end)

    describe("Stop wins (CTL-3)", function()
        local function longRun()
            seq:define("long", function()
                return {
                    {
                        command = "tool.power",
                        waitFor = function()
                            return false
                        end,
                        label = "seq.step.power",
                    },
                    { command = "assist.on", label = "b" },
                }
            end)
            seq:start("long", state)
        end

        it("cancels the running sequence when Stop is accepted from elsewhere", function()
            longRun()
            local result = reg:dispatch("vehicle.stop", state, {}, "wheel")
            assert.is_true(result.ok)
            assert.is_false(seq:isRunning())
            assert.equals(1, #finished)
            assert.same({
                id = "long",
                ok = false,
                reason = "blocked",
                failedLabel = nil,
                index = 1,
                count = 2,
                cancelled = true,
            }, lastFinish())
            advance(100)
            assert.same({ "power1", "stop" }, order)
        end)

        it("cancels for every outside source, such as the mouse", function()
            longRun()
            reg:dispatch("vehicle.stop", state, {}, "mouse")
            assert.is_true(lastFinish().cancelled)
        end)

        it("is not cancelled by its own Stop step", function()
            seq:define("halt", function()
                return {
                    { command = "vehicle.stop", label = "a" },
                    { command = "assist.on", label = "b" },
                }
            end)
            seq:start("halt", state)
            assert.same({ "stop", "assist" }, order)
            assert.is_true(lastFinish().ok)
            assert.is_false(lastFinish().cancelled)
        end)

        it("cancels even when the brake itself failed: the player asked to stop", function()
            longRun()
            state.vehicle.brakeBroken = true
            local result = reg:dispatch("vehicle.stop", state, {}, "wheel")
            assert.is_false(result.ok)
            assert.is_false(seq:isRunning())
            assert.is_true(lastFinish().cancelled)
        end)

        it("is not cancelled by a Stop that was refused", function()
            longRun()
            local other = newState()
            other.context = "foot"
            local result = reg:dispatch("vehicle.stop", other, {}, "wheel")
            assert.is_false(result.ok)
            assert.is_true(seq:isRunning())
            assert.equals(0, #finished)
        end)

        it("is not cancelled by other commands", function()
            longRun()
            reg:dispatch("vehicle.speed", state, { kph = 3 }, "wheel")
            assert.is_true(seq:isRunning())
        end)

        it("does nothing for a Stop while idle", function()
            reg:dispatch("vehicle.stop", state, {}, "wheel")
            assert.equals(0, #finished)
        end)
    end)

    describe("cancel", function()
        it("stops the sequence, reports it, and does not undo finished steps", function()
            defineWork()
            seq:start("work.start", state)
            advance(1000)
            assert.is_true(state.vehicle.tools[1].unfolded)
            seq:cancel()
            assert.is_false(seq:isRunning())
            assert.is_true(state.vehicle.tools[1].unfolded)
            assert.equals(1, #finished)
            assert.is_false(lastFinish().ok)
            assert.equals("blocked", lastFinish().reason)
            assert.is_true(lastFinish().cancelled)
            assert.equals(2, lastFinish().index)
            assert.same({ "fold1", "lower1" }, order)
            advance(5000)
            assert.same({ "fold1", "lower1" }, order)
        end)

        it("is a no-op when idle and when called twice", function()
            seq:cancel()
            assert.equals(0, #finished)
            defineWork()
            seq:start("work.start", state)
            seq:cancel()
            seq:cancel()
            assert.equals(1, #finished)
        end)

        it("allows a new start straight after", function()
            defineWork()
            seq:start("work.start", state)
            seq:cancel()
            assert.is_true(seq:start("work.start", state))
        end)
    end)

    describe("leaving the vehicle", function()
        it("fails with no_vehicle, naming the step that was running", function()
            defineWork()
            seq:start("work.start", state)
            advance(1000)
            state.vehicle = nil
            seq:update(state)
            assert.is_false(seq:isRunning())
            assert.equals(1, #finished)
            assert.is_false(lastFinish().ok)
            assert.equals("no_vehicle", lastFinish().reason)
            assert.equals("seq.step.lower", lastFinish().failedLabel)
            assert.equals(2, lastFinish().index)
            assert.is_false(lastFinish().cancelled)
            assert.same({ "fold1", "lower1" }, order)
        end)

        it("does not matter when nothing is running", function()
            state.vehicle = nil
            seq:update(state)
            assert.equals(0, #finished)
        end)

        it("is checked before any further step is dispatched", function()
            defineWork()
            seq:start("work.start", state)
            state.vehicle = nil
            state.nowMs = 1000
            seq:update(state)
            assert.same({ "fold1" }, order)
            assert.equals("no_vehicle", lastFinish().reason)
        end)
    end)

    describe("onFinish", function()
        it("fires exactly once per started sequence", function()
            defineWork()
            seq:start("work.start", state)
            advance(1000)
            advance(500)
            advance(500)
            advance(500)
            assert.equals(1, #finished)

            seq:start("work.start", state)
            seq:cancel()
            seq:cancel()
            advance(100)
            assert.equals(2, #finished)

            seq:start("work.start", state)
            state.vehicle = nil
            advance(100)
            advance(100)
            assert.equals(3, #finished)
        end)

        it("fires once when a listener cancels during a step's own dispatch", function()
            seq:define("race", function()
                return {
                    { command = "vehicle.stop", label = "a" },
                }
            end)
            reg:onResult(function(result)
                if result.id == "vehicle.stop" and result.source == "sequence" then
                    seq:cancel()
                end
            end)
            seq:start("race", state)
            assert.equals(1, #finished)
            assert.is_true(lastFinish().cancelled)
            assert.same({ "stop" }, order)
        end)

        it("tells every listener, and a throwing listener does not stop the others", function()
            local second = {}
            seq:onFinish(function()
                error("listener boom")
            end)
            seq:onFinish(function(result)
                second[#second + 1] = result
            end)
            seq:define("quick", function()
                return { { command = "vehicle.speed", args = { kph = 1 }, label = "a" } }
            end)
            seq:start("quick", state)
            assert.equals(1, #finished)
            assert.equals(1, #second)
            local logged = false
            for _, line in ipairs(logLines) do
                if line:find("%[Taca%] ERROR sequence listener threw") then
                    logged = true
                end
            end
            assert.is_true(logged)
            assert.is_false(seq:isRunning())
        end)
    end)

    describe("status", function()
        it("is nil when idle and follows the current step", function()
            assert.is_nil(seq:status())
            defineWork()
            seq:start("work.start", state)
            assert.same(
                { id = "work.start", index = 1, count = 5, label = "seq.step.unfold" },
                seq:status()
            )
            advance(1000)
            assert.same(
                { id = "work.start", index = 2, count = 5, label = "seq.step.lower" },
                seq:status()
            )
            seq:cancel()
            assert.is_nil(seq:status())
        end)
    end)
end)
