-- M3, the Farm Board (the project's success metric): each `it` is named after a line of PRD §8
-- M3 (or the requirement it checks) and is driven only through app:start/update/draw/pointer/
-- input and the simulated farm.

local AppHelper = require("spec.app.app_helper")

describe("M3 acceptance", function()
    local ctx, world

    local SAVE = {
        version = 1,
        fleet = {},
        activity = {
            entries = {
                {
                    kind = "enter",
                    stringId = "act.entered",
                    args = { vehicle = "Fendt 942" },
                    vehicleId = "t1",
                    day = 1,
                    minute = 420,
                },
            },
        },
        modes = { vehicleMode = "drive" },
    }

    local function field(id, snapshot)
        world.fields[#world.fields + 1] = { id = id, name = tostring(id) }
        local scan = { id = id, name = tostring(id), stage = "growing", ground = "sown" }
        for key, value in pairs(snapshot or {}) do
            scan[key] = value
        end
        world.fieldScans[id] = scan
    end

    -- A farm of: a tractor with a folding seeder (t1), a combine (c1) and a tractor with a
    -- spreader (t2), all parked in the yard, the player on foot.
    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({
            save = options.save,
            settings = options.settings,
            setup = function(w)
                world = w
                AppHelper.tractor(w, "t1")
                AppHelper.seeder(w, "t1")
                w.foldDelayMs = 3000
                w:addVehicle({ id = "c1", name = "Claas Lexion", kind = "harvester" })
                w:addVehicle({ id = "t2", name = "John Deere 8R" })
                w:addTool("t2", { id = "sp1", name = "Lime spreader", kind = "spreader" })
                if options.setup ~= nil then
                    options.setup(w)
                end
            end,
        })
        world = ctx.world
        return ctx
    end

    local function scanComplete()
        local scanned, total = ctx.app.services.scanner:progress()
        return scanned == total
    end

    local function openBoard()
        assert.is_true(ctx:input("board"))
        ctx:frame()
        assert.equals("board", ctx:overlay())
        -- fields are read a few per frame; let the board fill in
        ctx:runUntil(function()
            return scanComplete()
        end, 20000)
        ctx:frame()
    end

    local function closeBoard()
        ctx:frames(20)
        ctx:click("Close")
        assert.is_nil(ctx:overlay())
    end

    -- Texts drawn in the last frame that start with `prefix`.
    local function textsStarting(prefix)
        local out = {}
        for _, text in ipairs(ctx:texts()) do
            if text:sub(1, #prefix) == prefix then
                out[#out + 1] = text
            end
        end
        return out
    end

    local function cardKeys(column)
        local out = {}
        for _, target in ipairs(ctx:withPrefix("p:" .. column .. ":")) do
            out[#out + 1] = target.key
        end
        return out
    end

    local function toastCount()
        return #ctx.app.toastView:rects()
    end

    local function soundsOf(cue)
        local total = 0
        for _, played in ipairs(world.sounds) do
            if played == cue then
                total = total + 1
            end
        end
        return total
    end

    describe("opening the board (BRD-1)", function()
        it("opens with one input, shows the cursor and the three columns", function()
            farm({ save = SAVE })
            ctx:frames(5)
            assert.is_true(ctx:input("board"))
            ctx:frame()
            assert.equals("board", ctx:overlay())
            assert.is_true(world.cursor)
            for _, title in ipairs({ "Needs attention", "Working now", "Next up", "Farm Board" }) do
                assert.is_true(ctx:hasText(title), title)
            end
        end)

        it("opens the same way from a cold load with a saved game, over the resume card", function()
            farm({ save = SAVE })
            ctx:frames(5)
            assert.equals("resume", ctx:overlay())
            assert.is_true(ctx:hasText("Welcome back"))
            assert.is_true(ctx:input("board"))
            ctx:frame()
            assert.equals("board", ctx:overlay())
            assert.is_true(ctx:hasText("Needs attention"))
        end)

        it(
            "opens in a vehicle and on foot, and closes with the same input or its Close button",
            function()
                farm()
                world:enter("t1")
                ctx:frames(5)
                openBoard()
                ctx:frames(20)
                assert.is_true(ctx:input("board"))
                ctx:frame()
                assert.is_nil(ctx:overlay())
                assert.is_false(world.cursor)
                ctx:frames(20)
                openBoard()
                closeBoard()
                assert.is_false(world.cursor)
            end
        )

        it("is also on the on-foot wheel", function()
            farm()
            ctx:frames(3)
            ctx:openWheel()
            ctx:wheelPick("game.board")
            assert.equals("board", ctx:overlay())
        end)

        it("says so when there is nothing to show", function()
            farm()
            ctx:frames(3)
            openBoard()
            assert.is_true(ctx:hasText("All good"))
            assert.is_true(ctx:hasText("Nobody working"))
            assert.is_true(ctx:hasText("Nothing to do"))
        end)

        it("pauses the game while open when the setting is on, and only then", function()
            farm({ settings = { ["board.pause"] = true } })
            ctx:frames(3)
            openBoard()
            assert.is_true(world.paused)
            closeBoard()
            assert.is_false(world.paused)

            farm()
            ctx:frames(3)
            openBoard()
            assert.is_false(world.paused)
        end)

        it("shows the board while the game is paused behind it, filling in and clicking", function()
            farm({
                settings = { ["board.pause"] = true },
                setup = function(w)
                    field(7, { stage = "ready", crop = "Wheat" })
                end,
            })
            ctx:frames(3)
            assert.is_true(ctx:input("board"))
            -- a paused game stops calling update: only draw runs
            world.paused = true
            for _ = 1, 40 do
                world:advance(16)
                world.draw = {}
                ctx.app:draw()
                ctx:collect()
            end
            assert.is_true(ctx:hasText("Field 7: harvest"))
            assert.is_true(ctx:click("Go there"))
            assert.equals("c1", world.current)
        end)
    end)

    describe("a worker stopped by an empty seeder", function()
        local function worker()
            farm()
            ctx:frames(5)
            world:addJob({
                jobId = 1,
                vehicleId = "t1",
                vehicleName = "Fendt 942 Vario",
                kind = "fieldwork",
            })
            ctx:frames(5)
        end

        it(
            "produces a toast with a sound cue and a Needs attention card naming the vehicle and the reason within 2 seconds",
            function()
                worker()
                -- the board is shut: the toast must reach the player anyway
                assert.equals(0, toastCount())
                local stoppedAt = world.nowMs
                world:stopJob(1, "out_of_fill")
                local took = ctx:runUntil(function()
                    return toastCount() == 1 and ctx:hasTextWith("needs refill")
                end, 2000)
                assert.is_not_nil(took)
                assert.is_true(world.nowMs - stoppedAt <= 2000)
                assert.equals(1, soundsOf("urgent"))
                assert.is_true(ctx:hasText("Fendt 942: needs refill"))
                -- a card for the same on the board, named by vehicle and reason
                ctx:frames(20)
                openBoard()
                assert.same({ "p:attention:worker:t1" }, cardKeys("attention"))
                assert.is_true(ctx:hasText("Fendt 942: needs refill"))
                assert.is_true(
                    ctx:iconInside("mark_urgent", ctx:buttonByKey("p:attention:worker:t1").rect)
                )
            end
        )

        it("with the board already open, the card appears within 2 seconds", function()
            worker()
            openBoard()
            assert.same({}, cardKeys("attention"))
            world:stopJob(1, "out_of_fill")
            local took = ctx:runUntil(function()
                return #cardKeys("attention") == 1
            end, 2000)
            assert.is_not_nil(took)
            assert.is_true(ctx:hasText("Fendt 942: needs refill"))
        end)

        it("says each kind of stop in its own words", function()
            local cases = {
                out_of_fuel = "Fendt 942: out of fuel",
                tank_full = "Fendt 942: tank full",
                blocked = "Fendt 942: blocked",
                vehicle_broken = "Fendt 942: broken",
                field_not_ready = "Fendt 942: field not ready",
            }
            for reason, words in pairs(cases) do
                worker()
                world:stopJob(1, reason)
                ctx:frames(5)
                openBoard()
                assert.is_true(ctx:hasText(words), words)
            end
        end)

        it("is raised once, not again for the same stop", function()
            worker()
            world:stopJob(1, "out_of_fill")
            ctx:frames(500)
            assert.equals(1, soundsOf("urgent"))
        end)

        it("the toast goes by itself after a while, the card stays", function()
            worker()
            world:stopJob(1, "out_of_fill")
            ctx:frames(20)
            assert.equals(1, toastCount())
            ctx:frames(800)
            assert.equals(0, toastCount())
            openBoard()
            assert.equals(1, #cardKeys("attention"))
        end)

        it(
            "the card's button puts the player in the vehicle and clears once a worker starts again",
            function()
                worker()
                world:stopJob(1, "out_of_fill")
                ctx:frames(5)
                openBoard()
                ctx:click("Go there")
                assert.equals("t1", world.current)
                assert.is_nil(ctx:overlay())
                ctx:frames(30)
                world:addJob({ jobId = 2, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
                ctx:frames(5)
                ctx:press("board")
                assert.same({}, cardKeys("attention"))
            end
        )
    end)

    describe("a finished job", function()
        it("produces a different, non-urgent notice and no card", function()
            farm()
            ctx:frames(5)
            world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            ctx:frames(5)
            world:stopJob(1, "finished")
            ctx:runUntil(function()
                return toastCount() == 1
            end, 2000)
            assert.is_true(ctx:hasText("Fendt 942: job done"))
            assert.equals(1, soundsOf("notice"))
            assert.equals(0, soundsOf("urgent"))
            assert.is_false(ctx:iconInside("mark_urgent", { x = 0, y = 0, w = 1920, h = 1080 }))
            openBoard()
            assert.same({}, cardKeys("attention"))
            assert.is_true(ctx:hasText("All good"))
        end)

        it("a stop by the player is a quiet notice too", function()
            farm()
            ctx:frames(5)
            world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            ctx:frames(5)
            world:stopJob(1, "stopped_by_user")
            ctx:runUntil(function()
                return toastCount() == 1
            end, 2000)
            assert.is_true(ctx:hasText("Fendt 942: stopped"))
            assert.equals(1, soundsOf("notice"))
        end)

        it("clears an earlier error card for that vehicle", function()
            farm()
            ctx:frames(5)
            world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            world:stopJob(1, "out_of_fill")
            world:addJob({ jobId = 2, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            world:stopJob(2, "finished")
            ctx:frames(5)
            openBoard()
            assert.same({}, cardKeys("attention"))
        end)

        it("makes no sound when the toast sound setting is off", function()
            farm({ settings = { ["toast.sound"] = false } })
            ctx:frames(5)
            world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            world:stopJob(1, "out_of_fill")
            ctx:frames(30)
            assert.equals(1, toastCount())
            assert.same({}, world.sounds)
        end)
    end)

    describe("Working now", function()
        local function threeJobs()
            farm({
                setup = function(w)
                    w:addVehicle({ id = "t3", name = "Massey Ferguson 7S" })
                end,
            })
            ctx:frames(5)
            world:addJob({
                jobId = 11,
                vehicleId = "t1",
                vehicleName = "Fendt 942 Vario",
                kind = "fieldwork",
            })
            world:addJob({
                jobId = 12,
                vehicleId = "t2",
                vehicleName = "John Deere 8R",
                kind = "fieldwork",
                fieldName = "7",
            })
            world:addJob({
                jobId = 13,
                vehicleId = "t3",
                vehicleName = "Massey Ferguson 7S",
                kind = "goto",
            })
            ctx:frames(5)
            openBoard()
        end

        it("matches the game's own worker list for three simultaneous jobs", function()
            threeJobs()
            local keys = cardKeys("jobs")
            local ids = {}
            for _, job in ipairs(ctx.ports.ai.activeJobs()) do
                ids[#ids + 1] = "p:jobs:job:" .. job.jobId
            end
            assert.same(ids, keys)
            assert.is_true(ctx:hasText("Fendt 942: working"))
            assert.is_true(ctx:hasText("John Deere: field 7"))
            assert.is_true(ctx:hasText("Massey Ferguson: driving"))
        end)

        it("Stop stops the right one and only that one", function()
            threeJobs()
            ctx:clickKey("s:jobs:job:12")
            assert.same({ 12 }, { world:lastCall("ai.stopJob")[2] })
            assert.is_false(world:vehicle("t2").workerActive)
            assert.is_true(world:vehicle("t1").workerActive)
            assert.is_true(world:vehicle("t3").workerActive)
            local left = {}
            for _, job in ipairs(ctx.ports.ai.activeJobs()) do
                left[#left + 1] = job.jobId
            end
            assert.same({ 11, 13 }, left)
            ctx:frame()
            assert.same({ "p:jobs:job:11", "p:jobs:job:13" }, cardKeys("jobs"))
            assert.equals("board", ctx:overlay())
        end)

        it("keeps the cards in the order the jobs started, not shuffled by a stop", function()
            threeJobs()
            ctx:clickKey("s:jobs:job:11")
            ctx:frame()
            assert.same({ "p:jobs:job:12", "p:jobs:job:13" }, cardKeys("jobs"))
        end)

        it("Go there puts the player in that vehicle and closes the board", function()
            threeJobs()
            ctx:clickKey("p:jobs:job:13")
            assert.equals("t3", world.current)
            assert.is_nil(ctx:overlay())
        end)

        it("a job that ends in the game leaves the column without a click", function()
            threeJobs()
            world:stopJob(12, "finished")
            ctx:frame()
            assert.same({ "p:jobs:job:11", "p:jobs:job:13" }, cardKeys("jobs"))
        end)
    end)

    describe("Next up", function()
        local function fields(rules)
            return function(w)
                if rules ~= nil then
                    w.rules = rules
                end
                field(1, { stage = "ready", crop = "Wheat", ground = "stubble" })
                field(2, { stage = "harvested", ground = "stubble", needsLime = true })
                field(3, { stage = "growing", crop = "Barley", ground = "sown" })
                field(4, { stage = "harvested", ground = "stubble", needsLime = false })
            end
        end

        it("shows a correct suggestion for a field at each stage", function()
            farm({ setup = fields({ plough = false, lime = true, weeds = true }) })
            ctx:frames(3)
            openBoard()
            assert.is_true(ctx:hasText("Field 1: harvest"), "ready to harvest")
            assert.is_true(
                ctx:hasText("Field 2: spread lime"),
                "needs lime and the save asks for it"
            )
            assert.is_true(ctx:hasText("Field 4: cultivate"), "harvested")
            assert.is_false(ctx:hasTextWith("Field 3"), "growing needs nothing")
            local cards = {}
            for _, target in ipairs(ctx:withPrefix("c:next:")) do
                cards[#cards + 1] = target.key
            end
            assert.same({ "c:next:field:1", "c:next:field:2", "c:next:field:4" }, cards)
            -- no parked vehicle has a cultivator, so field 4 is the text alone
            assert.same({ "p:next:field:1", "p:next:field:2" }, cardKeys("next"))
        end)

        it("does not ask for lime when the save does not require it", function()
            farm({ setup = fields({ plough = false, lime = false, weeds = true }) })
            ctx:frames(3)
            openBoard()
            assert.is_false(ctx:hasText("Field 2: spread lime"))
            assert.is_true(ctx:hasText("Field 2: cultivate"))
        end)

        it("asks for ploughing only when the save requires it", function()
            farm({
                setup = function(w)
                    w.rules = { plough = true, lime = true, weeds = true }
                    field(5, { stage = "harvested", ground = "stubble", needsPlough = true })
                end,
            })
            ctx:frames(3)
            openBoard()
            assert.is_true(ctx:hasText("Field 5: plough"))
        end)

        it("suggests sowing for bare cultivated ground and weeding for weedy crops", function()
            farm({
                setup = function(w)
                    field(6, { stage = "empty", ground = "cultivated" })
                    field(8, { stage = "growing", ground = "sown", hasWeeds = true })
                end,
            })
            ctx:frames(3)
            openBoard()
            assert.is_true(ctx:hasText("Field 6: sow"))
            assert.is_true(ctx:hasText("Field 8: kill weeds"))
        end)

        it("puts the most urgent field first", function()
            farm({ setup = fields({ plough = false, lime = true, weeds = true }) })
            ctx:frames(3)
            openBoard()
            assert.equals("p:next:field:1", cardKeys("next")[1])
        end)

        it("the button of a harvest card puts the player in the combine", function()
            farm({ setup = fields() })
            ctx:frames(3)
            openBoard()
            ctx:clickKey("p:next:field:1")
            assert.equals("c1", world.current)
            assert.is_nil(ctx:overlay())
            assert.is_false(world.cursor)
        end)

        it("the button of a lime card puts the player in the tractor with the spreader", function()
            farm({ setup = fields() })
            ctx:frames(3)
            openBoard()
            ctx:clickKey("p:next:field:2")
            assert.equals("t2", world.current)
        end)

        it("only says what the field needs when no parked vehicle can do the job", function()
            farm({
                setup = function(w)
                    w.vehicles.c1.workerActive = true
                    field(1, { stage = "ready", crop = "Wheat" })
                end,
            })
            ctx:frames(3)
            openBoard()
            assert.is_true(ctx:hasText("Field 1: harvest"))
            assert.is_false(ctx:hasText("Show field"))
            assert.same({}, ctx:withPrefix("p:next:"))
        end)

        it("offers to show the field instead, in a game that can open the map there", function()
            farm({
                setup = function(w)
                    w.supports.showField = true
                    w.vehicles.c1.workerActive = true
                    field(1, { stage = "ready", crop = "Wheat" })
                end,
            })
            ctx:frames(3)
            openBoard()
            assert.is_true(ctx:hasText("Show field"))
            ctx:clickKey("p:next:field:1")
            assert.equals(1, #world:callNames("fields.showOnMap"))
            assert.is_nil(world.current)
        end)

        it("shows a favourite vehicle first when several can do the job", function()
            farm({
                setup = function(w)
                    w:addVehicle({ id = "c0", name = "Another Combine", kind = "harvester" })
                    field(1, { stage = "ready", crop = "Wheat" })
                end,
            })
            ctx:frames(3)
            ctx.app.services.fleet:setFavourite("c1", true)
            openBoard()
            ctx:clickKey("p:next:field:1")
            assert.equals("c1", world.current)
        end)
    end)

    describe("limits and typing", function()
        it("no column ever shows more than 5 cards, and More reaches the rest", function()
            farm({
                setup = function(w)
                    for id = 1, 12 do
                        field(id, { stage = "ready", crop = "Wheat" })
                    end
                    for index = 1, 8 do
                        w:addVehicle({
                            id = "x" .. index,
                            name = "Old Tractor " .. index,
                            fuelPct = 3,
                        })
                    end
                end,
            })
            ctx:frames(3)
            world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            for index = 1, 7 do
                world:addJob({
                    jobId = 1 + index,
                    vehicleId = "x" .. index,
                    vehicleName = "Old Tractor " .. index,
                })
            end
            ctx:frames(200)
            openBoard()
            for _, column in ipairs({ "attention", "jobs", "next" }) do
                assert.is_true(#cardKeys(column) <= 5, column)
            end
            assert.equals(5, #cardKeys("next"))
            assert.equals(5, #cardKeys("jobs"))
            assert.equals(3, #ctx:withPrefix("more:"))
            -- the second page of the next column holds the next five
            local firstPage = cardKeys("next")
            ctx:clickKey("more:next")
            local secondPage = cardKeys("next")
            assert.equals(5, #secondPage)
            for _, key in ipairs(secondPage) do
                for _, old in ipairs(firstPage) do
                    assert.is_not.equals(old, key)
                end
            end
            -- and the last page holds what is left, then it comes round to the first again
            ctx:clickKey("more:next")
            assert.equals(2, #cardKeys("next"))
            ctx:clickKey("more:next")
            assert.same(firstPage, cardKeys("next"))
        end)

        it(
            "every primary button is at least 96 px tall and every card has an icon and at most 6 words",
            function()
                farm({
                    setup = function(w)
                        field(1, { stage = "ready", crop = "Wheat" })
                        field(2, { stage = "harvested", needsLime = true })
                    end,
                })
                ctx:frames(3)
                world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
                world:addJob({ jobId = 2, vehicleId = "t2", vehicleName = "John Deere 8R" })
                world:stopJob(2, "out_of_fill")
                ctx:frames(50)
                openBoard()
                local primaries = 0
                for _, target in ipairs(ctx:targets()) do
                    if target.action ~= nil then
                        assert.is_true(target.rect.h >= 96 - 0.01, target.key)
                        if target.key:sub(1, 2) == "p:" or target.key:sub(1, 2) == "s:" then
                            primaries = primaries + 1
                        end
                    end
                end
                assert.is_true(primaries >= 4)
                for _, target in ipairs(ctx:targets()) do
                    if target.key:sub(1, 2) == "c:" then
                        assert.is_true(Taca.Util.wordCount(target.text) <= 6, target.text)
                    end
                end
            end
        )

        it(
            "needs no typing: every click leaves the board working and nothing waits for text",
            function()
                farm({
                    setup = function(w)
                        field(1, { stage = "ready", crop = "Wheat" })
                    end,
                })
                ctx:frames(3)
                world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
                ctx:frames(5)
                openBoard()
                -- every actionable thing is a button with words on it, reached with the main click
                for _, target in ipairs(ctx:targets()) do
                    if target.action ~= nil then
                        assert.is_string(target.text)
                        assert.is_true(#target.text > 0)
                    end
                end
                assert.is_nil(ctx.ports.input.typeText)
            end
        )

        it("a click that misses every button is used, not passed to the game", function()
            farm()
            ctx:frames(3)
            openBoard()
            assert.is_true(ctx:clickAt(5, 1070))
            assert.equals("board", ctx:overlay())
        end)

        it("reading a card aloud is possible: every card says the same thing to the ear", function()
            farm({
                setup = function(w)
                    field(1, { stage = "ready", crop = "Wheat" })
                end,
            })
            ctx:frames(3)
            openBoard()
            local view = ctx:view()
            local target = ctx:buttonByKey("p:next:field:1")
            local x, y = target.rect.x + 5, target.rect.y - 5
            local said = view:describeAt(x, y)
            assert.is_not_nil(said)
            assert.is_true(Taca.Strings.has(said.stringId))
            assert.is_true(Taca.Strings.speak(said.stringId, said.args) ~= "")
        end)
    end)

    describe("scanning fields (BRD-9)", function()
        it(
            "never reads more fields in one frame than the scanner's budget, with the board open or shut",
            function()
                farm({
                    setup = function()
                        for id = 1, 40 do
                            field(id, { stage = "ready", crop = "Wheat" })
                        end
                    end,
                })
                local busiest = 0
                local total = 0
                local function watch(frames)
                    for _ = 1, frames do
                        world:clearCalls()
                        ctx:frame()
                        local scans = #world:callNames("fields.scan")
                        total = total + scans
                        busiest = math.max(busiest, scans)
                    end
                end
                watch(100)
                ctx:press("board")
                watch(400)
                assert.is_true(busiest <= 1, "busiest frame read " .. busiest)
                assert.is_true(total >= 40)
                assert.is_true(scanComplete())
            end
        )

        it("shows how far the scan has got while it runs", function()
            farm({
                setup = function()
                    for id = 1, 30 do
                        field(id, { stage = "ready", crop = "Wheat" })
                    end
                end,
            })
            ctx:frames(3)
            assert.is_true(ctx:input("board"))
            ctx:frames(2)
            assert.is_true(ctx:hasTextWith("Checking fields"))
            ctx:frames(400)
            assert.is_false(ctx:hasTextWith("Checking fields"))
        end)

        it("a field that cannot be read is skipped without stopping the others", function()
            farm({
                setup = function()
                    field(1, { stage = "ready", crop = "Wheat" })
                    field(2, { stage = "ready", crop = "Wheat" })
                    world.fieldScans[1] = nil
                end,
            })
            ctx:frames(3)
            openBoard()
            assert.is_true(ctx:hasText("Field 2: harvest"))
            assert.is_false(ctx:hasTextWith("Field 1:"))
        end)
    end)

    describe(
        "fuel, grain and animals raise items at their thresholds and clear with hysteresis",
        function()
            local TWO_SECONDS = 130

            local function attentionTexts()
                local out = {}
                for _, key in ipairs(cardKeys("attention")) do
                    out[#out + 1] = key
                end
                return out
            end

            local function has(key)
                for _, found in ipairs(attentionTexts()) do
                    if found == key then
                        return true
                    end
                end
                return false
            end

            local function settle(frames)
                ctx:frames(frames)
            end

            it("low fuel", function()
                farm()
                ctx:frames(3)
                openBoard()
                world.vehicles.t1.fuelPct = 16
                settle(TWO_SECONDS)
                assert.is_false(has("p:attention:fuel:t1"))
                world.vehicles.t1.fuelPct = 15
                settle(TWO_SECONDS)
                assert.is_true(has("p:attention:fuel:t1"))
                assert.is_true(ctx:hasText("Fendt 942: fuel low"))
                world.vehicles.t1.fuelPct = 20
                settle(TWO_SECONDS)
                assert.is_true(
                    has("p:attention:fuel:t1"),
                    "still raised inside the hysteresis band"
                )
                world.vehicles.t1.fuelPct = 21
                settle(TWO_SECONDS)
                assert.is_false(has("p:attention:fuel:t1"))
                world.vehicles.t1.fuelPct = 15
                settle(TWO_SECONDS)
                assert.is_true(has("p:attention:fuel:t1"), "and raised again")
            end)

            it("a full grain tank", function()
                farm({
                    setup = function(w)
                        w.vehicles.c1.fills = { { kind = "grain", pct = 50 } }
                    end,
                })
                ctx:frames(3)
                openBoard()
                world.vehicles.c1.fills = { { kind = "grain", pct = 89 } }
                settle(TWO_SECONDS)
                assert.is_false(has("p:attention:full:c1"))
                world.vehicles.c1.fills = { { kind = "grain", pct = 90 } }
                settle(TWO_SECONDS)
                assert.is_true(has("p:attention:full:c1"))
                assert.is_true(ctx:hasText("Claas Lexion: grain full"))
                world.vehicles.c1.fills = { { kind = "grain", pct = 86 } }
                settle(TWO_SECONDS)
                assert.is_true(has("p:attention:full:c1"))
                world.vehicles.c1.fills = { { kind = "grain", pct = 84 } }
                settle(TWO_SECONDS)
                assert.is_false(has("p:attention:full:c1"))
            end)

            it("a nearly empty seed tank", function()
                farm()
                ctx:frames(3)
                openBoard()
                world.vehicles.t1.fills = { { kind = "seed", pct = 10 } }
                settle(TWO_SECONDS)
                assert.is_true(has("p:attention:fill:t1:seed"))
                world.vehicles.t1.fills = { { kind = "seed", pct = 80 } }
                settle(TWO_SECONDS)
                assert.is_false(has("p:attention:fill:t1:seed"))
            end)

            it("hungry animals", function()
                farm({
                    setup = function(w)
                        w.animals =
                            { { id = "barn1", name = "Cow Barn", foodPct = 50, waterPct = 80 } }
                    end,
                })
                ctx:frames(3)
                openBoard()
                local function pen(food, water)
                    world.animals =
                        { { id = "barn1", name = "Cow Barn", foodPct = food, waterPct = water } }
                    settle(700)
                end
                pen(21, 80)
                assert.is_false(has("p:attention:food:barn1"))
                pen(20, 80)
                assert.is_true(has("p:attention:food:barn1"))
                assert.is_true(ctx:hasText("Cow Barn: food low"))
                pen(25, 80)
                assert.is_true(has("p:attention:food:barn1"), "inside the hysteresis band")
                pen(26, 80)
                assert.is_false(has("p:attention:food:barn1"))
                pen(60, 20)
                assert.is_true(has("p:attention:water:barn1"))
                assert.is_true(ctx:hasText("Cow Barn: water low"))
            end)

            it("an animal card has no vehicle to go to, only a way to hide it", function()
                farm({
                    setup = function(w)
                        w.animals =
                            { { id = "barn1", name = "Cow Barn", foodPct = 5, waterPct = 80 } }
                    end,
                })
                ctx:frames(700)
                openBoard()
                assert.is_true(ctx:hasText("Cow Barn: food low"))
                assert.is_true(ctx:hasText("Hide this"), "the one button reads as hiding")
                ctx:clickKey("p:attention:food:barn1")
                assert.is_false(ctx:hasText("Cow Barn: food low"))
                assert.is_nil(world.current)
            end)

            it("a new item raises a quiet toast with a sound cue", function()
                farm()
                ctx:frames(3)
                world.vehicles.t1.fuelPct = 5
                ctx:frames(TWO_SECONDS)
                assert.is_true(ctx:hasText("Fendt 942: fuel low"))
                assert.equals(1, soundsOf("notice"))
                ctx:frames(600)
                assert.equals(1, soundsOf("notice"), "not announced again while it stays low")
            end)

            it("the limits follow the settings", function()
                farm({ settings = { ["board.fuelLowPct"] = 30 } })
                ctx:frames(3)
                world.vehicles.t1.fuelPct = 28
                ctx:frames(TWO_SECONDS)
                openBoard()
                assert.is_true(has("p:attention:fuel:t1"))
            end)
        end
    )

    describe("the primary scenario", function()
        it(
            "from a cold load of the save: the board, the card, the right vehicle, drive, Start work",
            function()
                farm({
                    save = SAVE,
                    setup = function(w)
                        field(7, { stage = "ready", crop = "Wheat", ground = "stubble" })
                    end,
                })
                -- load: a card says where the player left off
                ctx:frames(10)
                assert.equals("resume", ctx:overlay())
                assert.is_true(ctx:hasText("Welcome back"))
                assert.is_true(ctx:hasText("Last drove Fendt 942"))
                -- a worker stops because the seeder is empty
                world:addJob({
                    jobId = 1,
                    vehicleId = "t1",
                    vehicleName = "Fendt 942 Vario",
                    kind = "fieldwork",
                })
                ctx:frames(5)
                world:stopJob(1, "out_of_fill")
                ctx:frames(20)

                -- one click opens the board: the worker's card and field 7
                assert.is_true(ctx:input("board"))
                ctx:frame()
                assert.equals("board", ctx:overlay())
                ctx:runUntil(function()
                    return scanComplete()
                end, 10000)
                ctx:frame()
                assert.is_true(ctx:hasText("Fendt 942: needs refill"))
                assert.is_true(ctx:hasText("Field 7: harvest"))

                -- the player clicks the seeder's card and is put in its cab
                ctx:click("Go there")
                assert.equals("t1", world.current)
                assert.is_nil(ctx:overlay())
                assert.is_false(world.cursor)

                -- drive mode: the wheel sets speed, the mouse steers
                ctx:frames(30)
                assert.equals("drive", ctx.app.services.modes:mode())
                assert.is_true(ctx:hasText("Drive"))
                ctx:press("faster")
                ctx:press("faster")
                ctx:move(0.02, 0, 5)
                ctx:frames(30)
                assert.equals(10, ctx:vehicle().targetKph)
                assert.is_true(world:lastCall("vehicle.setSteer")[2] > 0)

                -- at the field: the wheel, "Start work"
                ctx:openWheel()
                assert.is_true(ctx:wheelPick("work.start"))
                local took = ctx:runUntil(function()
                    return not ctx.app.services.sequencer:isRunning()
                end, 60000)
                assert.is_not_nil(took)
                ctx:frames(5)
                local seeder = world:tool("t1", "s1")
                assert.is_true(seeder.unfolded and seeder.lowered and seeder.on)
                assert.equals(12, ctx:vehicle().targetKph)
                assert.is_true(ctx:vehicle().assistActive)
                assert.is_true(ctx:hasText("Ready to work"))
                assert.same({}, Taca.Safe.failures())
                assert.same({}, ctx:badLogLines())
            end
        )

        it("the same, going to the combine from a Next up card", function()
            farm({
                save = SAVE,
                setup = function()
                    field(7, { stage = "ready", crop = "Wheat", ground = "stubble" })
                end,
            })
            ctx:frames(10)
            assert.is_true(ctx:input("board"))
            ctx:frame()
            ctx:runUntil(function()
                return scanComplete()
            end, 10000)
            ctx:frame()
            assert.is_true(ctx:hasText("Field 7: harvest"))
            ctx:click("Go there")
            assert.equals("c1", world.current)
            ctx:frames(10)
            assert.equals("drive", ctx.app.services.modes:mode())
            ctx:press("faster")
            assert.equals(5, ctx:vehicle().targetKph)
        end)
    end)
end)
