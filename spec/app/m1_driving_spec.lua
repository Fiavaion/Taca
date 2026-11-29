-- M1, command core and one-handed driving: each `it` is named after a line of PRD §8 M1 (or
-- the requirement it checks) and is driven only through the app's own methods and the
-- simulated farm. Console use is limited to what the line itself says ("from the console").

local AppHelper = require("spec.app.app_helper")

describe("M1 acceptance", function()
    local ctx, world

    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({
            settings = options.settings,
            save = options.save,
            setup = function(w)
                AppHelper.tractor(w, "t1")
                AppHelper.seeder(w, "t1")
                w:enter("t1")
                if options.setup ~= nil then
                    options.setup(w)
                end
            end,
        })
        world = ctx.world
        ctx:frame()
        world:clearCalls()
        return ctx
    end

    local function lastSteer()
        return world:lastCall("vehicle.setSteer")[2]
    end

    local function presses(name, times)
        for _ = 1, times do
            ctx:press(name)
        end
    end

    local function drawnIcon(id)
        for _, icon in ipairs(ctx:icons()) do
            if icon.icon == id then
                return true
            end
        end
        return false
    end

    it(
        "the owner drives a tractor from the farm to a field and back using the mouse only",
        function()
            farm()
            -- Only mouse movement, the mouse wheel and the main/look buttons are used below.
            presses("faster", 4)
            assert.equals(20, ctx:vehicle().targetKph)

            -- out of the yard: turn right, then straighten up
            ctx:move(0.02, 0, 10)
            local turned = lastSteer()
            assert.is_true(turned > 0.2 and turned < 1)
            ctx:frames(30)
            assert.equals(turned, lastSteer())
            ctx:move(-0.02, 0, 10)
            assert.near(0, lastSteer(), 1e-9)

            -- a look round at the field, then back to driving
            ctx:press("look")
            ctx:move(0.2, 0.1, 5)
            assert.near(0, lastSteer(), 1e-9)
            ctx:frames(20)
            ctx:press("look")
            assert.equals("drive", ctx.app.services.modes:mode())

            -- reverse out of the gateway
            presses("slower", 5)
            assert.equals(-1, ctx:vehicle().targetDirection)
            assert.equals(5, ctx:vehicle().targetKph)
            presses("faster", 1)
            assert.equals(0, ctx.app.services.speed:signedKph())

            -- and home again, parking with the wheel
            presses("faster", 3)
            ctx:move(-0.02, 0, 5)
            ctx:frames(10)
            presses("slower", 3)
            ctx:frames(5)
            assert.equals(0, ctx.app.services.speed:signedKph())
            assert.equals(0, ctx:vehicle().speedKph)
            -- no keyboard-only input name was needed: nothing but these inputs was sent
            assert.same({}, Taca.Safe.failures())
        end
    )

    it(
        "wheel up and down moves through reverse, stop and forward; the vehicle holds each setpoint with no input",
        function()
            farm()
            local expected = {
                { "faster", 5, 1 },
                { "faster", 10, 1 },
                { "slower", 5, 1 },
                { "slower", 0, 1 },
                { "slower", 5, -1 },
                { "slower", 10, -1 },
                { "faster", 5, -1 },
                { "faster", 0, 1 },
                { "faster", 5, 1 },
            }
            for _, step in ipairs(expected) do
                ctx:press(step[1])
                world:clearCalls()
                ctx:frames(25)
                local sent = world:lastCall("vehicle.setTargetSpeed")
                if step[2] == 0 then
                    -- stopped: either the brake is held to zero or the pedals are left alone
                    if sent ~= nil then
                        assert.equals(0, sent[2])
                    end
                    assert.equals(0, ctx:vehicle().speedKph)
                else
                    assert.equals(step[2], sent[2])
                    assert.equals(step[3], sent[3])
                    assert.equals(25, #world:callNames("vehicle.setTargetSpeed"))
                end
            end
        end
    )

    it(
        "one click enters Look; the camera moves freely; the wheels hold their angle; one click returns to Drive",
        function()
            farm()
            ctx:move(0.1, 0)
            local angle = lastSteer()
            assert.is_false(world.lookEnabled)
            assert.is_true(ctx:input("look"))
            ctx:frame()
            assert.equals("look", ctx.app.services.modes:mode())
            assert.is_true(world.lookEnabled)
            ctx:move(0.3, 0.2, 10)
            ctx:move(-0.3, -0.2, 10)
            assert.equals(angle, lastSteer())
            ctx:frames(20)
            assert.is_true(ctx:input("look"))
            ctx:frame()
            assert.equals("drive", ctx.app.services.modes:mode())
            assert.is_false(world.lookEnabled)
            assert.equals(angle, lastSteer())
        end
    )

    it("the mode indicator always matches the actual mode, and is readable in greyscale", function()
        farm()
        local function shows(word, icon)
            assert.is_true(ctx:hasText(word), word)
            -- greyscale: the word and a shape (icon) both say it, not colour alone
            assert.is_true(drawnIcon(icon), icon)
        end
        shows("Drive", "mode_drive")
        ctx:press("look")
        shows("Look", "mode_look")
        ctx:frames(20)
        ctx:press("look")
        shows("Drive", "mode_drive")
        ctx:openWheel()
        shows("Drive", "mode_drive")
        ctx:frames(20)
        ctx:press("wheel")
        world:leave()
        ctx:frame()
        shows("Walk", "mode_walk")
        world:enter("t1")
        world:vehicle().hasToolAxes = true
        ctx:frame()
        ctx:press("tool")
        shows("Tool", "mode_tool")
    end)

    it("the mode indicator follows an automatic return from Look to Drive", function()
        farm()
        ctx:press("look")
        assert.is_true(ctx:hasText("Look"))
        ctx:frames(50, 100)
        assert.is_true(ctx:hasText("Drive"))
        assert.is_false(ctx:hasText("Look"))
    end)

    it("the stop key stops the vehicle from any mode", function()
        local situations = {
            drive = function() end,
            look = function()
                ctx:press("look")
            end,
            tool = function()
                world:vehicle().hasToolAxes = true
                ctx:press("tool")
            end,
            wheel = function()
                ctx:openWheel()
            end,
            board = function()
                ctx:press("board")
            end,
            assist = function()
                ctx:run("assist.steer")
            end,
        }
        for name, setup in pairs(situations) do
            farm()
            presses("faster", 4)
            ctx:frames(20)
            setup()
            ctx:frames(3)
            world:clearCalls()
            assert.is_true(ctx:input("stop"), name)
            ctx:frame()
            assert.is_not_nil(world:lastCall("vehicle.stop"), name)
            assert.equals(0, ctx.app.services.speed:signedKph(), name)
            assert.equals(0, ctx:vehicle().speedKph, name)
            ctx:frames(10)
            for _, call in ipairs(world.calls) do
                if call[1] == "vehicle.setTargetSpeed" then
                    assert.equals(0, call[2], name)
                end
            end
        end
    end)

    it("with steering assist on, mouse movement does not disturb the line", function()
        farm()
        assert.matches("ok", ctx:run("assist.steer"))
        ctx:frame()
        assert.is_true(ctx:vehicle().assistActive)
        world:clearCalls()
        ctx:move(0.5, 0.2, 10)
        ctx:move(-0.5, 0, 10)
        assert.equals(0, #world:callNames("vehicle.setSteer"))
    end)

    it("loading a save puts the player straight into Drive mode with no extra input", function()
        farm({
            save = {
                version = 1,
                fleet = {},
                activity = { entries = {} },
                modes = { vehicleMode = "drive" },
            },
        })
        assert.equals("drive", ctx.app.services.modes:mode())
        ctx:move(0.1, 0)
        assert.near(0.2, lastSteer(), 1e-9)
    end)

    it("a brand-new game needs no enabling step either (CTL-9)", function()
        farm()
        assert.equals("drive", ctx.app.services.modes:mode())
        assert.is_true(ctx:hasText("Drive"))
        ctx:move(0.1, 0)
        assert.near(0.2, lastSteer(), 1e-9)
    end)

    describe(
        "every command in the Vehicle and Assists groups runs from the console and reads back the expected state",
        function()
            local function run(text)
                local answer = ctx:run(text)
                -- the same command again must not be refused as an accidental repeat
                ctx:frames(20)
                return answer
            end

            before_each(function()
                farm({
                    setup = function(w)
                        w:vehicle("t1").canStartWorker = true
                    end,
                })
            end)

            it("vehicle.engine", function()
                assert.equals("vehicle.engine: ok", run("vehicle.engine on=false"))
                assert.is_false(ctx:vehicle().motorOn)
                assert.equals("vehicle.engine: ok", run("vehicle.engine on=true"))
                assert.is_true(ctx:vehicle().motorOn)
                assert.equals("vehicle.engine: ok", run("vehicle.engine"))
                assert.is_false(ctx:vehicle().motorOn)
            end)

            it("vehicle.stop", function()
                presses("faster", 3)
                ctx:frames(3)
                assert.equals(15, ctx:vehicle().speedKph)
                assert.equals("vehicle.stop: ok", run("vehicle.stop"))
                assert.equals(0, ctx:vehicle().speedKph)
                assert.equals(0, ctx.app.services.speed:signedKph())
            end)

            it("vehicle.speed.up, .down and .set", function()
                assert.equals("vehicle.speed.up: ok", run("vehicle.speed.up"))
                assert.equals(5, ctx:vehicle().targetKph)
                assert.equals("vehicle.speed.down: ok", run("vehicle.speed.down"))
                assert.equals("vehicle.speed.set: ok", run("vehicle.speed.set kph=12"))
                assert.equals(12, ctx:vehicle().targetKph)
                assert.equals(1, ctx:vehicle().targetDirection)
                assert.equals("vehicle.speed.set: ok", run("vehicle.speed.set kph=7 direction=-1"))
                assert.equals(7, ctx:vehicle().targetKph)
                assert.equals(-1, ctx:vehicle().targetDirection)
                assert.matches("failed", run("vehicle.speed.set kph=-4"))
                assert.matches("failed", run("vehicle.speed.set"))
            end)

            it("vehicle.cruise", function()
                run("vehicle.speed.set kph=14")
                run("vehicle.stop")
                ctx:vehicle().speedKph = 14
                assert.equals("vehicle.cruise: ok", run("vehicle.cruise on=true"))
                assert.equals(14, ctx.app.services.speed:signedKph())
                assert.equals("vehicle.cruise: ok", run("vehicle.cruise on=false"))
                assert.equals(0, ctx.app.services.speed:signedKph())
            end)

            it("vehicle.cruise says the engine is off", function()
                run("vehicle.engine on=false")
                assert.matches("engine_off", run("vehicle.cruise"))
            end)

            it("vehicle.lights and vehicle.beacon", function()
                assert.equals("vehicle.lights: ok", run("vehicle.lights"))
                assert.is_true(ctx:vehicle().lightsOn)
                assert.equals("vehicle.lights: ok", run("vehicle.lights"))
                assert.is_false(ctx:vehicle().lightsOn)
                assert.equals("vehicle.beacon: ok", run("vehicle.beacon on=true"))
                assert.is_true(ctx:vehicle().beaconOn)
                assert.matches("already", run("vehicle.beacon on=true"))
            end)

            it("vehicle.direction", function()
                assert.equals(1, ctx:vehicle().direction)
                assert.equals("vehicle.direction: ok", run("vehicle.direction"))
                assert.equals(-1, ctx:vehicle().direction)
                assert.equals("vehicle.direction: ok", run("vehicle.direction"))
                assert.equals(1, ctx:vehicle().direction)
            end)

            it("vehicle.camera", function()
                assert.equals("vehicle.camera: ok", run("vehicle.camera"))
                assert.equals(1, #world:callNames("vehicle.nextCamera"))
            end)

            it("vehicle.lookbehind is a latch", function()
                assert.equals("vehicle.lookbehind: ok", run("vehicle.lookbehind"))
                assert.is_true(world:lastCall("vehicle.lookBehind")[2])
                assert.equals("vehicle.lookbehind: ok", run("vehicle.lookbehind"))
                assert.is_false(world:lastCall("vehicle.lookBehind")[2])
            end)

            it("assist.worker starts and stops a worker", function()
                assert.equals("assist.worker: ok", run("assist.worker"))
                assert.is_true(ctx:vehicle().workerActive)
                assert.equals(1, #ctx.ports.ai.activeJobs())
                assert.equals("assist.worker: ok", run("assist.worker"))
                assert.is_false(ctx:vehicle().workerActive)
                assert.equals(0, #ctx.ports.ai.activeJobs())
            end)

            it("assist.worker says not ready when the vehicle cannot start one", function()
                ctx:vehicle().canStartWorker = false
                assert.matches("not_ready", run("assist.worker"))
            end)

            it("assist.steer and assist.lines", function()
                assert.equals("assist.steer: ok", run("assist.steer"))
                assert.is_true(ctx:vehicle().assistActive)
                assert.equals("assist.steer: ok", run("assist.steer"))
                assert.is_false(ctx:vehicle().assistActive)
                assert.equals("assist.lines: ok", run("assist.lines"))
                assert.is_true(ctx:vehicle().assistLines)
                assert.equals("assist.lines: ok", run("assist.lines"))
                assert.is_false(ctx:vehicle().assistLines)
            end)

            it("assist.steer and assist.lines say no auto steer where there is none", function()
                ctx:vehicle().assistAvailable = false
                assert.matches("assist_unavailable", run("assist.steer"))
                assert.matches("assist_unavailable", run("assist.lines"))
            end)

            it(
                "a command that changes nothing in the game is not reported as done (CMD-4)",
                function()
                    ctx.ports.vehicle.setLights = function()
                        return true
                    end
                    assert.matches("failed", run("vehicle.lights"))
                end
            )
        end
    )

    it("the speed and steering settings persist and take effect (CFG-2)", function()
        farm()
        assert.matches("ok", ctx:run("game.settings"))
        ctx:frame()
        assert.equals("settings", ctx:overlay())
        ctx:clickKey("more:steer.sensitivity")
        ctx:clickKey("more:steer.sensitivity")
        assert.equals(4, world.settings["steer.sensitivity"])
        ctx:click("Close")
        assert.is_nil(ctx:overlay())
        ctx:move(0.05, 0)
        assert.near(0.2, lastSteer(), 1e-9)

        -- the next load of the game starts from the stored file
        local again = AppHelper.reload(ctx, {
            setup = function(w)
                AppHelper.tractor(w, "t1")
                w:enter("t1")
            end,
        })
        ctx, world = again, again.world
        ctx:frame()
        ctx:move(0.05, 0)
        assert.near(0.2, lastSteer(), 1e-9)
    end)

    it(
        "the steering feel changes at once when a setting is changed from the settings view (CTL-11)",
        function()
            farm()
            ctx:run("game.settings")
            ctx:frame()
            ctx:clickKey("less:steer.sensitivity")
            ctx:click("Close")
            ctx:move(0.1, 0)
            assert.near(0.15, lastSteer(), 1e-9)
        end
    )
end)
