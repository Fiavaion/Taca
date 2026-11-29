local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

describe("ViewKit", function()
    local ports, world, painter, view, sent

    local function ops(kind)
        local found = {}
        for _, call in ipairs(world.draw) do
            if call.op == kind then
                found[#found + 1] = call
            end
        end
        return found
    end

    before_each(function()
        Load.upTo("ui")
        ports, world = FakePorts.new()
        painter = Taca.Draw.new(ports.render)
        sent = {}
        view = {
            hoverKey = nil,
            services = {
                dispatch = function(id, args, source)
                    sent[#sent + 1] = { id = id, args = args, source = source }
                end,
            },
        }
        Taca.ViewKit.reset(view)
    end)

    describe("hit targets", function()
        local function rect(x, y, w, h)
            return { x = x, y = y, w = w, h = h }
        end

        it("finds the first target under a point, edges in at the top left only", function()
            Taca.ViewKit.add(view, rect(0, 0, 100, 100), "a", "A", { stringId = "a" }, nil)
            Taca.ViewKit.add(view, rect(50, 50, 100, 100), "b", "B", { stringId = "b" }, nil)
            assert.equals("a", Taca.ViewKit.targetAt(view, 60, 60).key)
            assert.equals("b", Taca.ViewKit.targetAt(view, 120, 120).key)
            assert.equals("a", Taca.ViewKit.targetAt(view, 0, 0).key)
            assert.is_nil(Taca.ViewKit.targetAt(view, 150, 150))
            assert.is_nil(Taca.ViewKit.targetAt(view, 200, 5))
        end)

        it("forgets every target on reset", function()
            Taca.ViewKit.add(view, rect(0, 0, 10, 10), "a", "A", {}, nil)
            Taca.ViewKit.reset(view)
            assert.same({}, view.targets)
            assert.same({}, view.rects)
            assert.is_nil(Taca.ViewKit.targetAt(view, 5, 5))
        end)

        it("hovers only a target that does something", function()
            Taca.ViewKit.add(view, rect(0, 0, 10, 10), "text", "T", {}, nil)
            Taca.ViewKit.add(view, rect(20, 0, 10, 10), "go", "Go", {}, function() end)
            Taca.ViewKit.pointer(view, 25, 5)
            assert.equals("go", view.hoverKey)
            Taca.ViewKit.pointer(view, 5, 5)
            assert.is_nil(view.hoverKey)
            Taca.ViewKit.pointer(view, 500, 500)
            assert.is_nil(view.hoverKey)
        end)

        it("runs the action under a click and gives back what it returns", function()
            local ran = 0
            Taca.ViewKit.add(view, rect(0, 0, 10, 10), "go", "Go", {}, function()
                ran = ran + 1
                return "done"
            end)
            Taca.ViewKit.add(view, rect(20, 0, 10, 10), "text", "T", {}, nil)
            assert.equals("done", Taca.ViewKit.click(view, 5, 5))
            assert.equals(1, ran)
            assert.is_nil(Taca.ViewKit.click(view, 25, 5))
            assert.is_nil(Taca.ViewKit.click(view, 500, 5))
            assert.equals(1, ran)
        end)

        it("describes what is under a point for Read this", function()
            local describe = { stringId = "ui.close", args = {} }
            Taca.ViewKit.add(view, rect(0, 0, 10, 10), "close", "Close", describe, nil)
            assert.equals(describe, Taca.ViewKit.describeAt(view, 5, 5))
            assert.is_nil(Taca.ViewKit.describeAt(view, 50, 5))
        end)
    end)

    describe("button", function()
        it("is a target with its words and what Read this says, and is drawn", function()
            local rect = { x = 0, y = 0, w = 300, h = 96 }
            local action = function() end
            Taca.ViewKit.button(view, painter, rect, "close", "ui.close", action, {})
            local target = view.targets[1]
            assert.equals("close", target.key)
            assert.equals(Taca.Strings.label("ui.close"), target.text)
            assert.same({ stringId = "ui.close", args = {} }, target.describe)
            assert.equals(action, target.action)
            assert.equals(Taca.Strings.label("ui.close"), ops("text")[1].text)
            assert.equals(0, #ops("frame"))
        end)

        it("shows the hover outline while its key is hovered", function()
            local rect = { x = 0, y = 0, w = 300, h = 96 }
            view.hoverKey = "close"
            Taca.ViewKit.button(view, painter, rect, "close", "ui.close", function() end, {})
            assert.equals(1, #ops("frame"))
        end)
    end)

    describe("pageButton", function()
        it("is a More button with the page it leads from, in words, inside it", function()
            local rect = { x = 0, y = 0, w = 500, h = 96 }
            Taca.ViewKit.pageButton(view, painter, rect, "more", "ui.more", 2, 5, 1, function() end)
            assert.equals("more", view.targets[1].key)
            local texts = {}
            for _, call in ipairs(ops("text")) do
                texts[#texts + 1] = call.text
            end
            assert.same({
                Taca.Strings.label("ui.more"),
                Taca.Strings.label("ui.page", { page = 2, count = 5 }),
            }, texts)
            local page = ops("text")[2]
            assert.equals("right", page.align)
            assert.is_true(page.x <= rect.x + rect.w)
            assert.equals(1, #view.targets)
        end)
    end)

    describe("splitTwo", function()
        it("gives equal halves when both fit in one", function()
            local first, second = Taca.ViewKit.splitTwo(600, 10, 200, 250)
            assert.equals(295, first)
            assert.equals(295, second)
        end)

        it("gives the needier button what it needs and the other the rest", function()
            local first, second = Taca.ViewKit.splitTwo(600, 10, 150, 400)
            assert.equals(190, first)
            assert.equals(400, second)
            first, second = Taca.ViewKit.splitTwo(600, 10, 420, 100)
            assert.equals(420, first)
            assert.equals(170, second)
        end)

        it("shrinks both in proportion when they cannot both have enough", function()
            local first, second = Taca.ViewKit.splitTwo(600, 10, 400, 600)
            assert.is_true(math.abs(first + second - 590) < 1e-9)
            assert.is_true(math.abs(first / second - 400 / 600) < 1e-9)
        end)
    end)

    describe("fitCount", function()
        local fitCount = function(...)
            return Taca.ViewKit.fitCount(...)
        end

        it("counts the items that fit with a gap between them", function()
            assert.equals(5, fitCount(790, 150, 10, 9))
            assert.equals(4, fitCount(789, 150, 10, 9))
        end)

        it("counts an exact fit, however the division rounds", function()
            assert.equals(3, fitCount(1860, 609.3333333333334, 16, 3))
            assert.equals(2, fitCount(824, 404, 16, 2))
            assert.equals(6, fitCount(1812, 292, 12, 6))
        end)

        it("is at least one and at most the cap", function()
            assert.equals(1, fitCount(10, 100, 5, 9))
            assert.equals(1, fitCount(-50, 100, 5))
            assert.equals(3, fitCount(10000, 100, 5, 3))
            assert.equals(95, fitCount(10000, 100, 5))
        end)
    end)

    describe("frame", function()
        it("is the 1860 wide block at the top of a 1080p screen at 100%", function()
            local frame = Taca.ViewKit.frame(painter, 100, 408)
            assert.equals(1, frame.s)
            assert.equals(1, frame.sx)
            assert.equals(30, frame.x)
            assert.equals(20, frame.y)
            assert.equals(1860, frame.w)
            assert.equals(1060, frame.bottom)
        end)

        it("scales heights by the request and widths only as far as the screen is wide", function()
            local frame = Taca.ViewKit.frame(painter, 160, 408)
            assert.equals(1.6, frame.s)
            assert.equals(20, frame.x)
            assert.equals(1880, frame.w)
            assert.is_true(math.abs(frame.sx - 1880 / 1860) < 1e-9)
        end)

        it("stays at the largest scale at which the one-item page still fits", function()
            local frame = Taca.ViewKit.frame(painter, 160, 800)
            assert.is_true(math.abs(frame.s - 1040 / 800) < 1e-9)
            local limit = Taca.ViewKit.frame(painter, 160, 1040)
            assert.is_true(math.abs(limit.s - 1) < 1e-9)
        end)
    end)

    describe("header", function()
        for _, pct in ipairs({ 100, 130, 160 }) do
            it("puts Close in the top-right corner at " .. pct .. "%, tall enough", function()
                local frame = Taca.ViewKit.frame(painter, pct, 408)
                local bottom = Taca.ViewKit.header(view, painter, frame, "board.title")
                local close = view.targets[2]
                assert.equals("close", close.key)
                assert.is_true(close.rect.x + close.rect.w >= 1920 - 40)
                assert.is_true(close.rect.x + close.rect.w <= 1920)
                assert.equals(frame.y, close.rect.y)
                assert.is_true(close.rect.h >= 96 * pct / 100 - 0.001)
                assert.equals(close.rect.y + close.rect.h, bottom)
                local title = view.targets[1]
                assert.equals("title", title.key)
                assert.is_true(title.rect.x + title.rect.w <= close.rect.x)
                for _, call in ipairs(ops("text")) do
                    assert.is_true(call.size >= 28 * pct / 100)
                end
            end)
        end

        it("draws the scrim first", function()
            local frame = Taca.ViewKit.frame(painter, 100, 408)
            Taca.ViewKit.header(view, painter, frame, "board.title")
            assert.same(Taca.Theme.COLOURS.scrim, world.draw[1].colour)
            assert.equals(1920, world.draw[1].w)
        end)

        it("has no title target or panel when there is no title", function()
            local frame = Taca.ViewKit.frame(painter, 100, 408)
            Taca.ViewKit.header(view, painter, frame, nil)
            assert.equals(1, #view.targets)
            assert.equals("close", view.targets[1].key)
        end)

        it("closes the overlay on Close, once, and forgets its targets", function()
            local frame = Taca.ViewKit.frame(painter, 100, 408)
            Taca.ViewKit.header(view, painter, frame, "board.title")
            local close = view.targets[2]
            Taca.ViewKit.click(view, close.rect.x + 5, close.rect.y + 5)
            assert.same({ { id = "overlay.close", args = {}, source = "board" } }, sent)
            assert.same({}, view.targets)
        end)
    end)

    describe("bottomBar", function()
        local function bar(pct)
            return Taca.ViewKit.bottomBar(painter, pct, Taca.ModeIndicator.widestWidth)
        end

        for _, pct in ipairs({ 100, 110, 120, 130, 140, 150, 160 }) do
            it("leaves the hint room left of the widest indicator at " .. pct .. "%", function()
                local result = bar(pct)
                local widest = Taca.ModeIndicator.widestWidth(ports.render, result.scale)
                local indicatorLeft = (1920 - widest) / 2
                local room = Taca.ViewKit.hintRoom(painter, result, widest)
                assert.is_true(result.hintX + room < indicatorLeft)
                assert.is_true(room >= 240)
                assert.is_true(indicatorLeft >= 0)
                assert.is_true(result.y + result.height <= 1080)
                assert.is_true(result.y > 540)
            end)
        end

        it("gives the requested scale up to 160% and shrinks rather than overlap", function()
            assert.equals(1, bar(100).scale)
            assert.equals(1.6, bar(160).scale)
            local huge = bar(1000)
            assert.is_true(huge.scale < 3)
            local widest = Taca.ModeIndicator.widestWidth(ports.render, huge.scale)
            assert.is_true(Taca.ViewKit.hintRoom(painter, huge, widest) >= 240)
        end)

        it("gives the hint more room the narrower the indicator is, never below none", function()
            local result = bar(100)
            local wide = Taca.ViewKit.hintRoom(painter, result, 900)
            local narrow = Taca.ViewKit.hintRoom(painter, result, 300)
            assert.is_true(narrow > wide)
            assert.equals(0, Taca.ViewKit.hintRoom(painter, result, 1920))
        end)
    end)
end)
