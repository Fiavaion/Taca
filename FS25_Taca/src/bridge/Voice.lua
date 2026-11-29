-- Voice commands, the mod's part (SPK-4, SPK-5; docs/PROTOCOL.md §6). The companion program
-- records and recognises. The mod starts and ends listening, runs what was heard through the
-- command registry like any click, and shows the two-option picker when the companion was not
-- sure. Nothing here can run a command the registry would refuse.

local Voice = {}
Voice.__index = Voice

-- PROTOCOL.md §6: with no answer after this long, listening ends by itself.
Voice.TIMEOUT_MS = 12000

function Voice.new(services)
    local self = setmetatable({}, Voice)
    self.services = services
    self.listening = false
    self.deadlineMs = nil
    return self
end

function Voice:enabled()
    local services = self.services
    return services.settings:get("voice.enabled") == true and services.bridge:isPresent()
end

function Voice:isListening()
    return self.listening
end

local function finish(self)
    self.listening = false
    self.deadlineMs = nil
end

-- A line on the hint bar, which is also spoken.
local function tell(self, stringId)
    self.services.showLine({ stringId = stringId, icon = "voice_listen" })
end

-- Tells the companion which command the last recording was, once that is certain: a
-- confident match that ran, or an option the player clicked. It labels a kept clip (SPK-6).
local function confirm(self, id)
    self.services.bridge:emit({ event = "confirmed", command = id })
end

-- Only a command with phrases can be spoken, whatever an answer names: never one that needs
-- an argument, and never the voice commands themselves.
local function speakable(id)
    return type(id) == "string" and #Taca.Phrases.of(id) > 0
end

-- `voice.listen`: one press starts listening, another cancels it. Never a hold (D4).
function Voice:toggle(nowMs)
    if not self:enabled() then
        return false, "disabled"
    end
    local services = self.services
    if self.listening then
        finish(self)
        services.bridge:emit({ event = "listen", on = false })
        return true
    end
    self.listening = true
    self.deadlineMs = nowMs + Voice.TIMEOUT_MS
    services.bridge:emit({ event = "listen", on = true })
    services.ports.sound.play("listen")
    return true
end

-- The commands of a "choose" answer that could run now, in the order given, each once.
local function options(self, args, state)
    local list = {}
    for _, id in ipairs({ args.first, args.second }) do
        if speakable(id) and id ~= list[1] and self.services.registry:canRun(id, state) then
            list[#list + 1] = id
        end
    end
    return list
end

-- `voice.heard`: the companion's answer to one recording. An answer that comes when nobody
-- is listening any more (too late, or after a cancel) is refused and runs nothing. The hint
-- bar does not show this command's own result: what the player is told is the result of the
-- command it names, or one of the lines below.
function Voice:heard(args, state)
    if not self.listening then
        return false, "timeout"
    end
    finish(self)
    local status = args.status
    Taca.Log.debug("voice: %s, heard '%s'", tostring(status), tostring(args.heard))

    local services = self.services
    if status == "run" and speakable(args.first) then
        -- The command reports its own result, in words, like one from a click.
        if services.dispatch(args.first, {}, "voice").ok then
            confirm(self, args.first)
        end
    elseif status == "choose" then
        local list = options(self, args, state)
        if #list == 0 then
            tell(self, "voice.none")
        else
            -- SPK-5: a low-confidence match is never run, only offered.
            services.overlays:open("choice", { options = list }, state)
        end
    elseif status == "none" then
        tell(self, "voice.none")
    else
        -- the companion reported trouble, or sent an answer that makes no sense
        tell(self, "voice.unavailable")
        if status ~= "error" then
            return false, "failed"
        end
    end
    return true
end

-- The player picked one of the options: the click is what makes the match certain.
function Voice:choose(id)
    confirm(self, id)
    self.services.dispatch(id, {}, "voice")
end

-- Ends a recording that got no answer, whose companion went away, or whose setting was
-- switched off meanwhile. Only the last is silent: the player did that themselves.
function Voice:update(nowMs)
    if not self.listening then
        return
    end
    if nowMs >= self.deadlineMs or not self.services.bridge:isPresent() then
        finish(self)
        tell(self, "voice.unavailable")
    elseif not self:enabled() then
        self:stop()
    end
end

-- Ends listening without a line and tells the companion to drop the recording.
function Voice:stop()
    if self.listening then
        finish(self)
        self.services.bridge:emit({ event = "listen", on = false })
    end
end

Taca.Voice = Voice
