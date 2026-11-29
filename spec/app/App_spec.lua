-- App (ARCHITECTURE §14): lifecycle, wiring and settings, through the methods the engine calls.

local AppHelper = require("spec.app.app_helper")
local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

describe("App", function()
    local ctx, world

    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({
            settings = options.settings,
            save = options.save,
            start = options.start,
            setup = function(w)
                AppHelper.tractor(w, "t1")
                AppHelper.seeder(w, "t1")
                if options.setup ~= nil then
                    options.setup(w)
                end
            end,
        })
        world = ctx.world
        return ctx
    end

    local function countLines(part)
        local total = 0
        for _, line in ipairs(ctx.log) do
            if line:find(part, 1, true) ~= nil then
                total = total + 1
            end
        end
        return total
    end

    describe("before start and after stop", function()
        it("every method is a no-op before start and touches no port", function()
            farm({ start = false })
            ctx.app:update(16)
            ctx.app:draw()
            ctx.app:pointer(10, 10)
            assert.is_false(ctx.app:input("primary"))
            assert.is_false(ctx.app:input("stop"))
            ctx.app:stop()
            assert.same({}, world.calls)
            assert.same({}, world.draw)
            assert.same({}, world.console)
        end)

        it("every method is a no-op after stop", function()
            farm()
            world:enter("t1")
            ctx:frames(3)
            ctx.app:stop()
            world:clearCalls()
            world.draw = {}
            ctx.app:update(16)
            ctx.app:draw()
            ctx.app:pointer(10, 10)
            assert.is_false(ctx.app:input("faster"))
            assert.same({}, world.calls)
            assert.same({}, world.draw)
        end)

        it("a game save after stop writes nothing", function()
            farm()
            ctx.app:stop()
            world:clearCalls()
            world:gameSave()
            assert.same({}, world:callNames("storage.saveSave"))
        end)

        it("start after stop does nothing: the next load gets a new App", function()
            farm()
            ctx.app:stop()
            world:clearCalls()
            ctx.app:start()
            assert.same({}, world.calls)
            assert.same({}, Taca.Safe.failures())
            assert.equals(1, countLines("self-test begin"))
        end)

        it("stop twice is harmless", function()
            farm()
            ctx.app:stop()
            ctx.app:stop()
            assert.same({}, Taca.Safe.failures())
        end)

        it("stop hands the camera and the wheel back, closes the overlay and the cursor", function()
            farm()
            world:enter("t1")
            ctx:frame()
            assert.is_false(world.lookEnabled)
            assert.is_false(world.zoomEnabled)
            ctx:press("board")
            assert.is_true(world.cursor)
            ctx.app:stop()
            assert.is_true(world.lookEnabled)
            assert.is_true(world.zoomEnabled)
            assert.is_false(world.cursor)
            assert.is_nil(ctx:overlay())
        end)

        it("stop undoes a pause the board made, never one the player made", function()
            farm({ settings = { ["board.pause"] = true } })
            ctx:press("board")
            assert.is_true(world.paused)
            ctx.app:stop()
            assert.is_false(world.paused)

            farm({ settings = { ["board.pause"] = true } })
            world.paused = true
            ctx:press("board")
            ctx.app:stop()
            assert.is_true(world.paused)
        end)

        it("stop cancels a running work sequence", function()
            farm({
                setup = function(w)
                    w.foldDelayMs = 5000
                    w:enter("t1")
                end,
            })
            ctx:frame()
            ctx:run("work.start")
            ctx:frames(3)
            assert.is_true(ctx.app.services.sequencer:isRunning())
            ctx.app:stop()
            assert.is_false(ctx.app.services.sequencer:isRunning())
        end)

        it("stops listening to worker events", function()
            farm()
            ctx:frame()
            ctx.app:stop()
            world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            assert.equals(0, ctx.app.services.jobs:count())
            assert.is_nil(world.aiListener)
        end)
    end)

    describe("start", function()
        it("twice does the work once", function()
            farm()
            local commands = #ctx.app.services.registry:list()
            local views = ctx.app.services.overlays.views
            ctx.app:start()
            assert.equals(commands, #ctx.app.services.registry:list())
            assert.equals(views, ctx.app.services.overlays.views)
            assert.equals(5, #world:callNames("game.registerConsole"))
            assert.equals(1, countLines("self-test begin"))
        end)

        it("is on from the first frame with no enabling step (CTL-9)", function()
            farm({
                setup = function(w)
                    w:enter("t1")
                end,
            })
            ctx:frame()
            ctx:move(0.1, 0)
            assert.near(0.2, ctx:vehicle().steer, 1e-9)
            assert.equals("drive", ctx.app.services.modes:mode())
            assert.is_true(ctx:hasText("Drive"))
        end)

        it("registers the five console commands", function()
            farm()
            for _, name in ipairs({ "tacaRun", "tacaList", "tacaDump", "tacaOverlay", "tacaCheck" }) do
                assert.is_not_nil(world.console[name], name)
            end
        end)

        it("writes one clean self-test block", function()
            farm()
            assert.equals(1, countLines("self-test begin"))
            assert.equals(1, countLines("self-test end: OK"))
            assert.equals(1, countLines("desc version: " .. Taca.DESC_VERSION))
        end)
    end)

    describe("settings take effect live (CFG-2)", function()
        it("the speed step", function()
            farm({
                setup = function(w)
                    w:enter("t1")
                end,
            })
            ctx:frame()
            ctx.app.services.settings:set("speed.stepKph", 10)
            ctx:press("faster")
            assert.equals(10, ctx.app.services.speed:signedKph())
        end)

        it("the rate limit between presses of one command", function()
            farm({
                setup = function(w)
                    w:enter("t1")
                end,
            })
            ctx:frame()
            assert.matches("ok", ctx:run("vehicle.lights"))
            assert.matches("too_soon", ctx:run("vehicle.lights"))
            ctx.app.services.settings:set("input.minIntervalMs", 0)
            assert.matches("ok", ctx:run("vehicle.lights"))
        end)

        it("the look return time", function()
            farm({
                setup = function(w)
                    w:enter("t1")
                end,
            })
            ctx:frame()
            ctx.app.services.settings:set("look.returnSec", 2)
            ctx:press("look")
            ctx:frames(30, 100)
            assert.equals("drive", ctx.app.services.modes:mode())
        end)

        it("the attention thresholds", function()
            farm({
                setup = function(w)
                    w.vehicles.t1.fuelPct = 25
                end,
            })
            ctx:frames(5)
            assert.equals(0, ctx.app.services.attention:count())
            ctx.app.services.settings:set("board.fuelLowPct", 30)
            ctx:frames(130)
            assert.equals(1, ctx.app.services.attention:count())
        end)

        it("the log level", function()
            farm()
            ctx.app.services.settings:set("diag.logLevel", "debug")
            assert.equals("DEBUG", Taca.Log.level())
            ctx.app.services.settings:set("diag.logLevel", "error")
            assert.equals("ERROR", Taca.Log.level())
        end)

        it("an Irish choice with no table yet leaves English in place", function()
            farm()
            ctx.app.services.settings:set("ui.language", "ga")
            assert.equals("en", Taca.Strings.language())
            ctx:frame()
            assert.is_true(ctx:hasText("Walk"))
        end)

        it("a stored settings file is applied at start", function()
            farm({ settings = { ["speed.stepKph"] = 2, ["diag.logLevel"] = "info" } })
            assert.equals(2, ctx.app.services.speed.stepKph)
            assert.equals("INFO", Taca.Log.level())
        end)
    end)

    describe("saving", function()
        it("writes a versioned save when the game saves", function()
            farm()
            ctx:frame()
            world:gameSave()
            assert.equals(1, world.save.version)
            assert.is_table(world.save.fleet)
            assert.is_table(world.save.activity)
            assert.is_table(world.save.modes)
        end)

        it("writes the save again on every game save", function()
            farm()
            world:gameSave()
            world:gameSave()
            assert.equals(2, #world:callNames("storage.saveSave"))
        end)

        it("records what the player did, so the next load can say where they left off", function()
            farm()
            ctx:frame()
            ctx:run("fleet.enter id=t1")
            world:gameSave()
            local entries = world.save.activity.entries
            assert.equals(1, #entries)
            assert.equals("act.entered", entries[1].stringId)
            assert.equals("t1", entries[1].vehicleId)
        end)

        it("does not record a command that failed", function()
            farm()
            ctx:frame()
            ctx:run("fleet.enter id=ghost")
            world:gameSave()
            assert.equals(0, #world.save.activity.entries)
        end)

        it("survives a save file that is not a table", function()
            farm({ save = "junk" })
            ctx:frames(3)
            assert.same({}, Taca.Safe.failures())
        end)

        it("survives a save with nonsense inside", function()
            farm({
                save = {
                    version = 1,
                    fleet = { tags = "x", favourites = 5, crews = { 1, 2 } },
                    activity = { entries = { 1, "two", { stringId = 3 } } },
                    modes = { vehicleMode = "flying" },
                },
            })
            ctx:frames(3)
            assert.same({}, Taca.Safe.failures())
            for _, line in ipairs(ctx.log) do
                assert.is_nil(line:find("ERROR", 1, true), line)
            end
        end)
    end)

    describe("a clashing mod (CMP-1)", function()
        it("raises one warning toast and one log line", function()
            farm({
                setup = function(w)
                    w.mods = { "FS25_Taca", "FS25_MouseSteering" }
                end,
            })
            assert.equals(1, countLines("conflicting mod loaded"))
            ctx:frame()
            assert.is_true(ctx:hasText("Turn off Mouse Steering"))
            assert.equals("urgent", world.sounds[1])
        end)

        it("says nothing when no clashing mod is loaded", function()
            farm({
                setup = function(w)
                    w.mods = { "FS25_Taca", "FS25_SomethingElse" }
                end,
            })
            ctx:frames(3)
            assert.equals(0, countLines("conflicting mod loaded"))
        end)

        it("names each clashing mod once", function()
            farm({
                setup = function(w)
                    w.mods = { "FS25_Taca", "FS25_MouseSteering", "FS25_MouseDriving" }
                end,
            })
            assert.equals(2, countLines("conflicting mod loaded"))
        end)
    end)

    describe("draw", function()
        it("also does the slow work while the game is paused and update is not called", function()
            farm()
            world.paused = true
            world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            world:stopJob(1, "out_of_fill")
            for _ = 1, 3 do
                world:advance(100)
                world.draw = {}
                ctx.app:draw()
                ctx:collect()
            end
            assert.equals(1, #ctx.app.toastView:rects())
            -- and the toast expires with time even though update never runs
            world:advance(20000)
            world.draw = {}
            ctx.app:draw()
            assert.equals(0, #ctx.app.toastView:rects())
        end)

        it("a view that throws does not break the frame", function()
            farm({
                setup = function(w)
                    w:enter("t1")
                end,
            })
            ctx:frame()
            ctx.app.services.overlays.views.wheel.draw = function()
                error("boom")
            end
            ctx:press("wheel")
            assert.equals("wheel", ctx:overlay())
            ctx:frames(3)
            assert.is_true(ctx:hasText("Drive"))
            assert.same({ "view.draw" }, Taca.Safe.failures())
            -- and the wheel still closes
            ctx:frames(20)
            ctx:press("wheel")
            assert.is_nil(ctx:overlay())
        end)

        it("a view that throws in update or click does not break the frame either", function()
            farm({
                setup = function(w)
                    w:enter("t1")
                end,
            })
            ctx:frame()
            local wheel = ctx.app.services.overlays.views.wheel
            ctx:press("wheel")
            wheel.update = function()
                error("boom")
            end
            wheel.click = function()
                error("boom")
            end
            ctx:frames(3)
            assert.is_true(ctx.app:input("primary"))
            ctx:frame()
            assert.is_not_nil(next(Taca.Safe.failures()))
        end)
    end)

    describe("the fleet reading", function()
        local function countReads()
            local reads = 0
            local list = ctx.ports.fleet.list
            ctx.ports.fleet.list = function()
                reads = reads + 1
                return list()
            end
            return function()
                return reads
            end
        end

        it("is not taken again on every frame a screen is open", function()
            farm()
            ctx:frames(3)
            local reads = countReads()
            ctx:press("board")
            ctx:frames(60)
            -- once as the board opens, then every 2 s
            assert.is_true(reads() <= 2, reads() .. " reads in a second")
        end)

        it("is fresh when a screen opens", function()
            farm()
            ctx:frames(3)
            local reads = countReads()
            world:enter("t1")
            ctx:press("board")
            ctx:frame()
            assert.equals(1, reads())
        end)
    end)

    describe("the game's own menu", function()
        it("closes a Taca screen and leaves the cursor to the menu", function()
            farm()
            ctx:press("board")
            assert.equals("board", ctx:overlay())
            assert.is_true(world.cursor)
            world.menuOpen = true
            ctx:frame()
            assert.is_nil(ctx:overlay())
            assert.is_true(world.cursor)
        end)

        it("closes the Action Wheel too, and its click goes to the menu", function()
            farm({
                setup = function(w)
                    w:enter("t1")
                end,
            })
            ctx:frame()
            ctx:openWheel()
            world.menuOpen = true
            assert.is_false(ctx.app:input("primary"))
            assert.equals("wheel", ctx:overlay())
            ctx:frame()
            assert.is_nil(ctx:overlay())
        end)

        it("gives back a pause the Farm Board made", function()
            farm({ settings = { ["board.pause"] = true } })
            ctx:press("board")
            assert.is_true(world.paused)
            world.menuOpen = true
            ctx:frame()
            assert.is_false(world.paused)
        end)

        it("leaves every input to the menu", function()
            farm({
                setup = function(w)
                    w:enter("t1")
                end,
            })
            ctx:frame()
            world.menuOpen = true
            for _, name in ipairs(Taca.InputRouter.INPUTS) do
                assert.is_false(ctx.app:input(name), name)
            end
        end)
    end)

    describe("a Load of the game's rules", function()
        it("has no forbidden word in a command id, port name or console command", function()
            farm()
            local ok, problems = Taca.Commands.audit(ctx.app.services.registry, ctx.ports)
            assert.same({}, problems)
            assert.is_true(ok)
            for name in pairs(world.console) do
                local lower = name:lower()
                for _, word in ipairs(Taca.Commands.FORBIDDEN_WORDS) do
                    assert.is_nil(lower:find(word, 1, true), name .. " contains " .. word)
                end
            end
        end)
    end)

    it("builds from nothing but ports", function()
        Load.upTo("app")
        local ports = FakePorts.new()
        local app = Taca.App.new(ports)
        app:start()
        app:update(16)
        app:draw()
        app:stop()
    end)
end)
