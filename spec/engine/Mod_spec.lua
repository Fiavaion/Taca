local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Shell = require("spec.support.engine.shell")

describe("Mod", function()
    local listener, apps, printed, savedPrint, builds

    -- Stand-ins for the two lead-owned modules Mod calls: EnginePorts merges the real game
    -- and input adapters; App records every call.
    local function stubLead()
        builds = 0
        Taca.EnginePorts = {
            build = function(engine)
                builds = builds + 1
                local ports, lifecycles = {}, {}
                for _, adapter in ipairs({ Taca.GameAdapter, Taca.InputAdapter }) do
                    local groups, lifecycle = adapter.new(engine)
                    for name, group in pairs(groups) do
                        ports[name] = group
                    end
                    lifecycles[#lifecycles + 1] = lifecycle
                end
                return ports, lifecycles
            end,
        }
        apps = {}
        Taca.App = {
            new = function(ports, options)
                local app = { ports = ports, options = options, calls = {}, inputs = {} }
                local function record(name)
                    return function(self, ...)
                        self.calls[#self.calls + 1] = name
                        if self.throws == name then
                            error("bang in " .. name)
                        end
                        if name == "input" then
                            self.inputs[#self.inputs + 1] = (...)
                            return true
                        end
                        if name == "pointer" then
                            self.pointerAt = { ... }
                        end
                    end
                end
                for _, name in ipairs({ "start", "stop", "update", "draw", "pointer", "input" }) do
                    app[name] = record(name)
                end
                apps[#apps + 1] = app
                return app
            end,
        }
    end

    local function count(list, value)
        local n = 0
        for _, item in ipairs(list) do
            if item == value then
                n = n + 1
            end
        end
        return n
    end

    before_each(function()
        Load.groups({ "core", "engine" })
        FakeEngine.install()
        Shell.install()
        stubLead()
        Taca.MOD_VERSION = "0.1.0.0"
        printed = {}
        savedPrint = _G.print
        _G.print = function(line)
            printed[#printed + 1] = line
        end
        Taca.Mod.register()
        listener = Shell.listeners[1]
    end)

    after_each(function()
        _G.print = savedPrint
        FakeEngine.uninstall()
    end)

    it("registers one listener with the game", function()
        assert.equals(1, #Shell.listeners)
        assert.equals(Taca.Mod.listener, listener)
    end)

    it("starts on loadMap, once", function()
        listener:loadMap("map")
        listener:loadMap("map")
        listener:update(16)
        assert.equals(1, #apps)
        assert.equals(1, count(apps[1].calls, "start"))
        assert.equals("0.1.0.0", apps[1].options.version)
        assert.truthy(apps[1].ports.game)
        assert.truthy(apps[1].ports.input)
    end)

    it("starts from the first update when loadMap was skipped", function()
        listener:update(16)
        listener:update(16)
        assert.equals(1, #apps)
        assert.same({ "start", "update", "update" }, apps[1].calls)
    end)

    it("passes frames, drawing and mouse events to the app", function()
        FakeEngine.define("g_screenAspectRatio", 16 / 9)
        listener:loadMap("map")
        listener:update(16)
        listener:draw()
        listener:mouseEvent(0.5, 0.75, true, false, 1)
        local app = apps[1]
        assert.same({ "start", "update", "draw", "pointer", "input" }, app.calls)
        assert.same({ 960, 270 }, app.pointerAt)
        assert.same({ "primary" }, app.inputs)
    end)

    it("routes a pressed action to the app's input", function()
        listener:loadMap("map")
        Shell.rebuild(nil)
        Shell.press("TACA_BOARD")
        assert.same({ "board" }, apps[1].inputs)
    end)

    it("installs the log sink with the [Taca] prefix and removes it on unload", function()
        listener:loadMap("map")
        Taca.Log.error("one")
        listener:deleteMap()
        Taca.Log.error("two")
        assert.same({ "[Taca] ERROR one" }, printed)
    end)

    it("contains an app method that throws and logs it once", function()
        listener:loadMap("map")
        apps[1].throws = "update"
        assert.has_no.errors(function()
            listener:update(16)
            listener:update(16)
            listener:draw()
        end)
        local failures = 0
        for _, line in ipairs(printed) do
            if line:find("app.update", 1, true) then
                failures = failures + 1
            end
        end
        assert.equals(1, failures)
        assert.equals(1, count(apps[1].calls, "draw"))
    end)

    describe("a start-up that fails", function()
        it("logs an ERROR line and stays inert instead of throwing every frame", function()
            Taca.EnginePorts.build = function()
                error("no ports")
            end
            assert.has_no.errors(function()
                listener:loadMap("map")
                listener:update(16)
                listener:draw()
                listener:mouseEvent(0.5, 0.5, true, false, 1)
            end)
            assert.equals(1, #printed)
            assert.truthy(printed[1]:find("[Taca] ERROR", 1, true))
            assert.truthy(printed[1]:find("no ports", 1, true))
        end)

        it("undoes the adapters that had started", function()
            local original = Taca.App.new
            Taca.App.new = function(ports, options)
                local app = original(ports, options)
                app.throws = "start"
                return app
            end
            listener:loadMap("map")
            assert.is_true(printed[1]:find("[Taca] ERROR", 1, true) ~= nil)
            assert.equals(0, count(apps[1].calls, "stop"))
            assert.equals(0, #FakeEngine.mission.pauseListeners)
            Shell.rebuild(nil)
            assert.equals(0, Shell.count("TACA_STOP", nil))
        end)

        it("tries again on the next load", function()
            local build = Taca.EnginePorts.build
            Taca.EnginePorts.build = function()
                error("no ports")
            end
            listener:loadMap("map")
            listener:deleteMap()
            Taca.EnginePorts.build = build
            listener:loadMap("map")
            assert.equals(1, #apps)
            assert.equals(1, count(apps[1].calls, "start"))
        end)
    end)

    describe("unload", function()
        it("stops the app, the adapters, the subscriptions and the hooks", function()
            local original = PlayerInputComponent.registerGlobalPlayerActionEvents
            listener:loadMap("map")
            assert.are_not.equal(original, PlayerInputComponent.registerGlobalPlayerActionEvents)
            apps[1].ports.game.registerConsole("tacaList", "", function() end)
            Shell.rebuild(nil)
            listener:deleteMap()
            assert.equals(1, count(apps[1].calls, "stop"))
            assert.equals(original, PlayerInputComponent.registerGlobalPlayerActionEvents)
            assert.same({}, Shell.consoleCommands)
            assert.equals(0, #FakeEngine.input.events)
            assert.equals(0, #FakeEngine.mission.pauseListeners)
            assert.equals(0, #FakeEngine.messages.subscribers)
        end)

        it("does nothing after unload until the next load", function()
            listener:loadMap("map")
            listener:deleteMap()
            listener:draw()
            listener:mouseEvent(0.5, 0.5, true, false, 1)
            assert.same({ "start", "stop" }, apps[1].calls)
        end)

        it("load, unload, load leaves one hook and one registration of each action", function()
            listener:loadMap("map")
            listener:deleteMap()
            listener:loadMap("map")
            assert.equals(2, #apps)
            Shell.rebuild(nil)
            for _, entry in ipairs(Taca.InputAdapter.ACTIONS) do
                assert.equals(1, Shell.count(entry.action, nil))
            end
            Shell.press("TACA_STOP")
            assert.same({}, apps[1].inputs)
            assert.same({ "stop" }, apps[2].inputs)
            assert.equals(1, #FakeEngine.mission.pauseListeners)
            listener:deleteMap()
            assert.equals(0, #FakeEngine.input.events)
        end)
    end)
end)
