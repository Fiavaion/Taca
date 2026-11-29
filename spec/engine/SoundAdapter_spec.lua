local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Shellio = require("spec.support.engine.shellio")

describe("SoundAdapter", function()
    local rec, sound

    before_each(function()
        Load.groups({ "core", "engine" })
        FakeEngine.install()
        rec = Shellio.install(FakeEngine)
        sound = Taca.SoundAdapter.new(Taca.Engine.new()).sound
    end)

    after_each(FakeEngine.uninstall)

    it("plays Taca's two cues as the game's own GUI samples", function()
        assert.same({ true }, { sound.play("notice") })
        assert.same({ true }, { sound.play("urgent") })
        assert.same({ "notification", "error" }, rec.played)
    end)

    it("covers every cue id the toasts can raise", function()
        local toasts = Taca.Toasts.new()
        toasts:push({ key = "a", urgent = true, stringId = "ui.close" }, 0)
        toasts:push({ key = "b", stringId = "ui.close" }, 0)
        toasts:update(0)
        assert.equals(2, #toasts:visible())
        for _, toast in ipairs(toasts:visible()) do
            assert.is_true(sound.play(toast.cue), toast.cue)
        end
    end)

    it("reports an unknown cue as not found and logs it once", function()
        local lines = Load.captureLog("warn")
        assert.same({ false, "not_found" }, { sound.play("chime") })
        assert.same({ false, "not_found" }, { sound.play("chime") })
        assert.equals(1, #lines)
        assert.truthy(lines[1]:find("chime", 1, true))
        assert.equals(0, #rec.played)
    end)

    it("degrades when the game has no such sample, or no sound player", function()
        local lines = Load.captureLog("warn")
        GuiSoundPlayer.SOUND_SAMPLES.ERROR = nil
        assert.same({ false, "not_supported" }, { sound.play("urgent") })
        assert.same({ false, "not_supported" }, { sound.play("urgent") })
        assert.equals(1, #lines)
        g_gui.guiSoundPlayer = nil
        assert.same({ false, "not_supported" }, { sound.play("notice") })
        FakeEngine.define("g_gui", nil)
        assert.same({ false, "not_supported" }, { sound.play("notice") })
        FakeEngine.define("GuiSoundPlayer", nil)
        assert.same({ false, "not_supported" }, { sound.play("notice") })
    end)

    it("reports a throwing player as an engine error", function()
        Load.captureLog("error")
        g_gui.guiSoundPlayer.playSample = function()
            error("boom")
        end
        assert.same({ false, "engine_error" }, { sound.play("notice") })
    end)
end)
