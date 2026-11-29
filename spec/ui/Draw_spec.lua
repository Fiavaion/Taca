local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

describe("Draw", function()
    local ports, world, painter

    local function ops(kind)
        local found = {}
        for _, call in ipairs(world.draw) do
            if call.op == kind then
                found[#found + 1] = call
            end
        end
        return found
    end

    local function hasIcon(icon)
        for _, call in ipairs(ops("icon")) do
            if call.icon == icon then
                return call
            end
        end
        return nil
    end

    before_each(function()
        Load.upTo("ui")
        ports, world = FakePorts.new()
        painter = Taca.Draw.new(ports.render)
    end)

    describe("fitText", function()
        it("leaves text that fits", function()
            assert.equals("Hello", painter:fitText("Hello", 20, 50))
        end)

        it("shortens with an ellipsis until it fits", function()
            local shown = painter:fitText("Hello world", 20, 70)
            assert.equals("Hell...", shown)
            assert.is_true(ports.render.textWidth(20, shown) <= 70)
        end)

        it("does not shorten text that is wider only by rounding", function()
            assert.equals("Hello", painter:fitText("Hello", 20, 49.9995))
            assert.equals("H...", painter:fitText("Hello", 20, 49.99))
        end)

        it("never cuts in the middle of a character of more than one byte", function()
            -- each "ó" is two bytes; the stand-in measures 10 px a character at this size
            assert.equals("óó...", painter:fitText("óóóóóóóó", 20, 55))
            assert.equals("aó...", painter:fitText("aóóóóóóó", 20, 55))
            assert.equals("...", painter:fitText("óóóóó", 20, 35))
            assert.equals("óóóó", painter:fitText("óóóó", 20, 40))
        end)

        it("gives only the ellipsis when nothing fits", function()
            assert.equals("...", painter:fitText("Hello", 20, 5))
        end)

        it("measures bold text as it is drawn, 10% wider", function()
            assert.equals("Hello", painter:fitText("Hello", 20, 50, false))
            local shown = painter:fitText("Hello", 20, 50, true)
            assert.equals("H...", shown)
            assert.is_true(ports.render.textWidth(20, shown, true) <= 50)
        end)
    end)

    describe("label", function()
        it("centres the line vertically and shortens by the bold width", function()
            painter:label({ x = 10, y = 100, w = 50, h = 60 }, "Hello", 20, "text", "left", true)
            local text = ops("text")[1]
            assert.equals("H...", text.text)
            assert.equals(120, text.y)
            assert.is_true(text.bold)
        end)

        it("anchors centred and right-aligned text at the middle and the right edge", function()
            painter:label({ x = 0, y = 0, w = 200, h = 40 }, "Hi", 20, "text", "center", false)
            painter:label({ x = 0, y = 0, w = 200, h = 40 }, "Hi", 20, "text", "right", false)
            assert.equals(100, ops("text")[1].x)
            assert.equals(200, ops("text")[2].x)
        end)
    end)

    describe("button", function()
        local function box(w, h)
            return { x = 0, y = 0, w = w, h = h }
        end

        it("is never smaller than the minimum target", function()
            painter:button(box(10, 10), {})
            local fill = ops("rect")[1]
            assert.equals(Taca.Theme.SIZES.targetMin, fill.w)
            assert.equals(Taca.Theme.SIZES.targetMin, fill.h)
        end)

        it("marks a disabled button with the disabled icon and the disabled colours", function()
            painter:button(box(300, 96), { text = "Less", disabled = true })
            assert.is_not_nil(hasIcon(Taca.Theme.STATE_MARKS.disabled))
            assert.same(Taca.Theme.COLOURS.cardDisabled, ops("rect")[1].colour)
            assert.same(Taca.Theme.COLOURS.textDisabled, ops("text")[1].colour)
        end)

        it("marks an urgent button with the urgent icon", function()
            painter:button(box(300, 96), { text = "Go", urgent = true, accent = true })
            assert.is_not_nil(hasIcon(Taca.Theme.STATE_MARKS.urgent))
            assert.is_nil(hasIcon(Taca.Theme.STATE_MARKS.disabled))
        end)

        it("shows neither mark on a plain button", function()
            painter:button(box(300, 96), { text = "Go" })
            assert.equals(0, #ops("icon"))
        end)

        it("outlines the hovered button, but not a disabled one", function()
            painter:button(box(300, 96), { text = "Go", hover = true })
            assert.equals(1, #ops("frame"))
            world.draw = {}
            painter:button(box(300, 96), { text = "Go", hover = true, disabled = true })
            assert.equals(0, #ops("frame"))
        end)

        it("draws accent text bold and measures it bold", function()
            painter:button(box(200, 96), { text = "Start working", accent = true })
            local text = ops("text")[1]
            assert.is_true(text.bold)
            assert.is_true(ports.render.textWidth(text.size, text.text, true) <= 200)
            world.draw = {}
            painter:button(box(200, 96), { text = "Start working", accent = false })
            assert.is_false(ops("text")[1].bold)
        end)

        it("grows its text and its mark with its height over 96", function()
            painter:button(box(400, 96), { text = "Go", disabled = true })
            local plain = ops("text")[1].size
            local plainMark = hasIcon(Taca.Theme.STATE_MARKS.disabled).size
            world.draw = {}
            painter:button(box(400, 96 * 1.6), { text = "Go", disabled = true })
            assert.is_true(math.abs(ops("text")[1].size - plain * 1.6) < 0.001)
            assert.is_true(hasIcon(Taca.Theme.STATE_MARKS.disabled).size > plainMark * 1.5)
        end)

        it("keeps an explicit text size", function()
            painter:button(box(400, 154), { text = "Go", sizePx = 30 })
            assert.equals(30, ops("text")[1].size)
        end)

        it("is given the width its icon, mark and text need by buttonWidth", function()
            for _, h in ipairs({ 96, 154 }) do
                local opts = { icon = "mark_selected", text = "Farm Board", accent = true }
                opts.sizePx = 24 * h / 96
                local need = painter:buttonWidth(h, opts)
                world.draw = {}
                painter:button({ x = 0, y = 0, w = need, h = h }, opts)
                assert.equals("Farm Board", ops("text")[1].text)
                world.draw = {}
                painter:button({ x = 0, y = 0, w = need * 0.8, h = h }, opts)
                assert.not_equals("Farm Board", ops("text")[1].text)
            end
        end)

        it("counts the disabled mark in buttonWidth", function()
            local plain = painter:buttonWidth(96, { text = "Less" })
            local marked = painter:buttonWidth(96, { text = "Less", disabled = true })
            assert.is_true(marked > plain)
        end)
    end)

    describe("tile", function()
        local function tile(size)
            return { x = 0, y = 0, w = size, h = size }
        end

        it("marks a disabled tile and a urgent tile with their icons", function()
            painter:tile(tile(160), { icon = "x", text = "Stop", disabled = true })
            assert.is_not_nil(hasIcon(Taca.Theme.STATE_MARKS.disabled))
            world.draw = {}
            painter:tile(tile(160), { icon = "x", text = "Stop", urgent = true })
            assert.is_not_nil(hasIcon(Taca.Theme.STATE_MARKS.urgent))
            assert.is_nil(hasIcon(Taca.Theme.STATE_MARKS.disabled))
        end)

        it("outlines a hovered tile, but not a disabled one", function()
            painter:tile(tile(160), { icon = "x", text = "Stop", hover = true })
            assert.equals(1, #ops("frame"))
            world.draw = {}
            painter:tile(tile(160), { icon = "x", text = "Stop", hover = true, disabled = true })
            assert.equals(0, #ops("frame"))
        end)

        it("fits the longest wheel label whole in the smallest wheel tile", function()
            painter:tile(tile(Taca.Theme.SIZES.wheelTile), { text = "Next vehicle" })
            assert.equals("Next vehicle", ops("text")[1].text)
        end)

        it("keeps its icon and label inside the tile", function()
            painter:tile(tile(160), { icon = "x", text = "Next vehicle", sizePx = 24 })
            local icon = ops("icon")[1]
            local text = ops("text")[1]
            assert.is_true(icon.y >= 0 and icon.y + icon.size <= text.y)
            assert.is_true(text.y + text.size <= 160)
        end)
    end)

    describe("fitScale", function()
        it("gives the requested scale when the block fits", function()
            assert.equals(1.3, painter:fitScale(130, 800, 400, 20))
        end)

        it("shrinks to the largest scale that fits, with the margin kept", function()
            -- 1080 high, 20 margin each side: 1040 for a block 800 tall.
            assert.is_true(math.abs(painter:fitScale(160, 800, 800, 20) - 1.3) < 0.0001)
            -- 1920 wide: 1880 for a block 1880 wide fits exactly at 100%.
            assert.equals(1, painter:fitScale(160, 1880, 100, 20))
        end)

        it("leaves the width out when none is given", function()
            assert.equals(1.6, painter:fitScale(160, nil, 400, 20))
            assert.is_true(math.abs(painter:fitScale(160, nil, 1040, 20) - 1) < 0.0001)
        end)

        it("never goes below half, and defaults to 100%", function()
            assert.equals(0.5, painter:fitScale(160, 99999, 99999, 0))
            assert.equals(1, painter:fitScale(nil, 100, 100, 0))
        end)
    end)
end)
