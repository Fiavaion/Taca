-- Robustness: whatever the player and the game do in whatever order, nothing throws into the
-- game loop, nothing is reported as failed, and Stop always brings the vehicle to rest. The
-- random run is seeded, so it is the same run every time; time moves only through the frame.

local AppHelper = require("spec.app.app_helper")

describe("Robustness", function()
    local ctx, world

    local function yard(w)
        AppHelper.tractor(w, "t1")
        AppHelper.seeder(w, "t1")
        w:addVehicle({ id = "t2", name = "Claas Axion" })
        w:addVehicle({ id = "t3", name = "Massey Ferguson 7S" })
        w.fields = { { id = 1, name = "1" }, { id = 2, name = "2" } }
        w.fieldScans[1] = { id = 1, name = "1", stage = "ready", crop = "Wheat" }
        w.fieldScans[2] = { id = 2, name = "2", stage = "growing", crop = "Barley" }
    end

    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({ setup = yard, start = options.start })
        world = ctx.world
        return ctx
    end

    -- A small seeded generator, so the run does not depend on the Lua build's own.
    local function generator(seed)
        local state = seed
        return function(limit)
            state = (state * 1103515245 + 12345) % 2147483648
            return math.floor(state / 65536) % limit
        end
    end

    local function assertClean(label)
        assert.same({}, Taca.Safe.failures(), label)
        assert.same({}, ctx:badLogLines(), label)
        assert.same({}, ctx:rawTexts(), label)
    end

    describe("2,000 frames of seeded random play", function()
        local function play(seed)
            farm()
            local pick = generator(seed)
            local width, height = ctx.ports.render.screen()
            local inputs = Taca.InputRouter.INPUTS
            local ids = { "t1", "t2", "t3" }
            local nextJob = 1
            local liveJobs = {}
            local stopsChecked = 0

            for frame = 1, 2000 do
                local roll = pick(100)
                if roll < 30 then
                    ctx:input(inputs[pick(#inputs) + 1])
                elseif roll < 45 then
                    ctx.app:pointer(pick(width + 200) - 100, pick(height + 200) - 100)
                elseif roll < 60 then
                    world:setMouse((pick(41) - 20) / 100, (pick(41) - 20) / 100)
                elseif roll < 66 then
                    if pick(3) == 0 then
                        world:leave()
                    else
                        world:enter(ids[pick(#ids) + 1])
                    end
                elseif roll < 71 then
                    world:addJob({
                        jobId = nextJob,
                        vehicleId = ids[pick(#ids) + 1],
                        vehicleName = "Vehicle",
                    })
                    liveJobs[#liveJobs + 1] = nextJob
                    nextJob = nextJob + 1
                elseif roll < 76 then
                    if #liveJobs > 0 then
                        local index = pick(#liveJobs) + 1
                        local reasons = { "out_of_fill", "finished", "blocked", "manual" }
                        world:stopJob(liveJobs[index], reasons[pick(#reasons) + 1])
                        table.remove(liveJobs, index)
                    end
                elseif roll < 80 then
                    world:gameSave()
                elseif roll < 82 then
                    world.menuOpen = not world.menuOpen
                elseif roll < 84 then
                    world.blocked.power = not world.blocked.power
                    world.blocked.fold = not world.blocked.fold
                    world.blocked.lower = not world.blocked.lower
                end

                ctx:frame(8 + pick(53))

                -- Stop at this frame, in a vehicle with the game's own screens out of the way:
                -- the setpoint is zero straight away.
                if frame % 7 == 0 and world.context == "vehicle" and not world.menuOpen then
                    ctx:input("stop")
                    assert.equals(0, ctx.app.services.speed:signedKph(), "stop at frame " .. frame)
                    stopsChecked = stopsChecked + 1
                end
            end
            return stopsChecked
        end

        it("never throws, and nothing is reported as failed", function()
            assert.has_no.errors(function()
                play(20261129)
            end)
            assertClean("seed 20261129")
        end)

        it("Stop leaves the setpoint at zero whenever it is pressed in a vehicle", function()
            local checked = play(77)
            assert.is_true(checked > 20, "the run did not exercise Stop often enough")
            assertClean("seed 77")
        end)

        it("holds for several seeds", function()
            for _, seed in ipairs({ 1, 2, 3, 4242, 987654 }) do
                assert.has_no.errors(function()
                    play(seed)
                end)
                assertClean("seed " .. seed)
            end
        end)
    end)

    describe("Stop under every screen", function()
        it("zeroes the setpoint with the wheel, board, picker or settings open", function()
            farm()
            world:enter("t1")
            ctx:frames(3)
            for _, id in ipairs({ "game.board", "fleet.picker", "game.settings" }) do
                ctx:press("faster")
                ctx:press("faster")
                ctx:frames(20)
                assert.is_true(ctx.app.services.speed:signedKph() > 0)
                ctx:frames(20)
                if ctx:overlay() ~= nil then
                    ctx:run("overlay.close")
                    ctx:frames(20)
                end
                assert.matches("ok", ctx:run(id))
                ctx:frames(3)
                assert.is_not_nil(ctx:overlay(), id)
                ctx:press("stop")
                assert.equals(0, ctx.app.services.speed:signedKph(), id)
                ctx:run("overlay.close")
                ctx:frames(20)
            end
        end)
    end)

    describe("start and stop of the app", function()
        it("a double start changes nothing", function()
            farm()
            ctx:frames(3)
            local commands = #ctx.app.services.registry:list()
            assert.has_no.errors(function()
                ctx.app:start()
            end)
            assert.equals(commands, #ctx.app.services.registry:list())
            ctx:frames(3)
            assertClean("double start")
        end)

        it("a double stop is harmless", function()
            farm()
            ctx:frames(3)
            ctx.app:stop()
            assert.has_no.errors(function()
                ctx.app:stop()
            end)
            assertClean("double stop")
        end)

        it("every method is a no-op before start", function()
            farm({ start = false })
            assert.has_no.errors(function()
                ctx.app:update(16)
                ctx.app:draw()
                ctx.app:pointer(10, 10)
            end)
            for _, name in ipairs(Taca.InputRouter.INPUTS) do
                assert.is_false(ctx.app:input(name), name)
            end
            assert.equals(0, #world:callNames("vehicle."))
            assert.same({}, world.draw)
            assert.same({}, Taca.Safe.failures())
        end)

        it("every method is a no-op after stop", function()
            farm()
            world:enter("t1")
            ctx:frames(3)
            ctx.app:stop()
            world:clearCalls()
            world.draw = {}
            assert.has_no.errors(function()
                ctx.app:update(16)
                ctx.app:draw()
                ctx.app:pointer(10, 10)
            end)
            for _, name in ipairs(Taca.InputRouter.INPUTS) do
                assert.is_false(ctx.app:input(name), name)
            end
            assert.equals(0, #world:callNames("vehicle."))
            assert.same({}, world.draw)
        end)
    end)

    describe("every drawn text comes from the string table", function()
        it("shows no raw string id in any screen of the farm", function()
            farm()
            world:addJob({ jobId = 1, vehicleId = "t2", vehicleName = "Claas Axion" })
            world:enter("t1")
            ctx:frames(10)
            ctx:openWheel()
            ctx:frames(3)
            ctx:run("overlay.close")
            ctx:frames(20)
            for _, id in ipairs({ "game.board", "fleet.picker", "game.settings" }) do
                assert.matches("ok", ctx:run(id))
                ctx:frames(3)
                ctx:run("overlay.close")
                ctx:frames(20)
            end
            world:stopJob(1, "out_of_fill")
            ctx:frames(20)
            assertClean("screens")
        end)
    end)
end)
