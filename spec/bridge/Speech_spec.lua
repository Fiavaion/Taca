-- What Taca says aloud (SPK-1..3), through the whole App: a line is "said" when a `say`
-- event goes out over the bridge.

local AppHelper = require("spec.app.app_helper")
local decode = require("spec.support.json_decode")

describe("Speech", function()
    local ctx, world, link

    local function farm(options)
        options = options or {}
        local settings = options.settings or { ["speech.enabled"] = true }
        ctx = AppHelper.new({
            settings = settings,
            setup = function(w)
                AppHelper.tractor(w, "t1")
                AppHelper.seeder(w, "t1")
                if options.setup ~= nil then
                    options.setup(w)
                end
            end,
        })
        world = ctx.world
        link = world.bridge
        if options.companion ~= false then
            world:companionStart("s1")
            for _ = 1, 5 do
                world:companionBeat()
                ctx:frames(10, 100)
            end
            link.lines = {}
        end
    end

    local function said()
        local found = {}
        for _, line in ipairs(link.lines) do
            local frame = decode(line)
            if frame.event == "say" then
                found[#found + 1] = frame
            end
        end
        return found
    end

    local function spoken()
        local out = {}
        for index, frame in ipairs(said()) do
            out[index] = frame.speak
        end
        return out
    end

    local function kinds()
        local out = {}
        for index, frame in ipairs(said()) do
            out[index] = frame.kind
        end
        return out
    end

    describe("notices (SPK-1)", function()
        it("each one is said once, in order, with its speak text", function()
            farm()
            local toasts = ctx.app.services.toasts
            toasts:push({ key = "a", stringId = "board.attention" }, world.nowMs)
            toasts:push({ key = "b", stringId = "board.jobs" }, world.nowMs)
            ctx:frames(5)
            assert.same({
                Taca.Strings.speak("board.attention"),
                Taca.Strings.speak("board.jobs"),
            }, spoken())
            assert.same({ "toast", "toast" }, kinds())
            ctx:frames(20)
            assert.equals(2, #said())
        end)

        it("carries the short text too, and marks an urgent one", function()
            farm()
            ctx.app.services.toasts:push(
                { key = "a", stringId = "board.attention", urgent = true },
                world.nowMs
            )
            ctx:frames(2)
            local line = said()[1]
            assert.equals(Taca.Strings.label("board.attention"), line.text)
            assert.is_true(line.urgent)
        end)
    end)

    describe("command results (SPK-1)", function()
        it("confirms a command the player ran, in its speak words", function()
            farm()
            world:enter("t1")
            ctx:frame()
            ctx:run("vehicle.lights")
            assert.same({ Taca.Strings.speak("cmd.vehicle.lights") }, spoken())
            assert.same({ "result" }, kinds())
        end)

        it("says why a command could not run, in the words the hint bar shows", function()
            farm()
            ctx:run("vehicle.lights")
            assert.same({ Taca.Strings.speak("reason.wrong_context") }, spoken())
        end)

        it("does not chatter on speed steps, screens opening or its own commands", function()
            farm()
            world:enter("t1")
            ctx:frame()
            ctx:press("faster")
            ctx:press("faster")
            ctx:press("stop")
            ctx:press("wheel")
            ctx:press("wheel")
            assert.same({}, spoken())
        end)

        it("does not confirm each step a work sequence runs by itself", function()
            farm()
            world:enter("t1")
            ctx:frame()
            ctx:run("work.start")
            ctx:runUntil(function()
                return not ctx.app.services.sequencer:isRunning()
            end, 20000)
            for _, kind in ipairs(kinds()) do
                assert.is_true(kind == "result" or kind == "step", kind)
            end
            local steps = 0
            for _, kind in ipairs(kinds()) do
                if kind == "step" then
                    steps = steps + 1
                end
            end
            assert.is_true(steps >= 2)
        end)

        it("says each step of a work sequence once", function()
            farm()
            world:enter("t1")
            ctx:frame()
            ctx:run("work.start")
            ctx:runUntil(function()
                return not ctx.app.services.sequencer:isRunning()
            end, 20000)
            local seen = {}
            for _, frame in ipairs(said()) do
                if frame.kind == "step" then
                    assert.is_nil(seen[frame.speak], frame.speak)
                    seen[frame.speak] = true
                end
            end
        end)
    end)

    describe("the Farm Board (SPK-1)", function()
        it("says its three counts when it opens, and nothing when it closes", function()
            farm()
            world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            ctx:frames(70)
            link.lines = {}
            ctx:press("board")
            local lines = said()
            assert.equals(1, #lines)
            assert.equals("board", lines[1].kind)
            assert.equals(
                Taca.Strings.speak("speech.board", ctx.app.services.boardCounts()),
                lines[1].speak
            )
            assert.equals(1, ctx.app.services.boardCounts().working)
            ctx:press("board")
            assert.equals(1, #said())
        end)
    end)

    describe("Read this (SPK-2)", function()
        it("says the element under the pointer", function()
            farm()
            ctx:press("board")
            link.lines = {}
            local rect = ctx:button("Close").rect
            ctx.app:pointer(rect.x + rect.w / 2, rect.y + rect.h / 2)
            assert.is_true(ctx.app:input("read"))
            local lines = said()
            assert.equals(1, #lines)
            assert.equals("read", lines[1].kind)
            assert.equals(Taca.Strings.speak("ui.close"), lines[1].speak)
        end)

        it("says the mouse mode when nothing else is there to read", function()
            farm()
            world:enter("t1")
            ctx:frame()
            ctx:press("read")
            assert.same({ Taca.Strings.speak("mode.drive") }, spoken())
        end)

        it("says the step while a work sequence runs", function()
            farm({
                setup = function(w)
                    w.foldDelayMs = 2000
                end,
            })
            world:enter("t1")
            ctx:frame()
            ctx:run("work.start")
            ctx:frames(3)
            link.lines = {}
            ctx:press("read")
            assert.equals("read", said()[1].kind)
            assert.matches("Step %d of %d", said()[1].speak)
        end)
    end)

    describe("Say again (SPK-3)", function()
        it("repeats the last line as a new event", function()
            farm()
            world:enter("t1")
            ctx:frame()
            ctx:run("vehicle.lights")
            ctx:press("again")
            local lines = said()
            assert.equals(2, #lines)
            assert.equals("again", lines[2].kind)
            assert.equals(lines[1].speak, lines[2].speak)
            assert.equals(lines[1].text, lines[2].text)
            assert.is_true(lines[2].seq > lines[1].seq)
        end)

        it("repeats the same line again, not its own repeat marker", function()
            farm()
            world:enter("t1")
            ctx:frame()
            ctx:run("vehicle.lights")
            ctx:press("again")
            ctx:frames(30)
            ctx:press("again")
            local lines = said()
            assert.equals(3, #lines)
            assert.equals(lines[1].speak, lines[3].speak)
        end)

        it("says so when nothing has been said yet", function()
            farm()
            assert.matches("nothing_said", ctx:run("speech.again"))
        end)
    end)

    describe("when speech is off or nobody is listening", function()
        it("sends nothing while the setting is off, though the bridge is up", function()
            farm({ settings = { ["speech.enabled"] = false } })
            world:enter("t1")
            ctx:frame()
            ctx:run("vehicle.lights")
            ctx.app.services.toasts:push({ key = "a", stringId = "board.attention" }, world.nowMs)
            ctx:frames(5)
            assert.same({}, said())
            assert.matches("disabled", ctx:run("speech.again"))
            assert.matches("disabled", ctx:run("speech.read"))
        end)

        it("starts speaking as soon as the setting is switched on", function()
            farm({ settings = { ["speech.enabled"] = false } })
            world:enter("t1")
            ctx:frame()
            ctx.app.services.settings:set("speech.enabled", true)
            ctx:run("vehicle.lights")
            assert.equals(1, #said())
        end)

        it("answers disabled with no companion, and the game goes on as before", function()
            farm({ companion = false })
            world:enter("t1")
            ctx:frame()
            assert.matches("ok", ctx:run("vehicle.lights"))
            assert.matches("disabled", ctx:run("speech.again"))
            assert.matches("disabled", ctx:run("speech.read"))
            assert.same({}, link.lines)
            assert.same({}, Taca.Safe.failures())
        end)
    end)
end)
