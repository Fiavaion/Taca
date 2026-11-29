-- FootLoop (CTL-7): the walk latch and the pace levels reach the player port with no key held.

local AppHelper = require("spec.app.app_helper")

describe("FootLoop", function()
    local ctx, world

    local function farm(setup)
        ctx = AppHelper.new({
            setup = function(w)
                AppHelper.tractor(w, "t1")
                if setup ~= nil then
                    setup(w)
                end
            end,
        })
        world = ctx.world
        ctx:frame()
        world:clearCalls()
    end

    -- The (forward, run) pairs of every walk call since the last clear.
    local function walks()
        local out = {}
        for _, call in ipairs(world.calls) do
            if call[1] == "player.setWalk" then
                out[#out + 1] = { call[2], call[3] }
            end
        end
        return out
    end

    local function pace(count, name)
        for _ = 1, count do
            ctx:press(name)
        end
    end

    it("does nothing while no pace is set", function()
        farm()
        ctx:move(0.1, 0.1, 10)
        assert.same({}, walks())
    end)

    it("walks every frame with nothing held once the walk latch is on", function()
        farm()
        assert.matches("ok", ctx:run("mode.walk"))
        world:clearCalls()
        ctx:frames(8)
        local sent = walks()
        assert.equals(8, #sent)
        for _, entry in ipairs(sent) do
            assert.same({ 1, false }, entry)
        end
        assert.equals(1, world.walk.forward)
    end)

    it("turns the latch off with the same command", function()
        farm()
        ctx:run("mode.walk")
        ctx:frames(20)
        assert.matches("ok", ctx:run("mode.walk"))
        ctx:frames(3)
        assert.equals(0, world.walk.forward)
    end)

    it("walks, runs, and goes back as the pace changes", function()
        farm()
        pace(1, "faster")
        assert.same({ 1, false }, walks()[#walks()])
        pace(1, "faster")
        assert.same({ 1, true }, walks()[#walks()])
        pace(1, "faster")
        assert.same({ 1, true }, walks()[#walks()], "run is the top pace")
        pace(1, "slower")
        assert.same({ 1, false }, walks()[#walks()])
        pace(1, "slower")
        assert.equals(0, world.walk.forward)
        pace(1, "slower")
        assert.same({ -1, false }, walks()[#walks()])
        pace(1, "slower")
        assert.same({ -1, false }, walks()[#walks()], "back is the lowest pace")
    end)

    it("sends one final stop when the pace returns to zero, then nothing", function()
        farm()
        pace(1, "faster")
        pace(1, "slower")
        world:clearCalls()
        ctx:frames(10)
        assert.same({}, walks())
        assert.equals(0, world.walk.forward)
        assert.is_false(world.walk.run)
    end)

    it("sends exactly one zero at the moment it stops", function()
        farm()
        pace(2, "faster")
        world:clearCalls()
        pace(2, "slower")
        local zeros = 0
        for _, entry in ipairs(walks()) do
            if entry[1] == 0 then
                zeros = zeros + 1
            end
        end
        assert.equals(1, zeros)
    end)

    describe("under an overlay", function()
        it("stands while a full-screen overlay is open and walks on after it closes", function()
            farm()
            pace(1, "faster")
            ctx:press("board")
            assert.equals("board", ctx:overlay())
            assert.equals(0, world.walk.forward)
            world:clearCalls()
            ctx:frames(10)
            assert.same({}, walks())
            ctx:frames(20)
            ctx:press("board")
            assert.is_nil(ctx:overlay())
            ctx:frame()
            assert.same({ 1, false }, walks()[#walks()])
            assert.equals(1, world.walk.forward)
        end)

        it("keeps walking while the Action Wheel is open", function()
            farm()
            pace(1, "faster")
            ctx:openWheel()
            world:clearCalls()
            ctx:frames(5)
            assert.equals(5, #walks())
            assert.equals(1, world.walk.forward)
        end)

        it("stands under the vehicle picker and the settings view too", function()
            for _, id in ipairs({ "fleet.picker", "game.settings" }) do
                farm()
                pace(1, "faster")
                assert.matches("ok", ctx:run(id))
                ctx:frame()
                assert.equals(0, world.walk.forward, id)
            end
        end)
    end)

    describe("getting into a vehicle", function()
        it("clears the pace, so getting out does not resume the walk", function()
            farm()
            pace(2, "faster")
            assert.equals(2, ctx.app.services.pace:level())
            world:enter("t1")
            ctx:frames(3)
            assert.equals(0, ctx.app.services.pace:level())
            world:leave()
            world:clearCalls()
            ctx:frames(5)
            assert.same({}, walks())
        end)

        it("leaves the player standing, not walking on, after the vehicle", function()
            farm()
            pace(1, "faster")
            assert.equals(1, world.walk.forward)
            world:enter("t1")
            ctx:frames(3)
            world:leave()
            ctx:frames(3)
            assert.equals(0, world.walk.forward)
        end)

        it("enters the nearest vehicle with the mouse alone", function()
            farm(function(w)
                w.enterTarget = { id = "t1", name = "Fendt 942 Vario" }
            end)
            pace(1, "faster")
            ctx:openWheel()
            assert.is_true(ctx:wheelPick("foot.enter"))
            assert.equals("t1", world.current)
            ctx:frames(3)
            assert.equals(0, ctx.app.services.pace:level())
        end)
    end)
end)
