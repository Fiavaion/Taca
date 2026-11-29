local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Shell = require("spec.support.engine.shell")

describe("GameAdapter", function()
    local engine, fake, clock, game, lifecycle

    before_each(function()
        Load.groups({ "core", "engine" })
        fake = FakeEngine.install()
        Shell.install()
        engine = Taca.Engine.new()
        local groups
        groups, lifecycle = Taca.GameAdapter.new(engine)
        clock, game = groups.clock, groups.game
    end)

    after_each(FakeEngine.uninstall)

    describe("clock", function()
        it("counts real milliseconds from the first reading, also while paused", function()
            assert.equals(0, clock.nowMs())
            Shell.timeSec = 101.5
            assert.equals(1500, clock.nowMs())
            lifecycle.start()
            fake.mission:setManualPause(true)
            Shell.timeSec = 103
            assert.equals(3000, clock.nowMs())
        end)

        it("never runs backwards", function()
            clock.nowMs()
            Shell.timeSec = 105
            assert.equals(5000, clock.nowMs())
            Shell.timeSec = 104
            assert.equals(5000, clock.nowMs())
        end)

        it("falls back to summed frame times without the real-time clock", function()
            _G.getTimeSec = nil
            lifecycle.update(16)
            lifecycle.update(17)
            assert.equals(33, clock.nowMs())
        end)
    end)

    describe("pause", function()
        it("follows the game's pause listener", function()
            lifecycle.start()
            assert.is_false(game.isPaused())
            assert.same({ true }, { game.setPaused(true) })
            assert.is_true(game.isPaused())
            assert.same({ false, "already" }, { game.setPaused(true) })
            assert.same({ true }, { game.setPaused(false) })
            assert.is_false(game.isPaused())
        end)

        it("says not supported when the game has no manual pause", function()
            fake.mission.setManualPause = nil
            assert.same({ false, "not_supported" }, { game.setPaused(true) })
        end)

        it("removes its pause listener on stop", function()
            lifecycle.start()
            assert.equals(1, #fake.mission.pauseListeners)
            lifecycle.stop()
            assert.equals(0, #fake.mission.pauseListeners)
        end)
    end)

    describe("time scale", function()
        it("steps through the game's scales and stops at both ends", function()
            assert.equals(1, game.timeScale())
            assert.same({ false, "already" }, { game.stepTimeScale(-1) })
            assert.same({ true }, { game.stepTimeScale(1) })
            assert.equals(2, game.timeScale())
            fake.mission.missionInfo.timeScale = 120
            assert.same({ false, "already" }, { game.stepTimeScale(1) })
            assert.same({ true }, { game.stepTimeScale(-1) })
            assert.equals(60, game.timeScale())
        end)

        it("snaps a scale another mod set to the nearest step", function()
            fake.mission.missionInfo.timeScale = 14
            assert.same({ true }, { game.stepTimeScale(1) })
            assert.equals(30, game.timeScale())
        end)

        it("says not supported without a readable scale or a setter", function()
            fake.mission.missionInfo.timeScale = nil
            assert.is_nil(game.timeScale())
            assert.same({ false, "not_supported" }, { game.stepTimeScale(1) })
            fake.mission.missionInfo.timeScale = 1
            fake.mission.setTimeScale = nil
            assert.same({ false, "not_supported" }, { game.stepTimeScale(1) })
        end)
    end)

    it("cannot save until the game's save call is known", function()
        assert.is_false(game.canSave())
        assert.same({ false, "not_supported" }, { game.save() })
    end)

    it("gives the monotonic day and the minute of the day", function()
        assert.same({ 12, 390 }, { game.day() })
        fake.mission.environment = nil
        assert.same({ nil, nil }, { game.day() })
    end)

    it("lists the loaded mods by name, sorted", function()
        assert.same({ "FS25_AutoDrive", "FS25_Taca" }, game.loadedMods())
        _G.g_modIsLoaded = nil
        assert.same({}, game.loadedMods())
    end)

    it("tells menu, vehicle and foot apart", function()
        assert.equals("foot", game.context())
        FakeEngine.enter(FakeEngine.vehicle({ id = "abc" }))
        assert.equals("vehicle", game.context())
        Shell.guiVisible = true
        assert.equals("menu", game.context())
    end)

    it("reports the hooks and actions actually registered", function()
        Taca.MOD_VERSION = "0.1.0.0"
        local inputGroups, inputLifecycle = Taca.InputAdapter.new(engine)
        assert.truthy(inputGroups.input)
        inputLifecycle.start()
        Shell.rebuild(nil)
        local info = game.info()
        assert.equals("0.1.0.0", info.modVersion)
        assert.is_nil(info.gameVersion)
        assert.same({ "PlayerInputComponent.registerGlobalPlayerActionEvents" }, info.hooks)
        assert.equals(10, #info.actions)
        assert.same({}, info.specializations)
        info.actions[1] = "changed"
        assert.are_not.equal("changed", engine.registered.actions[1])
    end)

    describe("console commands", function()
        it("registers a command that gets its arguments as one text and answers in text", function()
            local seen
            assert.same({ true }, {
                game.registerConsole("tacaRun", "Run a command", function(argsText)
                    seen = argsText
                    return "ran"
                end),
            })
            local entry = Shell.consoleCommands.tacaRun
            assert.equals("Run a command", entry.description)
            local answer = entry.target[entry.methodName](entry.target, "vehicle.stop", "on=true")
            assert.equals("vehicle.stop on=true", seen)
            assert.equals("ran", answer)
            entry.target[entry.methodName](entry.target)
            assert.equals("", seen)
        end)

        it("refuses a second command of the same name", function()
            game.registerConsole("tacaList", "", function() end)
            assert.same(
                { false, "already" },
                { game.registerConsole("tacaList", "", function() end) }
            )
        end)

        it("contains a command that throws", function()
            Load.captureLog("warn")
            game.registerConsole("tacaBoom", "", function()
                error("bang")
            end)
            local entry = Shell.consoleCommands.tacaBoom
            assert.is_nil(entry.target[entry.methodName](entry.target))
        end)

        it("removes every command on stop", function()
            game.registerConsole("tacaList", "", function() end)
            game.registerConsole("tacaDump", "", function() end)
            lifecycle.stop()
            assert.same({}, Shell.consoleCommands)
            assert.same({ true }, { game.registerConsole("tacaList", "", function() end) })
        end)

        it("says not supported without the console", function()
            _G.addConsoleCommand = nil
            assert.same(
                { false, "not_supported" },
                { game.registerConsole("tacaList", "", function() end) }
            )
        end)
    end)

    it("writes a log line through the game's print", function()
        local saved = _G.print
        local lines = {}
        _G.print = function(line)
            lines[#lines + 1] = line
        end
        game.log("[Taca] INFO hello")
        _G.print = saved
        assert.same({ "[Taca] INFO hello" }, lines)
    end)
end)
