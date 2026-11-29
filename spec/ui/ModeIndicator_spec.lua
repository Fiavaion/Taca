local Load = require("spec.support.load")
local Helper = require("spec.ui.hud_helper")

describe("ModeIndicator", function()
    local services, world, indicator, state

    local function draw()
        world.draw = {}
        indicator:draw(state)
    end

    before_each(function()
        Load.upTo("ui")
        services, world = Helper.build()
        indicator = Taca.ModeIndicator.new(services)
        state = Helper.state(services, "vehicle")
    end)

    describe("the mode (CTL-6)", function()
        local function expectModeShown(icon, word)
            draw()
            assert.is_true(Helper.hasIcon(world, icon), "icon " .. icon)
            assert.is_true(Helper.hasText(world, word), "word " .. word)
        end

        it("shows an icon and a word for drive", function()
            expectModeShown("mode_drive", "Drive")
        end)

        it("shows an icon and a word for look", function()
            services.modes:setMode("look")
            expectModeShown("mode_look", "Look")
        end)

        it("shows an icon and a word for tool", function()
            services.modes:setMode("tool")
            expectModeShown("mode_tool", "Tool")
        end)

        it("shows an icon and a word for walk", function()
            state = Helper.state(services, "foot")
            expectModeShown("mode_walk", "Walk")
        end)

        it("is never colour alone: the mode is an icon op and a text op", function()
            draw()
            assert.is_true(#Helper.ops(world, "icon") >= 1)
            assert.is_true(#Helper.ops(world, "text") >= 1)
        end)

        it("draws its text on a backing panel at 28 px or more", function()
            draw()
            local rect = indicator:rect()
            assert.is_true(rect.h >= Taca.Theme.SIZES.indicatorH)
            for _, call in ipairs(Helper.ops(world, "text")) do
                assert.is_true(call.size >= 28)
                assert.is_true(call.y >= rect.y and call.y + call.size <= rect.y + rect.h)
            end
            local panel = Helper.ops(world, "rect")[1]
            assert.equals(rect.x, panel.x)
            assert.equals(rect.w, panel.w)
        end)

        it("sits at the bottom centre of the screen", function()
            draw()
            local rect = indicator:rect()
            assert.is_true(math.abs(rect.x + rect.w / 2 - 960) < 0.01)
            assert.is_true(rect.y + rect.h <= 1080)
            assert.is_true(rect.y > 1080 - 2 * rect.h)
        end)
    end)

    describe("the speed setpoint in a vehicle", function()
        it("says stopped", function()
            draw()
            assert.is_true(Helper.hasText(world, "Stopped"))
        end)

        it("says the forward speed", function()
            services.speed:set(15, 1)
            draw()
            assert.is_true(Helper.hasText(world, "15 km/h"))
        end)

        it("says the reverse speed in words", function()
            services.speed:set(10, -1)
            draw()
            assert.is_true(Helper.hasText(world, "Back 10 km/h"))
        end)
    end)

    describe("on foot", function()
        it("says the pace instead of a speed", function()
            state = Helper.state(services, "foot")
            services.pace:step(1)
            services.pace:step(1)
            draw()
            assert.is_true(Helper.hasText(world, "Run"))
            assert.is_false(Helper.hasText(world, "Stopped"))
        end)
    end)

    describe("worker and steering assist", function()
        it("says a worker is driving instead of the speed", function()
            services.speed:set(15, 1)
            state.vehicle.workerActive = true
            draw()
            assert.is_true(Helper.hasText(world, Taca.Strings.label("hud.worker")))
            assert.equals("Worker driving", Taca.Strings.label("hud.worker"))
            assert.is_false(Helper.hasText(world, "15 km/h"))
        end)

        it("adds auto steer when the assist is steering", function()
            state.vehicle.assistActive = true
            draw()
            assert.is_true(Helper.hasText(world, "Auto steer on"))
            assert.is_true(Helper.hasText(world, "Stopped"))
        end)

        it("shows both together", function()
            state.vehicle.workerActive = true
            state.vehicle.assistActive = true
            draw()
            assert.is_true(Helper.hasText(world, "Worker driving"))
            assert.is_true(Helper.hasText(world, "Auto steer on"))
        end)
    end)

    describe("with overlays", function()
        it("is hidden under a cursor overlay", function()
            services.overlays:open("board", {}, state)
            draw()
            assert.equals(0, #world.draw)
            assert.is_nil(indicator:rect())
        end)

        it("stays visible under the wheel", function()
            services.overlays:open("wheel", {}, state)
            draw()
            assert.is_true(#world.draw > 0)
            assert.is_true(Helper.hasText(world, "Drive"))
            assert.is_not_nil(indicator:rect())
        end)

        it("comes back when the cursor overlay closes", function()
            services.overlays:open("board", {}, state)
            services.overlays:close()
            draw()
            assert.is_true(#world.draw > 0)
        end)
    end)

    describe("scale (CFG-3)", function()
        it("is larger at 160% and fully on screen with the longest text", function()
            draw()
            local small = indicator:rect()
            services.settings.values["ui.scalePct"] = 160
            services.speed:set(10, -1)
            state.vehicle.assistActive = true
            draw()
            local rect = indicator:rect()
            assert.is_true(rect.h > small.h)
            assert.is_true(Helper.onScreen(services.ports, world))
            state.vehicle.workerActive = true
            draw()
            assert.is_true(Helper.onScreen(services.ports, world))
        end)

        it("shrinks to fit rather than leaving the screen at a huge scale", function()
            services.settings.values["ui.scalePct"] = 1000
            state.vehicle.workerActive = true
            state.vehicle.assistActive = true
            draw()
            assert.is_true(Helper.onScreen(services.ports, world))
        end)
    end)
end)
