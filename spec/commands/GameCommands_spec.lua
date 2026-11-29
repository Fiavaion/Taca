local Helper = require("spec.commands.helper")

describe("GameCommands", function()
    local h, world

    before_each(function()
        h = Helper.new()
        world = h.world
    end)

    local function expectFail(reason, result)
        assert.is_false(result.ok)
        assert.equals(reason, result.reason)
    end

    for _, case in ipairs({
        { id = "game.wheel", overlay = "wheel" },
        { id = "game.board", overlay = "board" },
        { id = "game.settings", overlay = "settings" },
    }) do
        describe(case.id, function()
            it("opens and closes its overlay, on foot and in a vehicle", function()
                assert.is_true(h.run(case.id).ok)
                assert.equals(case.overlay, h.services.overlays:current())
                assert.equals(case.overlay, h.services.state().overlay)
                assert.is_true(h.run(case.id).ok)
                assert.is_nil(h.services.overlays:current())
                h.tractor()
                assert.is_true(h.run(case.id).ok)
                assert.equals(case.overlay, h.services.overlays:current())
            end)

            it("hands the overlay the state it was opened in", function()
                h.run(case.id)
                local call = h.services.overlays.calls[1]
                assert.equals("toggle", call[1])
                assert.equals(case.overlay, call[2])
                assert.same({}, call[3])
                assert.equals("foot", call[4].context)
            end)
        end)
    end

    describe("overlay.close", function()
        it("closes whichever overlay is open", function()
            h.run("game.board")
            assert.is_true(h.run("overlay.close").ok)
            assert.is_nil(h.services.overlays:current())
            assert.is_nil(h.services.modes:overlay())
        end)

        it("says already when none is open", function()
            expectFail("already", h.run("overlay.close"))
        end)
    end)

    describe("wheel.more (ACT-5)", function()
        it("switches the open wheel to its other ring", function()
            local turned = 0
            h.services.overlays.views.wheel = {
                nextRing = function()
                    turned = turned + 1
                end,
            }
            h.run("game.wheel")
            assert.is_true(h.run("wheel.more").ok)
            assert.equals(1, turned)
        end)

        it("is not supported while the wheel is closed", function()
            expectFail("not_supported", h.run("wheel.more"))
            h.run("game.board")
            expectFail("not_supported", h.run("wheel.more"))
        end)

        it("is not supported when the wheel view has no second ring", function()
            h.services.overlays.views.wheel = {}
            h.run("game.wheel")
            expectFail("not_supported", h.run("wheel.more"))
        end)
    end)

    describe("game.pause", function()
        it("toggles pause, read back", function()
            assert.is_true(h.run("game.pause").ok)
            assert.is_true(world.paused)
            assert.is_true(h.run("game.pause").ok)
            assert.is_false(world.paused)
        end)

        it("forces a state and says already when it holds", function()
            expectFail("already", h.run("game.pause", { on = false }))
            assert.is_true(h.run("game.pause", { on = true }).ok)
            expectFail("already", h.run("game.pause", { on = true }))
        end)

        it("fails when the game did not pause (CMD-4)", function()
            h.ignore("game", "setPaused")
            expectFail("failed", h.run("game.pause"))
        end)

        it("passes on the port's reason", function()
            h.ports.game.setPaused = function()
                return false, "busy"
            end
            expectFail("busy", h.run("game.pause"))
        end)
    end)

    describe("game.time.faster and .slower", function()
        it("step the time scale", function()
            assert.is_true(h.run("game.time.faster").ok)
            assert.equals(2, world.timeScale)
            assert.is_true(h.run("game.time.slower").ok)
            assert.equals(1, world.timeScale)
        end)

        it("say already at a limit", function()
            expectFail("already", h.run("game.time.slower"))
            world.timeScale = 120
            expectFail("already", h.run("game.time.faster"))
        end)

        it("pass on the port's reason", function()
            h.ports.game.stepTimeScale = function()
                return false, "paused"
            end
            expectFail("paused", h.run("game.time.faster"))
        end)
    end)

    describe("game.save", function()
        it("says not_supported while the game gives Taca no way to save", function()
            expectFail("not_supported", h.run("game.save"))
            assert.equals(0, #world:callNames("game.save"))
        end)

        it("saves the game once it can", function()
            world.supports.save = true
            assert.is_true(h.run("game.save").ok)
            assert.equals(1, world.saves)
        end)

        it("says busy when the game is already saving", function()
            world.supports.save = true
            world.blocked.save = true
            expectFail("busy", h.run("game.save"))
            assert.equals(0, world.saves)
        end)
    end)

    describe("speech commands (SPK-2, SPK-3)", function()
        local IDS = { "speech.again", "speech.read" }
        local METHODS = { "again", "read" }

        it("are turned off while speech is off", function()
            for _, id in ipairs(IDS) do
                expectFail("disabled", h.run(id))
                local ok, reason = h.reg:canRun(id, h.services.state())
                assert.is_false(ok)
                assert.equals("disabled", reason)
            end
        end)

        it("call the speech service while it is on", function()
            local heard = {}
            local speech = h.services.speech
            speech.on = true
            for _, method in ipairs(METHODS) do
                speech[method] = function(self)
                    assert.equals(speech, self)
                    heard[#heard + 1] = method
                    return true
                end
            end
            for _, id in ipairs(IDS) do
                assert.is_true(h.run(id).ok)
            end
            assert.same(METHODS, heard)
        end)

        it("pass on the speech service's reason", function()
            h.services.speech.on = true
            h.services.speech.again = function()
                return false, "nothing_said"
            end
            expectFail("nothing_said", h.run("speech.again"))
        end)
    end)

    describe("voice commands (SPK-4)", function()
        it("are turned off while voice is off, whatever the speech setting", function()
            h.services.speech.on = true
            expectFail("disabled", h.run("voice.listen"))
            expectFail("disabled", h.run("voice.heard", { status = "none" }))
        end)

        it("Listen toggles the listener with the time of the press", function()
            local voice = h.services.voice
            voice.on = true
            local at
            voice.toggle = function(self, nowMs)
                assert.equals(voice, self)
                at = nowMs
                return true
            end
            h.world.nowMs = 4200
            assert.is_true(h.run("voice.listen").ok)
            assert.equals(4200, at)
        end)

        it(
            "the answer is handed to the listener with its arguments, and its reason passed on",
            function()
                local voice = h.services.voice
                voice.on = true
                local got
                voice.heard = function(_, args, state)
                    got = { args = args, context = state.context }
                    return false, "timeout"
                end
                expectFail(
                    "timeout",
                    h.run("voice.heard", { status = "run", first = "game.pause" })
                )
                assert.same({ status = "run", first = "game.pause" }, got.args)
                assert.equals("foot", got.context)
            end
        )
    end)
end)
