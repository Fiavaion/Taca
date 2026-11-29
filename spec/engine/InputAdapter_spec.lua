local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Shell = require("spec.support.engine.shell")

describe("InputAdapter", function()
    local engine, input, lifecycle, received, pointers

    before_each(function()
        Load.groups({ "core", "engine" })
        FakeEngine.install()
        Shell.install()
        engine = Taca.Engine.new()
        received, pointers = {}, {}
        engine.sink = {
            input = function(name)
                received[#received + 1] = name
                return true
            end,
            pointer = function(x, y)
                pointers[#pointers + 1] = { x, y }
            end,
        }
        local groups
        groups, lifecycle = Taca.InputAdapter.new(engine)
        input = groups.input
    end)

    after_each(FakeEngine.uninstall)

    describe("actions", function()
        it("sends each action's input name once per press, on foot", function()
            lifecycle.start()
            Shell.rebuild(nil)
            local expected = {}
            for _, entry in ipairs(Taca.InputAdapter.ACTIONS) do
                Shell.press(entry.action)
                expected[#expected + 1] = entry.input
            end
            assert.same({
                "look",
                "wheel",
                "tool",
                "board",
                "stop",
                "faster",
                "slower",
                "read",
                "again",
                "listen",
            }, expected)
            assert.same(expected, received)
        end)

        it("registers key-down only, active, with the help text hidden", function()
            lifecycle.start()
            Shell.rebuild(nil)
            for _, event in ipairs(FakeEngine.input.events) do
                if event.actionName == "TACA_STOP" then
                    assert.is_false(event.triggerUp)
                    assert.is_true(event.triggerDown)
                    assert.is_false(event.triggerAlways)
                    assert.is_true(event.isActive)
                    assert.equals(Shell.component, event.targetObject)
                    assert.is_true(FakeEngine.input.hiddenText[event.id])
                end
            end
        end)

        it("comes back in the vehicle context and does not fire twice after a rebuild", function()
            lifecycle.start()
            Shell.rebuild(nil)
            Shell.rebuild(Shell.VEHICLE_CONTEXT)
            Shell.rebuild(Shell.VEHICLE_CONTEXT)
            assert.equals(1, Shell.count("TACA_STOP", Shell.VEHICLE_CONTEXT))
            assert.equals(1, Shell.count("TACA_STOP", nil))
            Shell.press("TACA_STOP")
            assert.same({ "stop" }, received)
        end)

        it("lists each registered action once for the self-test block", function()
            lifecycle.start()
            Shell.rebuild(nil)
            Shell.rebuild(Shell.VEHICLE_CONTEXT)
            assert.equals(10, #engine.registered.actions)
            assert.truthy(Taca.Util.indexOf(engine.registered.actions, "TACA_BOARD"))
        end)

        it("skips an action the game does not know and says so once", function()
            local lines = Load.captureLog("warn")
            InputAction.TACA_TOOL = nil
            lifecycle.start()
            Shell.rebuild(nil)
            Shell.rebuild(Shell.VEHICLE_CONTEXT)
            assert.is_nil(Taca.Util.indexOf(engine.registered.actions, "TACA_TOOL"))
            assert.equals(9, #engine.registered.actions)
            assert.equals(1, #lines)
            assert.truthy(lines[1]:find("TACA_TOOL", 1, true))
        end)

        it("installs one hook and removes every event on stop", function()
            lifecycle.start()
            assert.same(
                { "PlayerInputComponent.registerGlobalPlayerActionEvents" },
                engine.hooks:names()
            )
            Shell.rebuild(nil)
            Shell.rebuild(Shell.VEHICLE_CONTEXT)
            lifecycle.stop()
            assert.equals(0, #FakeEngine.input.events)
        end)

        it("contains an app that throws on input", function()
            Load.captureLog("warn")
            engine.sink.input = function()
                error("bang")
            end
            lifecycle.start()
            Shell.rebuild(nil)
            assert.has_no.errors(function()
                Shell.press("TACA_STOP")
            end)
        end)
    end)

    describe("mouseDelta", function()
        it("sums the mouse look axes of one frame in the game's mouse units", function()
            lifecycle.start()
            Shell.rebuild(nil)
            Shell.axis("AXIS_LOOK_LEFTRIGHT_PLAYER", 3, true)
            Shell.axis("AXIS_LOOK_LEFTRIGHT_PLAYER", 2, true)
            Shell.axis("AXIS_LOOK_UPDOWN_PLAYER", -1, true)
            lifecycle.update(16)
            local scale = Taca.InputAdapter.MOUSE_AXIS_SCALE
            local dx, dy = input.mouseDelta()
            assert.is_true(math.abs(dx - 5 * scale) < 1e-12)
            assert.is_true(math.abs(dy + scale) < 1e-12)
            assert.same({ dx, dy }, { input.mouseDelta() })
            lifecycle.update(16)
            assert.same({ 0, 0 }, { input.mouseDelta() })
        end)

        it("ignores a gamepad on the same axes", function()
            lifecycle.start()
            Shell.rebuild(nil)
            Shell.axis("AXIS_LOOK_LEFTRIGHT_PLAYER", 3, false)
            lifecycle.update(16)
            assert.same({ 0, 0 }, { input.mouseDelta() })
        end)

        it("reads the vehicle look axes in a vehicle", function()
            lifecycle.start()
            Shell.rebuild(Shell.VEHICLE_CONTEXT)
            assert.equals(1, Shell.count("AXIS_LOOK_LEFTRIGHT_VEHICLE", Shell.VEHICLE_CONTEXT))
            assert.equals(0, Shell.count("AXIS_LOOK_LEFTRIGHT_PLAYER", Shell.VEHICLE_CONTEXT))
            Shell.axis("AXIS_LOOK_LEFTRIGHT_VEHICLE", 1, true)
            lifecycle.update(16)
            assert.is_true(input.mouseDelta() > 0)
        end)
    end)

    describe("setCursor", function()
        it("shows and hides the cursor and restores the first state on stop", function()
            FakeEngine.input.cursor = false
            assert.same({ true }, { input.setCursor(true) })
            assert.is_true(FakeEngine.input.cursor)
            input.setCursor(false)
            input.setCursor(true)
            lifecycle.stop()
            assert.is_false(FakeEngine.input.cursor)
        end)

        it("says not supported without the input binding", function()
            FakeEngine.input.setShowMouseCursor = nil
            assert.same({ false, "not_supported" }, { input.setCursor(true) })
        end)
    end)

    describe("mouse routing", function()
        before_each(function()
            FakeEngine.define("g_screenAspectRatio", 16 / 9)
        end)

        it("sends every position as reference pixels from the top left", function()
            Taca.InputAdapter.mouseEvent(engine, 0.5, 0.75, false, false, 0)
            Taca.InputAdapter.mouseEvent(engine, 0, 1, false, false, 0)
            assert.same({ { 960, 270 }, { 0, 0 } }, pointers)
            assert.same({}, received)
        end)

        it("makes a left press the main click, once", function()
            Taca.InputAdapter.mouseEvent(engine, 0.5, 0.5, true, false, 1)
            Taca.InputAdapter.mouseEvent(engine, 0.5, 0.5, false, true, 1)
            assert.same({ "primary" }, received)
        end)

        it("turns one wheel notch into one speed step", function()
            Taca.InputAdapter.mouseEvent(engine, 0.5, 0.5, true, false, 4)
            Taca.InputAdapter.mouseEvent(engine, 0.5, 0.5, false, true, 4)
            Taca.InputAdapter.mouseEvent(engine, 0.5, 0.5, false, true, 5)
            assert.same({ "faster", "slower" }, received)
        end)

        it("leaves the right and middle buttons to their actions", function()
            Taca.InputAdapter.mouseEvent(engine, 0.5, 0.5, true, false, 3)
            Taca.InputAdapter.mouseEvent(engine, 0.5, 0.5, true, false, 2)
            assert.same({}, received)
        end)
    end)
end)
