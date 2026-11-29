local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Shellio = require("spec.support.engine.shellio")

describe("RenderAdapter", function()
    local engine, rec, render, lifecycle

    local COLOUR = { r = 0.1, g = 0.2, b = 0.3, a = 0.4 }

    local function build(aspect)
        FakeEngine.install()
        rec = Shellio.install(FakeEngine, { aspect = aspect })
        engine = Taca.Engine.new()
        local groups
        groups, lifecycle = Taca.RenderAdapter.new(engine)
        render = groups.render
    end

    local function calls(name)
        local out = {}
        for _, call in ipairs(rec.calls) do
            if call.name == name then
                out[#out + 1] = call
            end
        end
        return out
    end

    before_each(function()
        Load.groups({ "core", "engine" })
        Taca.MOD_DIRECTORY = "C:/Mods/FS25_Taca/"
        build(16 / 9)
    end)

    after_each(FakeEngine.uninstall)

    describe("screen", function()
        it("is 1920 wide with the height from the aspect ratio", function()
            local w, h = render.screen()
            assert.equals(1920, w)
            assert.near(1080, h, 1e-9)
            build(21 / 9)
            w, h = render.screen()
            assert.equals(1920, w)
            assert.near(1920 * 9 / 21, h, 1e-9)
        end)
    end)

    describe("rect", function()
        it(
            "flips a top-left reference rectangle to bottom-left normalised space at 16:9",
            function()
                render.rect(100, 200, 300, 50, COLOUR)
                local call = calls("drawFilledRect")[1]
                assert.near(100 / 1920, call[1], 1e-9)
                assert.near(1 - 250 / 1080, call[2], 1e-9)
                assert.near(300 / 1920, call[3], 1e-9)
                assert.near(50 / 1080, call[4], 1e-9)
                assert.same({ 0.1, 0.2, 0.3, 0.4 }, { call[5], call[6], call[7], call[8] })
            end
        )

        it("does the same at 21:9, where the reference height is smaller", function()
            build(21 / 9)
            local height = 1920 * 9 / 21
            render.rect(100, 200, 300, 50, COLOUR)
            local call = calls("drawFilledRect")[1]
            assert.near(1 - 250 / height, call[2], 1e-9)
            assert.near(50 / height, call[4], 1e-9)
        end)

        it("puts the top edge of a full-screen rect at 1 and the bottom at 0", function()
            render.rect(0, 0, 1920, 1080, COLOUR)
            local call = calls("drawFilledRect")[1]
            assert.near(0, call[2], 1e-9)
            assert.near(1, call[2] + call[4], 1e-9)
        end)

        it("defaults a missing colour to opaque white", function()
            render.rect(0, 0, 10, 10, nil)
            local call = calls("drawFilledRect")[1]
            assert.same({ 1, 1, 1, 1 }, { call[5], call[6], call[7], call[8] })
        end)
    end)

    describe("frame", function()
        it("draws four rects inside the rectangle", function()
            render.frame(100, 200, 300, 120, 10, COLOUR)
            local rects = calls("drawFilledRect")
            assert.equals(4, #rects)
            local minX, maxX, minY, maxY = 2, -1, 2, -1
            for _, r in ipairs(rects) do
                minX = math.min(minX, r[1])
                maxX = math.max(maxX, r[1] + r[3])
                minY = math.min(minY, r[2])
                maxY = math.max(maxY, r[2] + r[4])
            end
            assert.near(100 / 1920, minX, 1e-9)
            assert.near(400 / 1920, maxX, 1e-9)
            assert.near(1 - 320 / 1080, minY, 1e-9)
            assert.near(1 - 200 / 1080, maxY, 1e-9)
        end)

        it("never lets the thickness exceed half the size", function()
            render.frame(0, 0, 20, 20, 500, COLOUR)
            for _, r in ipairs(calls("drawFilledRect")) do
                assert.is_true(r[3] <= 20 / 1920 + 1e-9)
                assert.is_true(r[4] <= 20 / 1080 + 1e-9)
            end
        end)
    end)

    describe("icon", function()
        local PATH = "C:/Mods/FS25_Taca/icons/stop.dds"

        it("creates the overlay once and reuses it, tinted and flipped", function()
            rec.loadable[PATH] = true
            render.icon("stop", 100, 200, 64, COLOUR)
            render.icon("stop", 300, 400, 64, { r = 1, g = 0, b = 0, a = 1 })
            assert.equals(1, #calls("createImageOverlay"))
            assert.equals(PATH, calls("createImageOverlay")[1][1])
            local drawn = calls("renderOverlay")
            assert.equals(2, #drawn)
            assert.near(100 / 1920, drawn[1][2], 1e-9)
            assert.near(1 - 264 / 1080, drawn[1][3], 1e-9)
            assert.near(64 / 1920, drawn[1][4], 1e-9)
            assert.near(64 / 1080, drawn[1][5], 1e-9)
            assert.same({ 0.1, 0.2, 0.3, 0.4 }, drawn[1][6])
            assert.same({ 1, 0, 0, 1 }, drawn[2][6])
        end)

        it("is square in pixels at 21:9", function()
            build(21 / 9)
            rec.loadable[PATH] = true
            render.icon("stop", 0, 0, 100, COLOUR)
            local drawn = calls("renderOverlay")[1]
            assert.near(100 / 1920, drawn[4], 1e-9)
            assert.near(100 / (1920 * 9 / 21), drawn[5], 1e-9)
        end)

        it(
            "falls back to an outlined square and logs the id once when the file is missing",
            function()
                local lines = Load.captureLog("warn")
                render.icon("nope", 10, 20, 64, COLOUR)
                render.icon("nope", 10, 20, 64, COLOUR)
                assert.equals(1, #calls("createImageOverlay"))
                assert.equals(0, #calls("renderOverlay"))
                assert.equals(8, #calls("drawFilledRect"))
                assert.equals(1, #lines)
                assert.truthy(lines[1]:find("nope", 1, true))
                assert.truthy(lines[1]:find("WARN", 1, true))
            end
        )

        it("falls back without a mod directory and does not remember the failure", function()
            Taca.MOD_DIRECTORY = nil
            render.icon("stop", 0, 0, 64, COLOUR)
            assert.equals(0, #calls("createImageOverlay"))
            assert.equals(4, #calls("drawFilledRect"))
            Taca.MOD_DIRECTORY = "C:/Mods/FS25_Taca/"
            rec.loadable[PATH] = true
            render.icon("stop", 0, 0, 64, COLOUR)
            assert.equals(1, #calls("renderOverlay"))
        end)
    end)

    describe("text", function()
        local function lastText()
            local list = calls("renderText")
            return list[#list]
        end

        it("anchors the middle of the line box and sizes by screen height at 16:9", function()
            render.text(100, 40, 30, "Hello", COLOUR, "left", false)
            local call = lastText()
            assert.near(100 / 1920, call.x, 1e-9)
            assert.near(1 - 55 / 1080, call.y, 1e-9)
            assert.near(30 / 1080, call.fontSize, 1e-9)
            assert.equals("Hello", call.text)
            assert.equals(RenderText.VERTICAL_ALIGN_MIDDLE, call.state.vertical)
        end)

        it("does the same at 21:9", function()
            build(21 / 9)
            local height = 1920 * 9 / 21
            render.text(100, 40, 30, "Hello", COLOUR, "left", false)
            local call = lastText()
            assert.near(1 - 55 / height, call.y, 1e-9)
            assert.near(30 / height, call.fontSize, 1e-9)
        end)

        it("maps alignment and applies colour and bold while drawing", function()
            render.text(0, 0, 30, "a", COLOUR, "center", true)
            local call = lastText()
            assert.equals(RenderText.ALIGN_CENTER, call.state.align)
            assert.is_true(call.state.bold)
            assert.same({ 0.1, 0.2, 0.3, 0.4 }, call.state.colour)
            render.text(0, 0, 30, "a", COLOUR, "right", false)
            assert.equals(RenderText.ALIGN_RIGHT, lastText().state.align)
            render.text(0, 0, 30, "a", COLOUR, "left", false)
            assert.equals(RenderText.ALIGN_LEFT, lastText().state.align)
            render.text(0, 0, 30, "a", COLOUR)
            assert.equals(RenderText.ALIGN_LEFT, lastText().state.align)
            assert.is_false(lastText().state.bold)
        end)

        it("restores the game's text state after every call", function()
            local default = {
                bold = false,
                align = RenderText.ALIGN_LEFT,
                vertical = RenderText.VERTICAL_ALIGN_BASELINE,
                colour = { 1, 1, 1, 1 },
            }
            render.text(0, 0, 30, "a", COLOUR, "right", true)
            assert.same(default, rec.text)
            render.text(0, 0, 30, "a", COLOUR, "center", false)
            assert.same(default, rec.text)
        end)

        it("restores the state and logs once when renderText throws", function()
            local lines = Load.captureLog("warn")
            FakeEngine.define("renderText", function()
                error("boom")
            end)
            render.text(0, 0, 30, "a", COLOUR, "right", true)
            render.text(0, 0, 30, "a", COLOUR, "right", true)
            assert.is_false(rec.text.bold)
            assert.equals(RenderText.ALIGN_LEFT, rec.text.align)
            assert.equals(1, #lines)
        end)

        it("draws nothing for empty text", function()
            render.text(0, 0, 30, "", COLOUR, "left", false)
            assert.equals(0, #calls("renderText"))
        end)
    end)

    describe("textWidth", function()
        it("is in reference pixels whatever the aspect", function()
            assert.near(150, render.textWidth(30, "0123456789"), 1e-6)
            build(21 / 9)
            assert.near(150, render.textWidth(30, "0123456789"), 1e-6)
        end)

        it("measures bold wider and clears the bold flag afterwards", function()
            assert.near(180, render.textWidth(30, "0123456789", true), 1e-6)
            assert.is_false(rec.text.bold)
        end)
    end)

    describe("lifecycle", function()
        it("deletes every overlay it created, and drawing again after stop works", function()
            rec.loadable["C:/Mods/FS25_Taca/icons/a.dds"] = true
            rec.loadable["C:/Mods/FS25_Taca/icons/b.dds"] = true
            render.icon("a", 0, 0, 10, COLOUR)
            render.icon("b", 0, 0, 10, COLOUR)
            assert.is_not_nil(next(rec.overlays))
            lifecycle.stop()
            assert.is_nil(next(rec.overlays))
            assert.equals(2, #calls("delete"))
            render.icon("a", 0, 0, 10, COLOUR)
            assert.equals(3, #calls("createImageOverlay"))
            assert.equals(3, #calls("renderOverlay"))
        end)

        it("is safe to stop twice", function()
            lifecycle.stop()
            lifecycle.stop()
            assert.equals(0, #calls("delete"))
        end)
    end)

    describe("a missing engine function", function()
        it("degrades without throwing and logs once", function()
            local lines = Load.captureLog("warn")
            FakeEngine.define("drawFilledRect", nil)
            FakeEngine.define("renderText", nil)
            FakeEngine.define("getTextWidth", nil)
            FakeEngine.define("createImageOverlay", nil)
            FakeEngine.define("delete", nil)
            assert.has_no.errors(function()
                render.rect(0, 0, 10, 10, COLOUR)
                render.rect(0, 0, 10, 10, COLOUR)
                render.frame(0, 0, 10, 10, 2, COLOUR)
                render.icon("x", 0, 0, 10, COLOUR)
                render.text(0, 0, 30, "a", COLOUR, "left", false)
                lifecycle.stop()
            end)
            assert.near(15, render.textWidth(30, "a"), 1e-9)
            assert.is_true(#lines >= 3)
        end)
    end)
end)
