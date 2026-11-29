local Load = require("spec.support.load")

describe("Theme", function()
    local T

    before_each(function()
        Load.core()
        T = Taca.Theme
    end)

    local ROLES = {
        "panel",
        "card",
        "cardHover",
        "cardDisabled",
        "scrim",
        "text",
        "textMuted",
        "textDisabled",
        "textOnAccent",
        "accent",
        "accentHover",
        "danger",
        "warn",
        "ok",
        "outline",
        "focus",
    }

    describe("contrast maths", function()
        local black = { r = 0, g = 0, b = 0, a = 1 }
        local white = { r = 1, g = 1, b = 1, a = 1 }

        it("gives 21 for black on white and 1 for identical colours", function()
            assert.is_near(21, T.contrast(white, black), 1e-9)
            assert.is_near(1, T.contrast(white, white), 1e-9)
        end)

        it("is symmetric", function()
            local a = T.COLOURS.accent
            local b = T.COLOURS.panel
            assert.equals(T.contrast(a, b), T.contrast(b, a))
        end)

        it("ignores alpha", function()
            local faint = { r = 1, g = 1, b = 1, a = 0.1 }
            assert.is_near(21, T.contrast(faint, black), 1e-9)
        end)

        it("matches the WCAG luminance of known colours", function()
            assert.is_near(1, T.luminance(white), 1e-9)
            assert.is_near(0, T.luminance(black), 1e-9)
            -- mid grey #777777 is the classic 4.48:1 on white
            local grey = { r = 0x77 / 255, g = 0x77 / 255, b = 0x77 / 255, a = 1 }
            assert.is_near(4.48, T.contrast(white, grey), 0.01)
            -- pure red, green and blue weights
            assert.is_near(0.2126, T.luminance({ r = 1, g = 0, b = 0 }), 1e-9)
            assert.is_near(0.7152, T.luminance({ r = 0, g = 1, b = 0 }), 1e-9)
            assert.is_near(0.0722, T.luminance({ r = 0, g = 0, b = 1 }), 1e-9)
        end)

        it("linearises the low end of the curve by dividing by 12.92", function()
            assert.is_near(0.03 / 12.92 * 0.2126, T.luminance({ r = 0.03, g = 0, b = 0 }), 1e-12)
        end)
    end)

    describe("colours", function()
        it("defines every role as a 0..1 colour", function()
            for _, role in ipairs(ROLES) do
                local c = T.COLOURS[role]
                assert.is_table(c, role)
                for _, channel in ipairs({ "r", "g", "b", "a" }) do
                    assert.is_true(c[channel] >= 0 and c[channel] <= 1, role .. "." .. channel)
                end
            end
        end)

        it("keeps the panel near-opaque and the scrim translucent", function()
            assert.is_true(T.COLOURS.panel.a >= 0.9)
            assert.is_true(T.COLOURS.scrim.a > 0 and T.COLOURS.scrim.a < 1)
        end)
    end)

    describe("PAIRS", function()
        it("uses only colours that exist", function()
            assert.is_true(#T.PAIRS > 0)
            for index, pair in ipairs(T.PAIRS) do
                assert.is_table(T.COLOURS[pair.fg], "pair " .. index .. " fg " .. tostring(pair.fg))
                assert.is_table(T.COLOURS[pair.bg], "pair " .. index .. " bg " .. tostring(pair.bg))
                assert.is_boolean(pair.large)
            end
        end)

        it("meets 4.5:1, or 3:1 when marked large", function()
            for _, pair in ipairs(T.PAIRS) do
                local needed = pair.large and 3 or 4.5
                local ratio = T.contrast(T.COLOURS[pair.fg], T.COLOURS[pair.bg])
                assert.is_true(ratio >= needed, pair.fg .. " on " .. pair.bg .. " is " .. ratio)
            end
        end)

        it("covers body text on every surface text is drawn on", function()
            local covered = {}
            for _, pair in ipairs(T.PAIRS) do
                covered[pair.bg] = true
            end
            for _, surface in ipairs({
                "panel",
                "card",
                "cardHover",
                "cardDisabled",
                "accent",
                "accentHover",
            }) do
                assert.is_true(covered[surface], surface)
            end
        end)
    end)

    describe("badges", function()
        it("has six distinct shapes and six named colours", function()
            assert.equals(6, #T.BADGE_SHAPES)
            local seen = {}
            for _, shape in ipairs(T.BADGE_SHAPES) do
                assert.is_nil(seen[shape])
                seen[shape] = true
            end
            assert.equals(6, #Taca.Util.sortedKeys(T.BADGE_COLOURS))
        end)

        it("keeps every badge colour at least 3:1 on a card", function()
            for name, colour in pairs(T.BADGE_COLOURS) do
                assert.is_true(T.contrast(colour, T.COLOURS.card) >= 3, name)
            end
        end)

        it("keeps badge colours distinct from each other", function()
            local names = Taca.Util.sortedKeys(T.BADGE_COLOURS)
            for i = 1, #names do
                for j = i + 1, #names do
                    local a, b = T.BADGE_COLOURS[names[i]], T.BADGE_COLOURS[names[j]]
                    assert.is_false(
                        a.r == b.r and a.g == b.g and a.b == b.b,
                        names[i] .. "/" .. names[j]
                    )
                end
            end
        end)
    end)

    describe("STATE_MARKS", function()
        it("gives every state its own icon", function()
            assert.same({
                disabled = "mark_disabled",
                urgent = "mark_urgent",
                ok = "mark_ok",
                selected = "mark_selected",
            }, T.STATE_MARKS)
        end)
    end)

    describe("SIZES", function()
        it("sets the text sizes and never goes below 24", function()
            local s = T.SIZES
            assert.equals(44, s.title)
            assert.equals(34, s.heading)
            assert.equals(30, s.card)
            assert.equals(28, s.label)
            assert.equals(24, s.small)
            for _, name in ipairs({ "title", "heading", "card", "label", "small" }) do
                assert.is_true(s[name] >= 24, name)
            end
        end)

        it("sets the target minimums", function()
            assert.equals(24, T.SIZES.targetMin)
            assert.equals(96, T.SIZES.buttonMinH)
            assert.is_true(T.SIZES.cardH >= T.SIZES.buttonMinH)
            assert.is_true(T.SIZES.toastH >= T.SIZES.targetMin)
            assert.is_true(T.SIZES.indicatorH >= T.SIZES.targetMin)
        end)

        it("defines the remaining layout sizes as positive numbers", function()
            for _, name in ipairs({
                "cardH",
                "cardGap",
                "padding",
                "wheelRadius",
                "wheelTile",
                "wheelDeadRadius",
                "toastW",
                "toastH",
                "indicatorH",
            }) do
                assert.is_number(T.SIZES[name], name)
                assert.is_true(T.SIZES[name] > 0, name)
            end
        end)

        it(
            "makes a wheel tile at least 150 px square and the dead zone sit inside the tiles",
            function()
                assert.is_true(T.SIZES.wheelTile >= 150)
                assert.is_true(
                    T.SIZES.wheelDeadRadius < T.SIZES.wheelRadius - T.SIZES.wheelTile / 2
                )
            end
        )

        it("fits the wheel on a 1080p screen", function()
            local extent = T.SIZES.wheelRadius + T.SIZES.wheelTile * 1.5 / 2
            assert.is_true(extent * 2 <= 1080)
        end)
    end)
end)
