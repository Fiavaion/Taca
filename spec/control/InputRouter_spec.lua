-- InputRouter (ARCHITECTURE §14, D7): what each discrete input means in each situation, which
-- command it dispatches, and whether Taca used it (true) or left it to the game (false).
-- Dispatched commands are read from the registry's result listener, so the table shows what
-- really ran, including a command that was refused.

local AppHelper = require("spec.app.app_helper")

describe("InputRouter", function()
    local ctx, dispatched

    local function start(setup, settings)
        local merged = { ["input.minIntervalMs"] = 0 }
        for key, value in pairs(settings or {}) do
            merged[key] = value
        end
        ctx = AppHelper.new({
            settings = merged,
            setup = function(world)
                AppHelper.tractor(world, "t1", { hasToolAxes = true })
                setup(world)
            end,
        })
        ctx:frame()
        dispatched = {}
        ctx.app.services.registry:onResult(function(result)
            dispatched[#dispatched + 1] = result.id
        end)
    end

    local ROWS = {
        {
            name = "vehicle, drive",
            setup = function()
                start(function(w)
                    w:enter("t1")
                end)
            end,
        },
        {
            name = "vehicle, look",
            setup = function()
                start(function(w)
                    w:enter("t1")
                end)
                ctx:press("look")
                dispatched = {}
            end,
        },
        {
            name = "vehicle, tool",
            setup = function()
                start(function(w)
                    w:enter("t1")
                end)
                ctx:press("tool")
                assert.equals("tool", ctx.app.services.modes:mode())
                dispatched = {}
            end,
        },
        {
            name = "foot",
            setup = function()
                start(function() end)
            end,
        },
        {
            name = "Action Wheel open",
            setup = function()
                start(function(w)
                    w:enter("t1")
                end)
                ctx:openWheel()
                dispatched = {}
            end,
        },
        {
            name = "Farm Board open",
            setup = function()
                start(function(w)
                    w:enter("t1")
                end)
                ctx:press("board")
                assert.equals("board", ctx:overlay())
                dispatched = {}
            end,
        },
        {
            name = "game menu open",
            setup = function()
                start(function(w)
                    w:enter("t1")
                end)
                ctx.world.menuOpen = true
            end,
        },
        {
            name = "worker driving",
            setup = function()
                start(function(w)
                    w:enter("t1")
                end)
                ctx.world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
                ctx:frame()
                dispatched = {}
            end,
        },
    }

    local NONE = {}
    local function row(commands, used)
        return { commands = commands, used = used }
    end

    -- input -> { commands dispatched, used }
    local EXPECTED = {
        ["vehicle, drive"] = {
            primary = row(NONE, false),
            look = row({ "mode.look" }, true),
            tool = row({ "mode.tool" }, true),
            wheel = row({ "game.wheel" }, true),
            board = row({ "game.board" }, true),
            stop = row({ "vehicle.stop" }, true),
            faster = row({ "vehicle.speed.up" }, true),
            slower = row({ "vehicle.speed.down" }, true),
        },
        ["vehicle, look"] = {
            primary = row(NONE, false),
            look = row({ "mode.look" }, true),
            tool = row({ "mode.tool" }, true),
            wheel = row({ "game.wheel" }, true),
            board = row({ "game.board" }, true),
            stop = row({ "vehicle.stop" }, true),
            faster = row({ "vehicle.speed.up" }, true),
            slower = row({ "vehicle.speed.down" }, true),
        },
        ["vehicle, tool"] = {
            primary = row({ "mode.toolaxes" }, true),
            look = row({ "mode.look" }, true),
            tool = row({ "mode.tool" }, true),
            wheel = row({ "game.wheel" }, true),
            board = row({ "game.board" }, true),
            stop = row({ "vehicle.stop" }, true),
            faster = row({ "vehicle.speed.up" }, true),
            slower = row({ "vehicle.speed.down" }, true),
        },
        ["foot"] = {
            primary = row(NONE, false),
            look = row(NONE, false),
            tool = row(NONE, false),
            wheel = row({ "game.wheel" }, true),
            board = row({ "game.board" }, true),
            stop = row({ "walk.stop" }, true),
            faster = row({ "walk.faster" }, true),
            slower = row({ "walk.slower" }, true),
        },
        ["Action Wheel open"] = {
            primary = row(NONE, true),
            look = row({ "overlay.close" }, true),
            tool = row(NONE, true),
            wheel = row({ "game.wheel" }, true),
            board = row({ "game.board" }, true),
            stop = row({ "vehicle.stop" }, true),
            faster = row(NONE, true),
            slower = row(NONE, true),
        },
        ["Farm Board open"] = {
            primary = row(NONE, true),
            look = row({ "overlay.close" }, true),
            tool = row(NONE, true),
            wheel = row({ "game.wheel" }, true),
            board = row({ "game.board" }, true),
            stop = row({ "vehicle.stop" }, true),
            faster = row(NONE, true),
            slower = row(NONE, true),
        },
        ["game menu open"] = {
            primary = row(NONE, false),
            look = row(NONE, false),
            tool = row(NONE, false),
            wheel = row(NONE, false),
            board = row(NONE, false),
            stop = row(NONE, false),
            faster = row(NONE, false),
            slower = row(NONE, false),
        },
        ["worker driving"] = {
            primary = row(NONE, false),
            look = row({ "mode.look" }, true),
            tool = row({ "mode.tool" }, true),
            wheel = row({ "game.wheel" }, true),
            board = row({ "game.board" }, true),
            stop = row({ "vehicle.stop" }, true),
            -- the wheel is the game's again while a worker drives
            faster = row({ "vehicle.speed.up" }, false),
            slower = row({ "vehicle.speed.down" }, false),
        },
    }

    for _, rowDef in ipairs(ROWS) do
        describe(rowDef.name, function()
            for _, input in ipairs({
                "primary",
                "look",
                "tool",
                "wheel",
                "board",
                "stop",
                "faster",
                "slower",
            }) do
                local expected = EXPECTED[rowDef.name][input]
                it(input .. " dispatches " .. table.concat(expected.commands, ",") .. "", function()
                    rowDef.setup()
                    local used = ctx.app:input(input)
                    assert.same(expected.commands, dispatched)
                    assert.equals(expected.used, used)
                end)
            end

            -- SPK-2..4: the speech and voice buttons mean the same everywhere except in the
            -- game's own menus, where Taca takes no input.
            local SPEECH = { read = "speech.read", again = "speech.again", listen = "voice.listen" }
            for input, command in pairs(SPEECH) do
                it(input .. " is the speech button in every state but the game's menu", function()
                    rowDef.setup()
                    local used = ctx.app:input(input)
                    if rowDef.name == "game menu open" then
                        assert.same({}, dispatched)
                        assert.is_false(used)
                    else
                        assert.same({ command }, dispatched)
                        assert.is_true(used)
                    end
                end)
            end
        end)
    end

    it("lists exactly the inputs the engine can send", function()
        AppHelper.new({ start = false })
        assert.same({
            "primary",
            "look",
            "tool",
            "wheel",
            "board",
            "stop",
            "faster",
            "slower",
            "read",
            "again",
            "listen",
        }, Taca.InputRouter.INPUTS)
    end)

    describe("Stop (CTL-3)", function()
        it("stops the vehicle in every vehicle row, whatever the setpoint", function()
            for _, name in ipairs({
                "vehicle, drive",
                "vehicle, look",
                "vehicle, tool",
                "Action Wheel open",
                "Farm Board open",
                "worker driving",
            }) do
                for _, rowDef in ipairs(ROWS) do
                    if rowDef.name == name then
                        rowDef.setup()
                        ctx.app.services.speed:set(20, 1)
                        ctx:vehicle().speedKph = 20
                        assert.is_true(ctx.app:input("stop"), name)
                        assert.equals(0, ctx.app.services.speed:signedKph(), name)
                        assert.equals(0, ctx:vehicle().targetKph, name)
                        assert.is_not_nil(ctx.world:lastCall("vehicle.stop"), name)
                    end
                end
            end
        end)

        it("stops a worker that is driving", function()
            ROWS[8].setup()
            ctx.app:input("stop")
            assert.is_false(ctx:vehicle().workerActive)
        end)

        it("is not held up by a recent press of another command", function()
            start(function(w)
                w:enter("t1")
            end, { ["input.minIntervalMs"] = 600 })
            ctx.app:input("faster")
            ctx.app:input("faster")
            ctx.app:input("stop")
            ctx.app:input("stop")
            assert.equals(0, ctx.app.services.speed:signedKph())
            assert.equals(2, #ctx.world:callNames("vehicle.stop"))
        end)

        it("stops the walk on foot", function()
            start(function() end)
            ctx:run("mode.walk")
            ctx:frame()
            assert.is_true(ctx.app:input("stop"))
            ctx:frame()
            assert.equals(0, ctx.app.services.pace:level())
        end)

        it("stops the walk on foot even right after it was latched", function()
            start(function() end, { ["input.minIntervalMs"] = 250 })
            ctx:run("mode.walk")
            ctx.app:input("stop")
            assert.equals(0, ctx.app.services.pace:level())
        end)

        it("cancels a running work sequence", function()
            start(function(w)
                AppHelper.seeder(w, "t1")
                w.foldDelayMs = 3000
                w:enter("t1")
            end)
            assert.matches("ok", ctx:run("work.start"))
            ctx:frames(5)
            assert.is_true(ctx.app.services.sequencer:isRunning())
            ctx.app:input("stop")
            assert.is_false(ctx.app.services.sequencer:isRunning())
        end)
    end)

    describe("smart click (CTL-12)", function()
        it("runs the hinted action when the setting is on and something is in range", function()
            start(function(w)
                w:vehicle("t1").attachTarget = { id = "p1", name = "Plough", kind = "plough" }
                w:enter("t1")
            end, { ["input.smartClick"] = true })
            assert.is_true(ctx.app:input("primary"))
            assert.same({ "tool.attach", "smart.click" }, dispatched)
            assert.equals(1, #ctx:vehicle().tools)
        end)

        it("is not used when nothing is in range, so the game keeps the click", function()
            start(function(w)
                w:enter("t1")
            end, { ["input.smartClick"] = true })
            assert.is_false(ctx.app:input("primary"))
            assert.same({}, dispatched)
        end)

        it("says nothing for an ordinary click, with smart click on or off", function()
            for _, on in ipairs({ true, false }) do
                start(function(w)
                    w:enter("t1")
                end, { ["input.smartClick"] = on })
                ctx.app:input("primary")
                ctx:frame()
                assert.is_nil(ctx.app.hintBar:current())
            end
        end)

        it("gets in the nearest vehicle on foot", function()
            start(function(w)
                w.enterTarget = { id = "t1", name = "Fendt 942 Vario" }
            end, { ["input.smartClick"] = true })
            assert.is_true(ctx.app:input("primary"))
            assert.equals("t1", ctx.world.current)
        end)
    end)

    describe("under an overlay", function()
        it("uses every click of the main button, wherever the pointer is", function()
            start(function(w)
                w:enter("t1")
            end)
            ctx:press("board")
            for _, at in ipairs({ { 0, 0 }, { 960, 540 }, { 5000, 5000 }, { -10, -10 } }) do
                ctx.app:pointer(at[1], at[2])
                assert.is_true(ctx.app:input("primary"))
            end
        end)

        it("closes the wheel with the look button, as the game's own menus do", function()
            start(function(w)
                w:enter("t1")
            end)
            ctx:openWheel()
            ctx.app:input("look")
            ctx:frame()
            assert.is_nil(ctx:overlay())
        end)

        it("does not change the speed setpoint", function()
            start(function(w)
                w:enter("t1")
            end)
            ctx.app:input("faster")
            ctx:openWheel()
            ctx.app:input("faster")
            ctx.app:input("slower")
            ctx.app:input("slower")
            assert.equals(5, ctx.app.services.speed:signedKph())
        end)
    end)

    describe("unknown input names", function()
        it("are left to the game and dispatch nothing", function()
            start(function(w)
                w:enter("t1")
            end)
            for _, name in ipairs({ "", "jump", "PRIMARY", "primary ", "wheel.more" }) do
                assert.is_false(ctx.app:input(name), name)
            end
            assert.same({}, dispatched)
        end)

        it("are left to the game under an overlay too", function()
            start(function(w)
                w:enter("t1")
            end)
            ctx:openWheel()
            dispatched = {}
            assert.is_false(ctx.app:input("jump"))
            assert.same({}, dispatched)
        end)
    end)
end)
