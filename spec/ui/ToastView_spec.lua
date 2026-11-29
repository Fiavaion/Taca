local Load = require("spec.support.load")
local Helper = require("spec.ui.hud_helper")

describe("ToastView", function()
    local services, world, view

    local function push(key, extra)
        local spec = { key = key, icon = "attn_" .. key, stringId = "reason.blocked" }
        for name, value in pairs(extra or {}) do
            spec[name] = value
        end
        services.toasts:push(spec, 0)
        services.toasts:update(0)
    end

    local function draw()
        world.draw = {}
        view:draw({})
    end

    before_each(function()
        Load.upTo("ui")
        services, world = Helper.build()
        view = Taca.ToastView.new(services)
    end)

    describe("drawing", function()
        it("draws nothing when there are no toasts", function()
            draw()
            assert.equals(0, #world.draw)
            assert.same({}, view:rects())
        end)

        it("shows icon and words for a toast", function()
            push("worker", { stringId = "reason.no_worker" })
            draw()
            assert.is_true(Helper.hasIcon(world, "attn_worker"))
            assert.is_true(Helper.hasText(world, "No worker"))
        end)

        it("fills the arguments of the text", function()
            push("speed", { stringId = "speed.forward", args = { kph = 12 } })
            draw()
            assert.is_true(Helper.hasText(world, "12 km/h"))
        end)

        it("stacks at the top right, oldest first, without overlap", function()
            push("a")
            push("b")
            push("c")
            draw()
            local rects = view:rects()
            assert.equals(3, #rects)
            for index = 1, 3 do
                assert.equals(560, rects[index].w)
                assert.equals(96, rects[index].h)
                assert.equals(1920 - 16, rects[index].x + rects[index].w)
            end
            assert.is_true(rects[2].y >= rects[1].y + rects[1].h)
            assert.is_true(rects[3].y >= rects[2].y + rects[2].h)
            local icons = Helper.ops(world, "icon")
            assert.equals("attn_a", icons[1].icon)
            assert.equals("attn_b", icons[2].icon)
            assert.equals("attn_c", icons[3].icon)
        end)

        it("marks an urgent toast and only that one", function()
            push("calm")
            push("worker", { urgent = true })
            draw()
            local marks = 0
            for _, call in ipairs(Helper.ops(world, "icon")) do
                if call.icon == "mark_urgent" then
                    marks = marks + 1
                end
            end
            assert.equals(1, marks)
        end)

        it("draws no urgent mark when nothing is urgent", function()
            push("calm")
            draw()
            assert.is_false(Helper.hasIcon(world, "mark_urgent"))
        end)

        it("uses text of 28 px or more", function()
            push("a")
            draw()
            for _, call in ipairs(Helper.ops(world, "text")) do
                assert.is_true(call.size >= 28)
            end
        end)

        it("fits the screen at 160%", function()
            services.settings.values["ui.scalePct"] = 160
            push("a")
            push("b", { urgent = true })
            push("c")
            draw()
            assert.is_true(Helper.onScreen(services.ports, world))
            assert.equals(3, #view:rects())
            assert.equals(560 * 1.6, view:rects()[1].w)
        end)

        it("shrinks to fit rather than leaving the screen at a huge scale", function()
            services.settings.values["ui.scalePct"] = 1000
            push("a")
            push("b")
            push("c")
            draw()
            assert.is_true(Helper.onScreen(services.ports, world))
        end)

        it("forgets last frame's rects when nothing shows", function()
            push("a")
            draw()
            services.toasts:clear()
            draw()
            assert.same({}, view:rects())
        end)
    end)

    describe("under a cursor overlay", function()
        it("hides routine toasts", function()
            push("calm")
            services.overlays:open("board", {}, {})
            draw()
            assert.equals(0, #world.draw)
        end)

        it("still shows urgent toasts, alone and at the top", function()
            push("calm")
            push("worker", { urgent = true })
            services.overlays:open("board", {}, {})
            draw()
            assert.equals(1, #view:rects())
            assert.is_true(Helper.hasIcon(world, "attn_worker"))
            assert.is_false(Helper.hasIcon(world, "attn_calm"))
            assert.is_true(Helper.hasIcon(world, "mark_urgent"))
            assert.equals(16, view:rects()[1].y)
        end)

        it("puts an urgent toast left of the overlay's Close button, level with it", function()
            push("worker", { urgent = true })
            services.overlays:open("board", {}, {})
            services.overlays:view().closeRect = { x = 1690, y = 20, w = 200, h = 96 }
            draw()
            local rect = view:rects()[1]
            assert.equals(1690 - 16, rect.x + rect.w)
            assert.equals(20, rect.y)
        end)

        it("shows everything under the wheel", function()
            push("calm")
            services.overlays:open("wheel", {}, {})
            draw()
            assert.is_true(Helper.hasIcon(world, "attn_calm"))
        end)
    end)

    describe("sound", function()
        before_each(function()
            Taca.ToastView.attach(services)
        end)

        it("plays each toast's cue once when it first shows", function()
            push("a")
            push("b", { urgent = true })
            assert.same({ "notice", "urgent" }, world.sounds)
            draw()
            draw()
            services.toasts:update(100)
            assert.same({ "notice", "urgent" }, world.sounds)
        end)

        it("plays a toast's own cue", function()
            push("a", { cue = "ding" })
            assert.same({ "ding" }, world.sounds)
        end)

        it("plays nothing when the setting is off", function()
            services.settings.values["toast.sound"] = false
            push("a")
            assert.same({}, world.sounds)
        end)

        it("plays a waiting toast when it is promoted, not when it is queued", function()
            push("a")
            push("b")
            push("c")
            push("d")
            assert.equals(3, #world.sounds)
            services.toasts:update(7000)
            assert.equals(4, #world.sounds)
        end)
    end)
end)
