local Load = require("spec.support.load")

describe("ModeMachine", function()
    local mm, changes, logLines

    local function listen()
        changes = {}
        mm:onChange(function(mode, overlay, context)
            changes[#changes + 1] = { mode, overlay, context }
        end)
    end

    before_each(function()
        Load.core()
        logLines = Load.captureLog("debug")
        mm = Taca.ModeMachine.new({ lookReturnMs = 4000 })
        listen()
    end)

    it("starts on foot in walk mode with no overlay", function()
        assert.equals("foot", mm.context)
        assert.equals("walk", mm:mode())
        assert.is_nil(mm:overlay())
        assert.equals(0, #changes)
    end)

    describe("context", function()
        it("entering a vehicle selects drive", function()
            mm:setContext("vehicle")
            assert.same({ "drive", nil, "vehicle" }, changes[1])
            assert.equals("drive", mm:mode())
        end)

        it("leaving a vehicle selects walk", function()
            mm:setContext("vehicle")
            mm:setContext("foot")
            assert.equals("walk", mm:mode())
            assert.same({ "walk", nil, "foot" }, changes[2])
        end)

        it("setting the same context changes nothing and notifies nobody", function()
            mm:setContext("foot")
            assert.equals(0, #changes)
            mm:setContext("vehicle")
            mm:setContext("vehicle")
            assert.equals(1, #changes)
        end)

        it("refuses an unknown context", function()
            assert.is_false(mm:setContext("boat"))
            assert.equals("foot", mm.context)
            assert.is_true(mm:setContext("vehicle"))
        end)

        it("remembers look across a context change", function()
            mm:setContext("vehicle")
            mm:toggleLook()
            mm:setContext("foot")
            mm:setContext("vehicle")
            assert.equals("look", mm:mode())
        end)

        it("never remembers tool across a context change", function()
            mm:setContext("vehicle")
            mm:toggleTool()
            mm:setContext("foot")
            mm:setContext("vehicle")
            assert.equals("drive", mm:mode())
        end)

        it("keeps an open overlay open", function()
            mm:setContext("vehicle")
            mm:openOverlay("wheel")
            mm:setContext("foot")
            assert.equals("wheel", mm:overlay())
            assert.equals("walk", mm:mode())
        end)
    end)

    describe("toggles", function()
        before_each(function()
            mm:setContext("vehicle")
        end)

        it("toggleLook switches between drive and look and returns the new mode", function()
            assert.equals("look", mm:toggleLook())
            assert.equals("drive", mm:toggleLook())
        end)

        it("toggleLook from tool goes to look", function()
            mm:toggleTool()
            assert.equals("look", mm:toggleLook())
        end)

        it("toggleTool goes drive to tool and back, and look to tool", function()
            assert.equals("tool", mm:toggleTool())
            assert.equals("drive", mm:toggleTool())
            mm:toggleLook()
            assert.equals("tool", mm:toggleTool())
        end)

        it("does nothing on foot", function()
            mm:setContext("foot")
            assert.is_nil(mm:toggleLook())
            assert.is_nil(mm:toggleTool())
            assert.equals("walk", mm:mode())
        end)
    end)

    describe("setMode", function()
        it("accepts valid modes for the context and refuses others", function()
            assert.is_true(mm:setMode("walk"))
            assert.is_false(mm:setMode("drive"))
            assert.is_false(mm:setMode("look"))
            mm:setContext("vehicle")
            assert.is_true(mm:setMode("tool"))
            assert.equals("tool", mm:mode())
            assert.is_true(mm:setMode("look"))
            assert.is_true(mm:setMode("drive"))
            assert.is_false(mm:setMode("walk"))
            assert.is_false(mm:setMode("sleep"))
            assert.equals("drive", mm:mode())
        end)

        it("notifies once on a real change and not on a repeat", function()
            mm:setContext("vehicle")
            changes = {}
            mm:setMode("look")
            mm:setMode("look")
            assert.equals(1, #changes)
        end)
    end)

    describe("look auto-return (CTL-4)", function()
        before_each(function()
            mm:setContext("vehicle")
            mm:toggleLook()
        end)

        it("stays in look at 3999 ms and returns to drive at 4000 ms", function()
            mm:update(3999, false)
            assert.equals("look", mm:mode())
            mm:update(1, false)
            assert.equals("drive", mm:mode())
        end)

        it("accumulates over several frames", function()
            for _ = 1, 3 do
                mm:update(1000, false)
            end
            assert.equals("look", mm:mode())
            mm:update(1000, false)
            assert.equals("drive", mm:mode())
        end)

        it("is restarted by mouse movement", function()
            mm:update(3000, false)
            mm:update(16, true)
            mm:update(3999, false)
            assert.equals("look", mm:mode())
            mm:update(1, false)
            assert.equals("drive", mm:mode())
        end)

        it("restarts whenever look is entered", function()
            mm:update(3000, false)
            mm:toggleLook()
            mm:toggleLook()
            mm:update(3999, false)
            assert.equals("look", mm:mode())
        end)

        it("does not run while an overlay is open", function()
            mm:update(3000, false)
            mm:openOverlay("wheel")
            mm:update(10000, false)
            mm:closeOverlay()
            assert.equals("look", mm:mode())
            mm:update(999, false)
            assert.equals("look", mm:mode())
            mm:update(1, false)
            assert.equals("drive", mm:mode())
        end)

        it("is disabled by a zero time and can be changed", function()
            mm:setLookReturnMs(0)
            mm:update(100000, false)
            assert.equals("look", mm:mode())
            mm:setLookReturnMs(1000)
            mm:update(1000, false)
            assert.equals("drive", mm:mode())
        end)

        it("can start disabled", function()
            local off = Taca.ModeMachine.new({ lookReturnMs = 0 })
            off:setContext("vehicle")
            off:toggleLook()
            off:update(100000, false)
            assert.equals("look", off:mode())
        end)

        it("does nothing outside look mode", function()
            mm:toggleLook()
            changes = {}
            mm:update(100000, false)
            assert.equals("drive", mm:mode())
            assert.equals(0, #changes)
        end)

        it("notifies once on return", function()
            changes = {}
            mm:update(4000, false)
            mm:update(4000, false)
            assert.same({ { "drive", nil, "vehicle" } }, changes)
        end)
    end)

    describe("overlays (ACT-6)", function()
        before_each(function()
            mm:setContext("vehicle")
            changes = {}
        end)

        it("opens each known overlay and reports it", function()
            for _, name in ipairs({ "wheel", "board", "picker", "resume", "settings" }) do
                assert.is_true(mm:openOverlay(name))
                assert.equals(name, mm:overlay())
            end
        end)

        it("refuses an unknown name and leaves state untouched", function()
            mm:openOverlay("wheel")
            changes = {}
            assert.is_false(mm:openOverlay("bogus"))
            assert.equals("wheel", mm:overlay())
            assert.equals(0, #changes)
        end)

        it("replaces the current overlay", function()
            mm:openOverlay("wheel")
            mm:openOverlay("board")
            assert.equals("board", mm:overlay())
            assert.equals(2, #changes)
        end)

        it("closeOverlay returns the name closed, or nil", function()
            assert.is_nil(mm:closeOverlay())
            assert.equals(0, #changes)
            mm:openOverlay("picker")
            assert.equals("picker", mm:closeOverlay())
            assert.is_nil(mm:overlay())
            assert.is_nil(mm:closeOverlay())
        end)

        it("does not notify when reopening the same overlay", function()
            mm:openOverlay("wheel")
            mm:openOverlay("wheel")
            assert.equals(1, #changes)
        end)

        it("leaves the mode underneath untouched", function()
            mm:toggleLook()
            mm:openOverlay("wheel")
            assert.equals("look", mm:mode())
            mm:closeOverlay()
            assert.equals("look", mm:mode())
        end)
    end)

    describe("who the mouse belongs to", function()
        it("steers only in vehicle drive with no overlay and no assist (CTL-13)", function()
            assert.is_false(mm:steersWithMouse(false))
            mm:setContext("vehicle")
            assert.is_true(mm:steersWithMouse(false))
            assert.is_true(mm:steersWithMouse(nil))
            assert.is_false(mm:steersWithMouse(true))
            mm:openOverlay("wheel")
            assert.is_false(mm:steersWithMouse(false))
            mm:closeOverlay()
            mm:toggleLook()
            assert.is_false(mm:steersWithMouse(false))
            mm:toggleTool()
            assert.is_false(mm:steersWithMouse(false))
        end)
    end)

    describe("persistence (CTL-9)", function()
        it("serializes the remembered vehicle mode", function()
            assert.same({ vehicleMode = "drive" }, mm:serialize())
            mm:setContext("vehicle")
            mm:toggleLook()
            assert.same({ vehicleMode = "look" }, mm:serialize())
            mm:setContext("foot")
            assert.same({ vehicleMode = "look" }, mm:serialize())
        end)

        it("saves tool as drive", function()
            mm:setContext("vehicle")
            mm:toggleTool()
            assert.same({ vehicleMode = "drive" }, mm:serialize())
        end)

        it("round-trips through restore", function()
            mm:setContext("vehicle")
            mm:toggleLook()
            local saved = mm:serialize()
            local fresh = Taca.ModeMachine.new()
            fresh:restore(saved)
            fresh:setContext("vehicle")
            assert.equals("look", fresh:mode())
        end)

        it("applies a restore immediately when already in a vehicle", function()
            mm:setContext("vehicle")
            changes = {}
            mm:restore({ vehicleMode = "look" })
            assert.equals("look", mm:mode())
            assert.equals(1, #changes)
        end)

        it("ignores nil and invalid input", function()
            mm:setContext("vehicle")
            mm:toggleLook()
            changes = {}
            mm:restore(nil)
            mm:restore("look")
            mm:restore({})
            mm:restore({ vehicleMode = "tool" })
            mm:restore({ vehicleMode = 5 })
            assert.equals("look", mm:mode())
            assert.same({ vehicleMode = "look" }, mm:serialize())
            assert.equals(0, #changes)
        end)
    end)

    describe("onChange", function()
        it("passes mode, overlay and context", function()
            mm:setContext("vehicle")
            mm:toggleLook()
            mm:openOverlay("wheel")
            assert.same({
                { "drive", nil, "vehicle" },
                { "look", nil, "vehicle" },
                { "look", "wheel", "vehicle" },
            }, changes)
        end)

        it("calls every listener once per change", function()
            local second = 0
            mm:onChange(function()
                second = second + 1
            end)
            mm:setContext("vehicle")
            mm:setContext("vehicle")
            assert.equals(1, #changes)
            assert.equals(1, second)
        end)

        it("survives a listener that throws and still calls the others", function()
            local reached = 0
            mm = Taca.ModeMachine.new()
            mm:onChange(function()
                error("boom")
            end)
            mm:onChange(function()
                reached = reached + 1
            end)
            mm:setContext("vehicle")
            assert.equals("drive", mm:mode())
            assert.equals(1, reached)
            assert.equals(1, #logLines)
            assert.is_truthy(logLines[1]:find("ERROR", 1, true))
            assert.is_truthy(logLines[1]:find("boom", 1, true))
        end)
    end)

    describe("describe (CTL-6)", function()
        it("gives an icon and a string id for every mode", function()
            assert.same({ icon = "mode_walk", stringId = "mode.walk" }, mm:describe())
            mm:setContext("vehicle")
            assert.same({ icon = "mode_drive", stringId = "mode.drive" }, mm:describe())
            mm:toggleLook()
            assert.same({ icon = "mode_look", stringId = "mode.look" }, mm:describe())
            mm:toggleTool()
            assert.same({ icon = "mode_tool", stringId = "mode.tool" }, mm:describe())
        end)

        it("shows the underlying mode while an overlay is open", function()
            mm:setContext("vehicle")
            mm:toggleLook()
            mm:openOverlay("board")
            assert.same({ icon = "mode_look", stringId = "mode.look" }, mm:describe())
        end)

        it("uses string ids that exist with a label and a speak text", function()
            for _, mode in ipairs({ "drive", "look", "tool", "walk" }) do
                assert.is_true(Taca.Strings.has("mode." .. mode))
            end
            for _, id in ipairs({
                "pace.back",
                "pace.stop",
                "pace.walk",
                "pace.run",
                "speed.stopped",
                "speed.forward",
                "speed.reverse",
            }) do
                assert.is_true(Taca.Strings.has(id), id)
            end
            assert.equals("Back 12 km/h", Taca.Strings.label("speed.reverse", { kph = 12 }))
            assert.equals("12 km/h", Taca.Strings.label("speed.forward", { kph = 12 }))
        end)
    end)
end)
