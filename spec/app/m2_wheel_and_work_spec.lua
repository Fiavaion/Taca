-- M2, on foot, Action Wheel, work sequences: each `it` is named after a line of PRD §8 M2 (or
-- the requirement it checks) and is driven through the app's inputs and the simulated farm.

local AppHelper = require("spec.app.app_helper")

describe("M2 acceptance", function()
    local ctx, world, dispatched

    -- options.foot: the player starts on foot; options.tools: give the tractor a folding seeder.
    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({
            settings = { ["input.minIntervalMs"] = options.interval or 250 },
            setup = function(w)
                AppHelper.tractor(w, "t1", options.vehicle)
                if options.tools ~= false then
                    AppHelper.seeder(w, "t1")
                end
                w.foldDelayMs = options.foldDelayMs or 3000
                if not options.foot then
                    w:enter("t1")
                end
                if options.setup ~= nil then
                    options.setup(w)
                end
            end,
        })
        world = ctx.world
        ctx:frame()
        dispatched = {}
        ctx.app.services.registry:onResult(function(result)
            dispatched[#dispatched + 1] = result.id
        end)
        world:clearCalls()
        return ctx
    end

    local function waitFor(done, limitMs)
        local spent = ctx:runUntil(done, limitMs or 60000)
        assert.is_not_nil(spent, "gave up waiting")
        return spent
    end

    local function seeder()
        return world:tool("t1", "s1")
    end

    local function sequenceDone()
        return not ctx.app.services.sequencer:isRunning()
    end

    -- Every hint-bar line drawn while `frames` run, as a set.
    local function watchHints(done, limitMs)
        local seen = {}
        local spent = 0
        while spent <= limitMs and not done() do
            ctx:frame()
            spent = spent + 16
            for _, text in ipairs(ctx:texts()) do
                seen[text] = true
            end
        end
        return seen
    end

    describe("on foot", function()
        it(
            "the owner walks from the farmhouse to a parked tractor and enters it using the mouse only",
            function()
                farm({ foot = true })
                -- the walk latch from the wheel: nothing held
                ctx:openWheel()
                assert.is_true(ctx:wheelPick("mode.walk"))
                assert.is_nil(ctx:overlay())
                ctx:frames(10)
                assert.same({ 1, false }, { world.walk.forward, world.walk.run })
                -- the mouse wheel sets the pace: run, then walk again
                ctx:press("faster")
                assert.same({ 1, true }, { world.walk.forward, world.walk.run })
                ctx:press("slower")
                assert.same({ 1, false }, { world.walk.forward, world.walk.run })
                -- the mouse turns the player; Taca sends no turning, the game keeps it
                ctx:move(0.2, 0, 5)
                assert.equals(0, #world:callNames("vehicle.setSteer"))
                -- arrive at the tractor
                world.enterTarget = { id = "t1", name = "Fendt 942 Vario" }
                ctx:frame()
                ctx:press("slower")
                assert.equals(0, world.walk.forward)
                ctx:openWheel()
                assert.is_true(ctx:wheelPick("foot.enter"))
                assert.equals("t1", world.current)
                ctx:frames(3)
                assert.equals("drive", ctx.app.services.modes:mode())
                assert.is_true(ctx:hasText("Drive"))
            end
        )

        it("Get in is dimmed with its reason while nothing is near, and does nothing", function()
            farm({ foot = true })
            ctx:openWheel()
            ctx:wheelPoint("foot.enter")
            assert.is_true(ctx:hasText("Nothing near"))
            assert.is_true(ctx:iconInside("mark_disabled", ctx:wheelTile("foot.enter")))
            dispatched = {}
            assert.is_true(ctx:press("primary"))
            assert.equals("wheel", ctx:overlay())
            assert.is_nil(world.current)
            assert.same({}, dispatched)
        end)

        it("the wheel on foot offers the foot commands in fixed places", function()
            farm({ foot = true })
            ctx:openWheel()
            local order = {}
            for _, slice in ipairs(ctx:view().sliceList) do
                order[#order + 1] = slice.id
            end
            assert.same({
                "foot.enter",
                "mode.walk",
                "fleet.next",
                "game.board",
                "game.pause",
                "game.actions",
                "fleet.picker",
            }, order)
        end)
    end)

    describe("the Action Wheel", function()
        it("opens with one click, shows ring 1 and says so in words and icons", function()
            farm()
            assert.is_true(ctx:input("wheel"))
            ctx:frame()
            assert.equals("wheel", ctx:overlay())
            for _, id in ipairs({
                "Stop",
                "Start work",
                "Stop work",
                "Attach",
                "Lower tool",
                "Worker",
                "More",
            }) do
                assert.is_true(ctx:hasText(id), id)
            end
            assert.equals(7, #ctx:view().sliceList)
        end)

        it("each slice is selectable by direction alone, at any distance", function()
            farm()
            ctx:openWheel()
            local slices = ctx:view().sliceList
            local sectors = Taca.WheelLayout.sectors(slices)
            local dead = ctx:view():metrics().dead
            local screenW, screenH = ctx.ports.render.screen()
            for index, slice in ipairs(slices) do
                -- both edges of the sector as well as its middle
                for _, offset in ipairs({ -0.4, 0, 0.4 }) do
                    for _, factor in ipairs({ 1.2, 2, 5 }) do
                        ctx:frames(20)
                        ctx:press("wheel")
                        ctx:frames(20)
                        ctx:openWheel()
                        local radians =
                            math.rad(sectors[index].centre + offset * sectors[index].span)
                        local far = dead * factor
                        world:setMouse(
                            math.sin(radians) * far / screenW,
                            -math.cos(radians) * far / screenH
                        )
                        ctx:frame()
                        world:setMouse(0, 0)
                        assert.equals(index, ctx:view().selected, slice.id .. " x" .. factor)
                    end
                end
            end
        end)

        it("a movement just past the cancel zone already selects: straight down is Stop", function()
            farm()
            ctx:openWheel()
            local dead = ctx:view():metrics().dead
            world:setMouse(0, (dead * 1.3) / 1080)
            ctx:frame()
            world:setMouse(0, 0)
            assert.equals(ctx:wheelIndex("vehicle.stop"), ctx:view().selected)
        end)

        it("a movement inside the cancel zone selects nothing", function()
            farm()
            ctx:openWheel()
            local dead = ctx:view():metrics().dead
            world:setMouse(0, (dead * 0.5) / 1080)
            ctx:frame()
            world:setMouse(0, 0)
            assert.is_nil(ctx:view().selected)
        end)

        it("one click runs the command and closes the wheel", function()
            farm()
            ctx:openWheel()
            dispatched = {}
            assert.is_true(ctx:wheelPick("vehicle.stop"))
            assert.is_nil(ctx:overlay())
            assert.same({ "vehicle.stop" }, dispatched)
            assert.is_not_nil(world:lastCall("vehicle.stop"))
        end)

        it("a click in the dead zone cancels", function()
            farm()
            ctx:openWheel()
            dispatched = {}
            assert.is_nil(ctx:view().selected)
            assert.is_true(ctx:press("primary"))
            assert.is_nil(ctx:overlay())
            assert.same({}, dispatched)
        end)

        it("the open button again cancels", function()
            farm()
            ctx:openWheel()
            ctx:frames(20)
            assert.is_true(ctx:press("wheel"))
            assert.is_nil(ctx:overlay())
        end)

        it("an unavailable slice is dimmed with its reason and does nothing", function()
            farm({ tools = false })
            ctx:openWheel()
            ctx:wheelPoint("work.start")
            assert.is_true(ctx:hasText("No tool"))
            assert.is_true(ctx:iconInside("mark_disabled", ctx:wheelTile("work.start")))
            -- an available slice carries no mark
            assert.is_false(ctx:iconInside("mark_disabled", ctx:wheelTile("vehicle.stop")))
            dispatched = {}
            assert.is_true(ctx:press("primary"))
            assert.equals("wheel", ctx:overlay())
            assert.same({}, dispatched)
            assert.equals(0, #world:callNames("tool."))
            assert.is_false(ctx.app.services.sequencer:isRunning())
        end)

        it("stays dimmed rather than disappearing", function()
            farm({ tools = false })
            ctx:openWheel()
            assert.is_not_nil(ctx:wheelIndex("work.start"))
            assert.is_not_nil(ctx:wheelIndex("work.stop"))
            assert.is_not_nil(ctx:wheelIndex("tool.lower"))
        end)

        it("More switches ring with Stop staying put", function()
            farm()
            ctx:openWheel()
            local stop1, more1 = ctx:wheelIndex("vehicle.stop"), ctx:wheelIndex("wheel.more")
            assert.is_true(ctx:wheelPick("wheel.more"))
            assert.equals("wheel", ctx:overlay(), "More leaves the wheel open")
            assert.equals(2, ctx:view().ringIndex)
            assert.is_true(ctx:hasText("Engine"))
            assert.equals(stop1, ctx:wheelIndex("vehicle.stop"))
            assert.equals(more1, ctx:wheelIndex("wheel.more"))
            ctx:frames(20)
            assert.is_true(ctx:wheelPick("wheel.more"))
            assert.equals(1, ctx:view().ringIndex)
        end)

        it("Stop works from the second ring", function()
            farm()
            ctx:input("faster")
            ctx:frame()
            ctx:openWheel()
            ctx:wheelPick("wheel.more")
            ctx:wheelPick("vehicle.stop")
            assert.equals(0, ctx.app.services.speed:signedKph())
            assert.is_nil(ctx:overlay())
        end)

        it("runs a second-ring command, such as the lights", function()
            farm()
            ctx:openWheel()
            ctx:wheelPick("wheel.more")
            ctx:wheelPick("vehicle.lights")
            assert.is_true(ctx:vehicle().lightsOn)
        end)

        it(
            "the same command is in the same slice across ten openings, whatever the state",
            function()
                farm({
                    setup = function(w)
                        w.enterTarget = nil
                    end,
                })
                local first = nil
                for opening = 1, 10 do
                    ctx:frames(20)
                    if opening == 3 then
                        ctx:input("faster")
                    elseif opening == 5 then
                        ctx:run("vehicle.lights")
                    elseif opening == 7 then
                        ctx:input("look")
                    elseif opening == 9 then
                        world:tool("t1", "s1").lowered = true
                    end
                    ctx:openWheel()
                    local layout = {}
                    for index, slice in ipairs(ctx:view().sliceList) do
                        layout[slice.id] = index
                    end
                    first = first or layout
                    assert.same(first, layout, "opening " .. opening)
                    ctx:frames(20)
                    ctx:press("wheel")
                end
            end
        )

        it("keeps steering angle and speed while open and lets no input through", function()
            farm({
                setup = function(w)
                    w:vehicle("t1").hasToolAxes = true
                end,
            })
            ctx:press("faster")
            ctx:press("faster")
            ctx:move(0.1, 0)
            local angle = world:lastCall("vehicle.setSteer")[2]
            ctx:openWheel()
            world:clearCalls()
            dispatched = {}
            for _, name in ipairs({ "faster", "slower", "tool", "faster" }) do
                assert.is_true(ctx:press(name), name)
            end
            ctx:move(0.3, 0.1, 10)
            ctx:frames(10)
            assert.same({}, dispatched)
            assert.equals(10, ctx.app.services.speed:signedKph())
            assert.equals("drive", ctx.app.services.modes:mode())
            for _, call in ipairs(world.calls) do
                if call[1] == "vehicle.setSteer" then
                    assert.equals(angle, call[2])
                elseif call[1] == "vehicle.setTargetSpeed" then
                    assert.equals(10, call[2])
                end
            end
            assert.equals(0, #world:callNames("vehicle.setToolAxes"))
        end)

        it("a click on the wheel never reaches the game", function()
            farm()
            ctx:openWheel()
            for _ = 1, 3 do
                assert.is_true(ctx:input("primary"))
                if ctx:overlay() == nil then
                    ctx:frames(20)
                    ctx:openWheel()
                end
            end
            -- smart click is not run behind a closed or open wheel either
            for _, id in ipairs(dispatched) do
                assert.is_not.equals("smart.click", id)
            end
        end)

        it("shows the wheel with the vehicle context only while in a vehicle", function()
            farm()
            ctx:openWheel()
            world:leave()
            ctx:frame()
            assert.is_nil(ctx:overlay(), "the wheel closes when the context changes")
        end)
    end)

    describe("work sequences", function()
        local function startWork()
            ctx:openWheel()
            assert.is_true(ctx:wheelPick("work.start"))
        end

        it(
            "Start work on a tractor with a folding seeder ends unfolded, lowered and on, at work speed, with steering assist engaged",
            function()
                farm()
                assert.is_false(seeder().unfolded)
                startWork()
                waitFor(sequenceDone, 60000)
                assert.is_true(seeder().unfolded)
                assert.is_true(seeder().lowered)
                assert.is_true(seeder().on)
                ctx:frames(3)
                assert.equals(12, ctx:vehicle().targetKph)
                assert.equals(1, ctx:vehicle().targetDirection)
                assert.is_true(ctx:vehicle().assistActive)
            end
        )

        it("Start work takes the fold time and not much more", function()
            farm()
            startWork()
            local spent = waitFor(sequenceDone, 60000)
            assert.is_true(spent >= 2900 and spent < 3600, tostring(spent))
        end)

        it("the hint bar names each step that takes time, and says when ready", function()
            farm()
            startWork()
            local seen = watchHints(sequenceDone, 60000)
            ctx:frame()
            for _, name in ipairs({ "Unfold the tool", "Lower the tool", "Turn the tool on" }) do
                local found = false
                for text in pairs(seen) do
                    if text:find(name, 1, true) ~= nil and text:find("step", 1, true) ~= nil then
                        found = true
                    end
                end
                assert.is_true(found, name)
            end
            assert.is_true(ctx:hasText("Ready to work"))
        end)

        it("steering assist takes the wheel from the mouse once work has started", function()
            farm()
            startWork()
            waitFor(sequenceDone, 60000)
            ctx:frames(3)
            world:clearCalls()
            ctx:move(0.3, 0, 5)
            assert.equals(0, #world:callNames("vehicle.setSteer"))
        end)

        it("Stop work reverses it", function()
            farm()
            startWork()
            waitFor(sequenceDone, 60000)
            ctx:frames(30)
            ctx:openWheel()
            assert.is_true(ctx:wheelPick("work.stop"))
            waitFor(sequenceDone, 60000)
            ctx:frames(30)
            assert.is_false(seeder().on)
            assert.is_false(seeder().lowered)
            assert.is_false(seeder().unfolded)
            assert.is_false(ctx:vehicle().assistActive)
            assert.equals(0, ctx.app.services.speed:signedKph())
            assert.equals(0, ctx:vehicle().speedKph)
            assert.is_true(ctx:hasText("Work stopped"))
        end)

        it("Start work with a tool that cannot fold skips the unfold step", function()
            farm({ tools = false })
            AppHelper.seeder(
                world,
                "t1",
                { id = "p1", name = "Plough", kind = "plough", canFold = false }
            )
            ctx:frame()
            startWork()
            local spent = waitFor(sequenceDone, 60000)
            assert.is_true(spent < 500, tostring(spent))
            local plough = world:tool("t1", "p1")
            assert.is_true(plough.lowered and plough.on)
        end)

        it("the owner attaches a plough and starts work with the wheel alone", function()
            farm({
                tools = false,
                setup = function(w)
                    w:vehicle("t1").attachTarget = {
                        id = "p1",
                        name = "Plough",
                        kind = "plough",
                        canFold = false,
                        workKph = 8,
                    }
                end,
            })
            ctx:openWheel()
            assert.is_true(ctx:wheelPick("tool.attach"))
            assert.equals(1, #ctx:vehicle().tools)
            ctx:frames(20)
            startWork()
            waitFor(sequenceDone, 60000)
            assert.is_true(world:tool("t1", "p1").lowered)
            ctx:frames(3)
            assert.equals(8, ctx:vehicle().targetKph)
        end)

        it("the lowest work speed of the attached tools sets the pace", function()
            farm()
            AppHelper.seeder(
                world,
                "t1",
                { id = "s2", name = "Roller", kind = "other", workKph = 7 }
            )
            ctx:frame()
            startWork()
            waitFor(sequenceDone, 60000)
            ctx:frames(3)
            assert.equals(7, ctx:vehicle().targetKph)
        end)

        it(
            "forcing a failure (nothing to turn on) stops the sequence and names the failed step",
            function()
                farm()
                world.blocked.power = "empty"
                startWork()
                waitFor(sequenceDone, 60000)
                ctx:frame()
                assert.is_true(ctx:hasText("Stopped at: Turn the tool on"))
                -- nothing after the failed step ran
                assert.equals(0, ctx:vehicle().targetKph)
                assert.is_false(ctx:vehicle().assistActive)
                -- the bar clears itself after a few seconds
                ctx:frames(250)
                assert.is_false(ctx:hasTextWith("Stopped at"))
            end
        )

        it("a tool that will not unfold names the unfold step", function()
            farm()
            world.blocked.fold = true
            startWork()
            waitFor(sequenceDone, 60000)
            ctx:frame()
            assert.is_true(ctx:hasText("Stopped at: Unfold the tool"))
            assert.is_false(seeder().lowered)
        end)

        it("a tool that never finishes unfolding times out and names the step", function()
            farm({ foldDelayMs = 100000 })
            startWork()
            local spent = waitFor(sequenceDone, 60000)
            assert.is_true(spent >= 29000 and spent < 32000, tostring(spent))
            ctx:frame()
            assert.is_true(ctx:hasText("Stopped at: Unfold the tool"))
        end)

        it("Stop cancels a running sequence and says nothing about failure", function()
            farm()
            startWork()
            ctx:frames(20)
            assert.is_true(ctx.app.services.sequencer:isRunning())
            assert.is_true(ctx:press("stop"))
            assert.is_false(ctx.app.services.sequencer:isRunning())
            ctx:frames(250)
            assert.is_false(seeder().lowered)
            assert.is_false(seeder().on)
            assert.equals(0, ctx:vehicle().targetKph)
            assert.is_false(ctx:hasTextWith("Stopped at"))
        end)

        it("a second Start work while one runs is refused as busy", function()
            farm()
            startWork()
            ctx:frames(20)
            ctx:openWheel()
            ctx:wheelPoint("work.start")
            assert.is_true(ctx:hasText("Busy"))
        end)

        it("leaving the vehicle mid-sequence ends it without a game problem", function()
            farm()
            startWork()
            ctx:frames(10)
            world:leave()
            ctx:frames(10)
            assert.is_false(ctx.app.services.sequencer:isRunning())
            assert.same({}, Taca.Safe.failures())
        end)
    end)

    describe("tool mode", function()
        it(
            "moves a front loader arm and bucket with no button held, and all axes stop on leaving the mode",
            function()
                farm({
                    tools = false,
                    setup = function(w)
                        w:vehicle("t1").hasToolAxes = true
                        w:vehicle("t1").toolAxisPairs = 2
                    end,
                })
                assert.is_true(ctx:press("tool"))
                assert.equals("tool", ctx.app.services.modes:mode())
                assert.is_true(ctx:hasText("Tool"))
                ctx:move(0.01, -0.01, 3)
                local moving = world:lastCall("vehicle.setToolAxes")
                assert.is_true(moving[2] ~= 0 and moving[3] ~= 0)
                -- one click moves on to the next pair of axes
                assert.is_true(ctx:press("primary"))
                ctx:move(0.01, 0, 2)
                assert.equals(2, world:lastCall("vehicle.setToolAxes")[4])
                -- leaving the mode stops them all
                ctx:frames(20)
                assert.is_true(ctx:press("tool"))
                local last = world:lastCall("vehicle.setToolAxes")
                assert.same({ 0, 0 }, { last[2], last[3] })
                world:clearCalls()
                ctx:move(0.3, 0.3, 5)
                assert.equals(0, #world:callNames("vehicle.setToolAxes"))
            end
        )

        it("is not offered where the vehicle has no tool axes", function()
            farm()
            dispatched = {}
            assert.is_true(ctx:press("tool"))
            assert.same({ "mode.tool" }, dispatched)
            assert.equals("drive", ctx.app.services.modes:mode())
            assert.is_true(ctx:hasText("Cannot do that"), "the refusal is said in words")
        end)
    end)
end)
