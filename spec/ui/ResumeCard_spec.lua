local Helper = require("spec.ui.views_helper")

describe("ResumeCard", function()
    local ctx, world, services

    local function label(id, args)
        return Taca.Strings.label(id, args)
    end

    local function build(extra)
        local input = {
            lastVehicle = { id = "t1", name = "Fendt 942 Vario", icon = "tag_tractor" },
            activities = {
                { kind = "enter", stringId = "act.entered", args = { vehicle = "Fendt 942" } },
                { kind = "work", stringId = "act.work.start", args = { vehicle = "Fendt 942" } },
                { kind = "save", stringId = "act.saved", args = {} },
            },
            attention = {
                { icon = "attn_fuel", stringId = "attn.fuel", args = { vehicle = "Claas Lexion" } },
                { icon = "attn_food", stringId = "attn.food", args = { animals = "Cows" } },
            },
        }
        for key, value in pairs(extra or {}) do
            input[key] = value
        end
        return Taca.ResumeModel.build(input)
    end

    before_each(function()
        ctx = Helper.new()
        world, services = ctx.world, ctx.services
        Helper.vehicle(world, "t1", "Fendt 942 Vario")
    end)

    after_each(function()
        assert.same({}, ctx.log)
    end)

    it("draws the title, a line for each part of the model, and the button", function()
        local model = build()
        ctx:open("resume", { model = model })
        assert.is_true(ctx:hasText(label("resume.title")))
        assert.is_true(ctx:hasText(label("resume.vehicle", { vehicle = "Fendt 942 Vario" })))
        assert.is_true(ctx:hasText(label("act.entered", { vehicle = "Fendt 942" })))
        assert.is_true(ctx:hasText(label("act.work.start", { vehicle = "Fendt 942" })))
        assert.is_true(ctx:hasText(label("act.saved")))
        assert.is_true(ctx:hasText(label("attn.fuel", { vehicle = "Claas Lexion" })))
        assert.is_true(ctx:hasText(label("attn.food", { animals = "Cows" })))
        assert.equals(#model.lines, #ctx:withPrefix("line:"))
        assert.is_not_nil(ctx:button(label("resume.go")))
    end)

    it("draws each line with its icon", function()
        ctx:open("resume", { model = build() })
        local icons = {}
        for _, op in ipairs(world.draw) do
            if op.op == "icon" then
                icons[op.icon] = true
            end
        end
        for _, icon in ipairs({ "tag_tractor", "enter", "work", "save", "attn_fuel", "attn_food" }) do
            assert.is_true(icons[icon], icon)
        end
    end)

    it("closes first and then takes the player to the vehicle", function()
        ctx:open("resume", { model = build() })
        ctx:click(ctx:button(label("resume.go")))
        assert.equals(1, #ctx.calls)
        assert.equals("fleet.enter", ctx.calls[1].id)
        assert.same({ id = "t1" }, ctx.calls[1].args)
        assert.equals("board", ctx.calls[1].source)
        assert.is_nil(ctx.calls[1].overlay)
        assert.is_nil(ctx:current())
    end)

    it("has no button to go to a vehicle when the model has none", function()
        ctx:open("resume", { model = build({ lastVehicle = false }) })
        assert.is_nil(ctx:button(label("resume.go")))
        assert.is_true(ctx:hasText(label("resume.novehicle")))
        assert.is_not_nil(ctx:button(label("ui.close")))
    end)

    it("closes with the Close button in the top-right corner", function()
        ctx:open("resume", { model = build() })
        local close = ctx:button(label("ui.close"))
        assert.is_true(close.rect.x + close.rect.w > 1920 - 60)
        assert.is_true(close.rect.y < 40)
        ctx:click(close)
        assert.equals("overlay.close", ctx.calls[1].id)
        assert.is_nil(ctx:current())
    end)

    it("closes itself on the first draw when there is no model", function()
        services.overlays:open("resume", { model = nil }, {})
        assert.equals("resume", ctx:current())
        ctx:draw()
        assert.is_nil(ctx:current())
        assert.same({}, ctx.calls)
    end)

    it("forgets the old model when it is opened again", function()
        ctx:open("resume", { model = build() })
        services.overlays:close()
        services.overlays:open("resume", {}, {})
        ctx:draw()
        assert.is_nil(ctx:current())
    end)

    it("shows the hover outline on the button under the pointer", function()
        ctx:open("resume", { model = build() })
        local go = ctx:button(label("resume.go"))
        assert.is_false(ctx:frameAround(go.rect))
        ctx:hover(go)
        assert.is_true(ctx:frameAround(go.rect))
    end)

    describe("accessibility", function()
        it("makes every button at least 96 px tall at 100%", function()
            ctx:open("resume", { model = build() })
            assert.is_true(#ctx:actionable() >= 2)
            assert.same({}, ctx:shorterThan(96))
        end)

        it(
            "keeps everything on a 1920x1080 screen at 160%, with the longest card (CFG-3)",
            function()
                local activities = {}
                for index = 1, 3 do
                    activities[index] = {
                        kind = "enter",
                        stringId = "act.entered",
                        args = { vehicle = "A " .. index },
                    }
                end
                local attention = {}
                for index = 1, 3 do
                    attention[index] = {
                        icon = "attn_fuel",
                        stringId = "attn.fuel",
                        args = { vehicle = "B " .. index },
                    }
                end
                ctx.settings.values["ui.scalePct"] = 160
                ctx:open(
                    "resume",
                    { model = build({ activities = activities, attention = attention }) }
                )
                assert.equals(7, #ctx:withPrefix("line:"))
                assert.same({}, ctx:offScreen())
                assert.same({}, ctx:targetsOffScreen())
                assert.same({}, ctx:shorterThan(96))
            end
        )

        it("does not let the card run into the Close button at 160%", function()
            ctx.settings.values["ui.scalePct"] = 160
            ctx:open("resume", { model = build() })
            local close = ctx:byKey("close").rect
            local title = ctx:byKey("title").rect
            assert.is_true(title.y >= close.y + close.h)
        end)

        it("draws only words from the string table", function()
            ctx:open("resume", { model = build() })
            assert.same({}, ctx:rawTexts())
        end)

        it("describes the line or button under the pointer for Read this", function()
            ctx:open("resume", { model = build() })
            assert.equals("resume.go", ctx:describe(ctx:byKey("primary")).stringId)
            local line = ctx:describe(ctx:byKey("line:2"))
            assert.equals("act.entered", line.stringId)
            assert.same({ vehicle = "Fendt 942" }, line.args)
            assert.equals("resume.title", ctx:describe(ctx:byKey("title")).stringId)
            assert.equals("ui.close", ctx:describe(ctx:byKey("close")).stringId)
        end)
    end)

    describe("UI scale (CFG-3)", function()
        local function small()
            return build({ activities = {}, attention = {} })
        end

        for _, pct in ipairs({ 100, 130, 160 }) do
            it("draws the card whole, on screen, at " .. pct .. "%", function()
                ctx:open("resume", { model = small() })
                local base = ctx:textSizes()
                ctx.settings.values["ui.scalePct"] = pct
                ctx:open("resume", { model = small() })
                assert.same({}, ctx:offScreen())
                assert.same({}, ctx:targetsOffScreen())
                assert.same({}, ctx:shorterThan(96 * pct / 100 - 0.001))
                assert.same({}, ctx:belowScale(base, pct / 100))
                assert.same({}, ctx:shortened())
                local close = ctx:byKey("close").rect
                assert.is_true(close.x + close.w > 1920 - 60)
                assert.is_true(close.h >= 96 * pct / 100 - 0.001)
            end)
        end

        it("scales the whole card with the scale when it fits", function()
            ctx:open("resume", { model = small() })
            local plain = ctx:byKey("primary").rect.h
            ctx.settings.values["ui.scalePct"] = 160
            ctx:open("resume", { model = small() })
            assert.is_true(math.abs(ctx:byKey("primary").rect.h - plain * 1.6) < 0.001)
        end)

        it("scales a longer card as far as it fits and no further, every line on screen", function()
            ctx.settings.values["ui.scalePct"] = 160
            ctx:open("resume", { model = build() })
            local height = ctx:byKey("primary").rect.h
            assert.is_true(height > 96 and height < 96 * 1.6)
            assert.equals(#build().lines, #ctx:withPrefix("line:"))
            assert.same({}, ctx:offScreen())
            assert.same({}, ctx:targetsOffScreen())
        end)

        it("has one Close, at the top right, and no second button of its own", function()
            ctx:open("resume", { model = build() })
            assert.equals(1, #ctx:buttons(label("ui.close")))
            assert.is_nil(ctx:byKey("secondary"))
        end)
    end)
end)
