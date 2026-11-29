local Load = require("spec.support.load")
local Helper = require("spec.ui.hud_helper")

describe("HintBar", function()
    local services, world, bar, state

    local function draw()
        world.draw = {}
        bar:draw(state)
    end

    local function startSequence()
        services.sequencer:define("work.start", function()
            return {
                {
                    command = "test.step",
                    label = "cmd.tool.lower",
                    waitFor = function()
                        return false
                    end,
                },
                { command = "test.step", label = "cmd.tool.power" },
            }
        end)
        assert.is_true(services.sequencer:start("work.start", state))
    end

    local function failure(reason, source)
        return { id = "tool.lower", ok = false, reason = reason, source = source or "wheel" }
    end

    local function hintPicker()
        return {
            pick = function()
                return {
                    command = "tool.attach",
                    args = {},
                    stringId = "cmd.tool.attach",
                    textArgs = { name = "Plough" },
                }
            end,
        }
    end

    before_each(function()
        Load.upTo("ui")
        services, world = Helper.build()
        bar = Taca.HintBar.new(services)
        state = Helper.state(services, "vehicle")
        state.nowMs = 1000
        bar:update(0, state)
    end)

    it("says nothing when there is nothing to say", function()
        assert.is_nil(bar:current())
        draw()
        assert.equals(0, #world.draw)
    end)

    describe("a running sequence", function()
        it("shows the step and its place in words", function()
            startSequence()
            local line = bar:current()
            assert.equals("hud.sequence", line.stringId)
            assert.same({ step = "Lower tool", index = 1, count = 2 }, line.args)
            draw()
            assert.is_true(Helper.hasText(world, "Lower tool (step 1 of 2)"))
        end)

        it("beats a recent result and the smart hint", function()
            services.settings.values["input.smartClick"] = true
            Taca.SmartHint = hintPicker()
            bar:onResult(failure("blocked"))
            startSequence()
            assert.equals("hud.sequence", bar:current().stringId)
        end)

        it("gives way to the result once it has finished", function()
            startSequence()
            services.sequencer:cancel()
            bar:onResult(failure("blocked"))
            assert.equals("reason.blocked", bar:current().stringId)
        end)
    end)

    describe("the last result", function()
        it("shows a failure as its reason in words with the disabled mark", function()
            bar:onResult(failure("no_tool"))
            local line = bar:current()
            assert.equals("reason.no_tool", line.stringId)
            assert.equals("mark_disabled", line.icon)
            draw()
            assert.is_true(Helper.hasText(world, "No tool"))
            assert.is_true(Helper.hasIcon(world, "mark_disabled"))
        end)

        it("says nothing for a success", function()
            bar:onResult({ id = "tool.lower", ok = true, source = "wheel" })
            assert.is_nil(bar:current())
        end)

        it("ignores a filtered repeat", function()
            bar:onResult(failure("too_soon"))
            assert.is_nil(bar:current())
        end)

        it("ignores results of sequence steps", function()
            bar:onResult(failure("blocked", "sequence"))
            assert.is_nil(bar:current())
        end)

        it("lasts three seconds, to the millisecond", function()
            bar:onResult(failure("blocked"))
            bar:update(2999, state)
            assert.is_not_nil(bar:current())
            bar:update(1, state)
            assert.is_nil(bar:current())
        end)

        it("restarts the three seconds for a newer failure", function()
            bar:onResult(failure("blocked"))
            bar:update(2000, state)
            bar:onResult(failure("no_tool"))
            bar:update(2000, state)
            assert.equals("reason.no_tool", bar:current().stringId)
            bar:update(1000, state)
            assert.is_nil(bar:current())
        end)

        it("beats the smart hint", function()
            services.settings.values["input.smartClick"] = true
            Taca.SmartHint = hintPicker()
            bar:onResult(failure("blocked"))
            assert.equals("reason.blocked", bar:current().stringId)
        end)
    end)

    describe("when a sequence finishes", function()
        it("says start work is done", function()
            bar:onSequenceFinish({ id = "work.start", ok = true })
            assert.equals("seq.done.start", bar:current().stringId)
        end)

        it("says stop work is done", function()
            bar:onSequenceFinish({ id = "work.stop", ok = true })
            assert.equals("seq.done.stop", bar:current().stringId)
        end)

        it("names the step that failed", function()
            bar:onSequenceFinish({
                id = "work.start",
                ok = false,
                reason = "timeout",
                failedLabel = "cmd.tool.lower",
            })
            local line = bar:current()
            assert.equals("seq.failed", line.stringId)
            assert.same({ step = "Lower tool" }, line.args)
            assert.equals("mark_disabled", line.icon)
        end)

        it("says nothing when the player cut it short", function()
            bar:onResult(failure("blocked"))
            bar:onSequenceFinish({ id = "work.start", ok = false, cancelled = true })
            assert.is_nil(bar:current())
        end)

        it("has words for every message it can show", function()
            for _, id in ipairs({ "seq.done.start", "seq.done.stop", "seq.failed" }) do
                assert.is_true(Taca.Strings.has(id), "missing string " .. id)
            end
        end)
    end)

    describe("the smart click hint", function()
        local function enable()
            services.settings.values["input.smartClick"] = true
            Taca.SmartHint = hintPicker()
            bar:update(0, state)
        end

        it("shows what a click would do", function()
            enable()
            local line = bar:current()
            assert.equals("hud.hint", line.stringId)
            assert.same({ action = "Attach" }, line.args)
            assert.equals("icon_tool_attach", line.icon)
            draw()
            assert.is_true(Helper.hasText(world, "Click: Attach"))
            assert.is_true(Helper.hasIcon(world, "icon_tool_attach"))
        end)

        it("is off when the setting is off", function()
            enable()
            services.settings.values["input.smartClick"] = false
            assert.is_nil(bar:current())
        end)

        it("shows nothing when nothing is worth a click", function()
            enable()
            Taca.SmartHint.pick = function()
                return nil
            end
            assert.is_nil(bar:current())
        end)

        it("passes the latest state to the hint", function()
            enable()
            local seen = nil
            Taca.SmartHint.pick = function(given)
                seen = given
                return nil
            end
            local later = Helper.state(services, "vehicle")
            bar:update(16, later)
            bar:current()
            assert.equals(later, seen)
        end)
    end)

    describe("drawing", function()
        it("sits at the bottom left on a backing panel with text of 28 px or more", function()
            bar:onResult(failure("blocked"))
            draw()
            local panel = Helper.ops(world, "rect")[1]
            assert.equals(16, panel.x)
            assert.is_true(panel.y + panel.h <= 1080)
            assert.is_true(panel.y > 540)
            for _, call in ipairs(Helper.ops(world, "text")) do
                assert.is_true(call.size >= 28)
            end
        end)

        it("is hidden under a cursor overlay, visible under the wheel", function()
            bar:onResult(failure("blocked"))
            services.overlays:open("board", {}, state)
            draw()
            assert.equals(0, #world.draw)
            services.overlays:open("wheel", {}, state)
            draw()
            assert.is_true(#world.draw > 0)
        end)

        it("fits the screen at 160% and stays out of the bottom centre", function()
            services.settings.values["ui.scalePct"] = 160
            startSequence()
            draw()
            assert.is_true(Helper.onScreen(services.ports, world))
            local panel = Helper.ops(world, "rect")[1]
            assert.is_true(panel.x + panel.w < 960)
        end)
    end)

    describe("the listener (SPK-1)", function()
        local heard

        before_each(function()
            heard = {}
            bar:onShow(function(line)
                heard[#heard + 1] = line.stringId
            end)
        end)

        it("hears each failure and each finished sequence as it appears", function()
            bar:onResult(failure("no_tool"))
            bar:onSequenceFinish({ id = "work.start", ok = true })
            assert.same({ "reason.no_tool", "seq.done.start" }, heard)
        end)

        it("hears nothing that the bar does not show", function()
            bar:onResult({ id = "tool.lower", ok = true, source = "wheel" })
            bar:onResult(failure("too_soon"))
            bar:onResult(failure("no_tool", "sequence"))
            bar:onSequenceFinish({ id = "work.start", cancelled = true })
            assert.same({}, heard)
        end)
    end)
end)
