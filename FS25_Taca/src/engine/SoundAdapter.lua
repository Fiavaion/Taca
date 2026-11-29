-- The sound port: attention events play one of the game's own GUI sound cues, so Taca ships
-- no sound file (shell-ui.md: "GuiSoundPlayer cues").

local SoundAdapter = {}

-- Taca cue id -> name in GuiSoundPlayer.SOUND_SAMPLES. `notice` is Toasts' ordinary cue and
-- `urgent` its attention cue (Toasts.lua); `listen` marks the start of a voice recording.
SoundAdapter.CUES = {
    notice = "NOTIFICATION",
    urgent = "ERROR",
    listen = "CLICK",
}

function SoundAdapter.new(engine)
    local reported = {}

    local function reportOnce(tag, fmt, ...)
        if not reported[tag] then
            reported[tag] = true
            Taca.Log.warn(fmt, ...)
        end
    end

    local sound = {}

    -- shell-ui.md: GuiSoundPlayer cues. The sample name is resolved at call time through
    -- GuiSoundPlayer.SOUND_SAMPLES[name] (the lookup ButtonElement uses), then played with
    -- g_gui.guiSoundPlayer:playSample(name).
    function sound.play(cueId)
        local name = SoundAdapter.CUES[cueId]
        if name == nil then
            reportOnce("cue." .. tostring(cueId), "sound: unknown cue '%s'", tostring(cueId))
            return false, "not_found"
        end
        local samples = type(GuiSoundPlayer) == "table" and GuiSoundPlayer.SOUND_SAMPLES or nil
        local sample = type(samples) == "table" and samples[name] or nil
        if sample == nil or type(g_gui) ~= "table" then
            reportOnce("sample." .. name, "sound: game sample %s is not available", name)
            return false, "not_supported"
        end
        local ok, reason = engine:call(g_gui.guiSoundPlayer, "playSample", sample)
        if not ok then
            return false, reason
        end
        return true
    end

    return { sound = sound }
end

Taca.SoundAdapter = SoundAdapter
