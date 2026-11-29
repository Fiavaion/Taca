-- The whole mod, as the game runs it: the real listener, the real adapters joined by
-- EnginePorts and the real app, on stand-ins for the game's globals. It proves the wiring
-- (every port filled, start-up, frames, unload), not the game's behaviour.

local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Shell = require("spec.support.engine.shell")
local Shellio = require("spec.support.engine.shellio")
local State = require("spec.support.engine.state")
local Tools = require("spec.support.engine.tools")
local Driving = require("spec.support.engine.driving")

describe("the mod on the engine adapters", function()
    local listener, printed, savedPrint

    local function frame()
        Shell.timeSec = Shell.timeSec + 0.016
        listener:update(16)
        listener:draw()
    end

    local function frames(count)
        for _ = 1, count do
            frame()
        end
    end

    local function lines(pattern)
        local found = {}
        for _, line in ipairs(printed) do
            if string.find(line, pattern) then
                found[#found + 1] = line
            end
        end
        return found
    end

    before_each(function()
        Load.upTo("engine")
        FakeEngine.install()
        Shell.install()
        Shellio.install(FakeEngine, { aspect = 16 / 9 })
        State.install()
        Tools.install(FakeEngine)
        Driving.install()
        Taca.MOD_VERSION = "0.1.0.0"
        Taca.MOD_DIRECTORY = "C:/Mods/FS25_Taca/"
        printed = {}
        savedPrint = _G.print
        _G.print = function(line)
            printed[#printed + 1] = tostring(line)
        end
        Taca.Mod.register()
        listener = Shell.listeners[1]
    end)

    after_each(function()
        listener:deleteMap()
        _G.print = savedPrint
        FakeEngine.uninstall()
    end)

    it("fills every port of the contract from the real adapters", function()
        local ports, lifecycles = Taca.EnginePorts.build(Taca.Engine.new())
        assert.same({}, Taca.EnginePorts.missing(ports))
        assert.same({}, Taca.EnginePorts.unlisted(ports))
        assert.is_true(#lifecycles >= 4)
    end)

    it("starts with a passing self-test and no error line", function()
        listener:loadMap("map")
        assert.same({}, lines("start%-up failed"))
        assert.equals(1, #lines("self%-test begin"))
        assert.equals(1, #lines("self%-test end: OK"))
        assert.same({}, lines("%[Taca%] ERROR"))
        assert.same({}, Taca.Safe.failures())
    end)

    it("runs frames on foot without a failure in any adapter", function()
        listener:loadMap("map")
        frames(120)
        assert.same({}, Taca.Safe.failures())
        assert.same({}, lines("%[Taca%] ERROR"))
    end)

    it("answers the console commands through the game's console", function()
        listener:loadMap("map")
        frame()
        for _, name in ipairs({ "tacaRun", "tacaList", "tacaCheck", "tacaOverlay", "tacaDump" }) do
            local command = Shell.consoleCommands[name]
            assert.is_not_nil(command, name .. " is not registered with the game")
            local answer = command.target[command.methodName](command.target, "")
            assert.equals("string", type(answer), name)
        end
        assert.same({}, Taca.Safe.failures())
    end)

    it("opens the Farm Board from its key and closes it again", function()
        listener:loadMap("map")
        -- The game builds the player's action events once the player exists.
        Shell.rebuild()
        frame()
        Shell.press("TACA_BOARD")
        frame()
        assert.is_true(FakeEngine.input:getShowMouseCursor())
        -- Long enough apart that the second press is not filtered as a repeat (CMD-5).
        frames(60)
        Shell.press("TACA_BOARD")
        frame()
        assert.is_false(FakeEngine.input:getShowMouseCursor())
        assert.same({}, Taca.Safe.failures())
    end)

    it(
        "drives a tractor with one hand: the mouse steers, the wheel sets a speed, Stop stops",
        function()
            listener:loadMap("map")
            local tractor = Driving.tractor({ id = "t1" })
            Driving.enter(tractor)
            Shell.rebuild(Shell.VEHICLE_CONTEXT)
            frames(3)

            Shell.axis("AXIS_LOOK_LEFTRIGHT_VEHICLE", 0.2, true)
            frame()
            assert.is_true(tractor.spec_drivable.lastInputValues.axisSteer ~= 0)

            local cruise = tractor.spec_drivable.cruiseControl
            listener:mouseEvent(0.5, 0.5, false, true, 4)
            frame()
            assert.equals(Driving.CRUISE.ACTIVE, cruise.state)
            assert.equals(5, cruise.speed)

            frames(60)
            Shell.press("TACA_STOP")
            frame()
            assert.equals(Driving.CRUISE.OFF, cruise.state)
            assert.is_true(tractor.spec_drivable.brakeToStop)
            assert.same({}, Taca.Safe.failures())
            assert.same({}, lines("%[Taca%] ERROR"))
        end
    )

    it("leaves nothing behind on unload, and starts cleanly a second time", function()
        listener:loadMap("map")
        frame()
        listener:deleteMap()
        assert.same({}, Shell.consoleCommands)
        listener:loadMap("map")
        frame()
        assert.equals(2, #lines("self%-test end: OK"))
        assert.same({}, Taca.Safe.failures())
    end)
end)
