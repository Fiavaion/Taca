-- DebugOverlay (DIA-4): mode, raw mouse input, steering axis and speed setpoint.

local AppHelper = require("spec.app.app_helper")

describe("DebugOverlay", function()
    local ctx, world

    before_each(function()
        ctx = AppHelper.new({
            setup = function(w)
                AppHelper.tractor(w, "t1")
                w:enter("t1")
            end,
        })
        world = ctx.world
        ctx:frame()
    end)

    local function line()
        for _, text in ipairs(ctx:texts()) do
            if text:find("mode ", 1, true) == 1 then
                return text
            end
        end
        return nil
    end

    local function toggle()
        return world.console.tacaOverlay.fn("")
    end

    it("draws nothing while off", function()
        ctx:frames(3)
        assert.is_nil(line())
    end)

    it("draws mode, mouse, steering axis and speed setpoint once toggled on", function()
        ctx:press("faster")
        ctx:press("faster")
        ctx:move(0.05, 0)
        toggle()
        world:setMouse(0.0123, 0.0456)
        ctx:frame()
        world:setMouse(0, 0)
        local text = line()
        assert.is_not_nil(text)
        assert.matches("mode drive", text)
        assert.matches("overlay %-", text)
        assert.matches("mouse 0.0123 0.0456", text)
        assert.matches("steer 0.1", text)
        assert.matches("speed 10", text)
    end)

    it("follows the mode and the overlay", function()
        toggle()
        ctx:press("look")
        assert.matches("mode look", line())
        ctx:frames(20)
        ctx:press("wheel")
        assert.matches("overlay wheel", line())
    end)

    it("shows reverse as a negative setpoint", function()
        toggle()
        ctx:press("slower")
        assert.matches("speed %-5", line())
    end)

    it("goes away again when toggled off", function()
        toggle()
        ctx:frame()
        assert.is_not_nil(line())
        toggle()
        ctx:frame()
        assert.is_nil(line())
    end)

    it("sits on a backing panel", function()
        toggle()
        ctx:frame()
        local textOp
        for _, op in ipairs(world.draw) do
            if op.op == "text" and op.text:find("mode ", 1, true) == 1 then
                textOp = op
            end
        end
        assert.is_not_nil(textOp)
        local panel
        for _, op in ipairs(world.draw) do
            if
                op.op == "rect"
                and op.x <= textOp.x
                and op.y <= textOp.y
                and op.x + op.w >= textOp.x
                and op.y + op.h >= textOp.y + textOp.size
            then
                panel = op
            end
        end
        assert.is_not_nil(panel)
    end)

    it("works on foot", function()
        world:leave()
        toggle()
        ctx:frame()
        assert.matches("mode walk", line())
    end)

    it("says how the bridge is connected (spike S9)", function()
        toggle()
        ctx:frame()
        assert.matches("bridge off$", line())
        world:companionStart("s1")
        world.bridge.pipeHosted = false
        for _ = 1, 5 do
            world:companionBeat()
            ctx:frames(10, 100)
        end
        assert.matches("bridge files$", line())
        world.bridge.pipeHosted = true
        ctx:frames(60, 100)
        assert.matches("bridge pipe$", line())
    end)
end)
