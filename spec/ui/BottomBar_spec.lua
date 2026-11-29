local Load = require("spec.support.load")
local Helper = require("spec.ui.hud_helper")

-- The mode indicator (bottom centre) and the hint line (bottom left) share one layout.
describe("the HUD bottom bar", function()
    local services, world, indicator, hint, state

    local LONG = { stringId = "seq.failed", args = { step = "A step with a very long name" } }

    local function intersect(a, b)
        return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
    end

    -- Draws the hint, then the indicator, and gives back both panels.
    local function drawBoth()
        world.draw = {}
        hint:draw(state)
        local hintPanel = Helper.ops(world, "rect")[1]
        local hintTexts = Helper.ops(world, "text")
        indicator:draw(state)
        return hintPanel, indicator:rect(), hintTexts
    end

    before_each(function()
        Load.upTo("ui")
        services, world = Helper.build()
        indicator = Taca.ModeIndicator.new(services)
        hint = Taca.HintBar.new(services)
        state = Helper.state(services, "vehicle")
        state.vehicle.workerActive = true
        state.vehicle.assistActive = true
        hint:update(0, state)
        hint:show(LONG)
    end)

    for _, pct in ipairs({ 100, 110, 120, 130, 140, 150, 160 }) do
        it("keeps the two apart and on screen at " .. pct .. "%, worst case", function()
            services.settings.values["ui.scalePct"] = pct
            local hintPanel, indicatorPanel = drawBoth()
            assert.is_false(intersect(hintPanel, indicatorPanel))
            assert.is_true(hintPanel.x + hintPanel.w < indicatorPanel.x)
            assert.is_true(Helper.onScreen(services.ports, world))
            assert.equals(hintPanel.y, indicatorPanel.y)
            assert.equals(hintPanel.h, indicatorPanel.h)
        end)
    end

    it("shortens the hint text before it would touch the indicator", function()
        services.settings.values["ui.scalePct"] = 160
        local hintPanel, indicatorPanel, hintTexts = drawBoth()
        local shown = hintTexts[1].text
        assert.equals("...", shown:sub(-3))
        assert.is_true(hintPanel.x + hintPanel.w < indicatorPanel.x)
    end)

    it("does not shorten a short hint", function()
        state.vehicle.workerActive = false
        state.vehicle.assistActive = false
        hint:show({ stringId = "seq.done.start", icon = "mark_ok" })
        for _, pct in ipairs({ 100, 160 }) do
            services.settings.values["ui.scalePct"] = pct
            local _, _, hintTexts = drawBoth()
            assert.equals(Taca.Strings.label("seq.done.start"), hintTexts[1].text)
        end
    end)

    it("gives the hint more room when the indicator is narrow, in the same place", function()
        services.settings.values["ui.scalePct"] = 160
        local worst = drawBoth()
        state.vehicle.workerActive = false
        state.vehicle.assistActive = false
        local calm = drawBoth()
        assert.equals(worst.x, calm.x)
        assert.equals(worst.y, calm.y)
        assert.is_true(calm.w > worst.w)
    end)

    it("draws both at the same size", function()
        services.settings.values["ui.scalePct"] = 140
        world.draw = {}
        hint:draw(state)
        indicator:draw(state)
        local sizes = {}
        for _, call in ipairs(Helper.ops(world, "text")) do
            sizes[call.size] = true
        end
        local count = 0
        for _ in pairs(sizes) do
            count = count + 1
        end
        assert.equals(1, count)
    end)

    for _, mode in ipairs({ "drive", "look", "tool" }) do
        it("never overlaps in " .. mode .. " mode at 160%", function()
            services.settings.values["ui.scalePct"] = 160
            services.modes:setMode(mode)
            local hintPanel, indicatorPanel = drawBoth()
            assert.is_false(intersect(hintPanel, indicatorPanel))
        end)
    end

    it("never overlaps on foot at 160%", function()
        services.settings.values["ui.scalePct"] = 160
        state = Helper.state(services, "foot")
        local hintPanel, indicatorPanel = drawBoth()
        assert.is_false(intersect(hintPanel, indicatorPanel))
    end)
end)
