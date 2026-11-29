-- What Taca says aloud (SPK-1..3). The mod chooses every line and sends it over the bridge
-- as a `say` event; the companion only speaks it. Spoken: each notice as it appears, what a
-- command did or why it could not, each step of a work sequence, the Farm Board's counts
-- when it opens, and whatever "Read this" points at. Nothing is said while the player's
-- speech setting is off or no companion is running.

local Speech = {}
Speech.__index = Speech

-- Commands that only open, close or turn a screen, or pass the click on to another command:
-- their name would talk over what comes next.
local QUIET = {
    ["game.wheel"] = true,
    ["wheel.more"] = true,
    ["overlay.close"] = true,
    ["game.settings"] = true,
    ["smart.click"] = true,
}

-- Commands that did not come from the player are not confirmed aloud.
local OWN_SOURCES = { sequence = true, code = true }

function Speech.new(services)
    local self = setmetatable({}, Speech)
    self.services = services
    self.last = nil
    self.stepKey = nil
    self.x = 0
    self.y = 0
    return self
end

function Speech:enabled()
    local services = self.services
    return services.settings:get("speech.enabled") == true and services.bridge:isPresent()
end

-- Cursor position in reference pixels, for "Read this".
function Speech:pointer(x, y)
    self.x = x
    self.y = y
end

local function send(self, kind, line, urgent)
    return self.services.bridge:emit({
        event = "say",
        kind = kind,
        text = line.text,
        speak = line.speak,
        urgent = urgent == true,
    })
end

-- Says the string `stringId` filled with `args`. Returns true when it was sent.
function Speech:say(kind, stringId, args, urgent)
    if not self:enabled() then
        return false
    end
    local line = {
        text = Taca.Strings.label(stringId, args),
        speak = Taca.Strings.speak(stringId, args),
    }
    self.last = line
    return send(self, kind, line, urgent)
end

-- SPK-3: the last line again. Done here so the companion needs no history.
function Speech:again()
    if not self:enabled() then
        return false, "disabled"
    end
    if self.last == nil then
        return false, "nothing_said"
    end
    send(self, "again", self.last, false)
    return true
end

-- SPK-2: the Taca element under the pointer; with none there, the hint line; with no hint,
-- the mouse mode.
function Speech:read()
    if not self:enabled() then
        return false, "disabled"
    end
    local services = self.services
    local what = services.overlays:describeAt(self.x, self.y)
        or services.hint()
        or services.modes:describe()
    self:say("read", what.stringId, what.args)
    return true
end

-- Fed from registry:onResult. A refusal is spoken through the hint bar's line instead, so
-- the words heard are the words shown.
function Speech:onResult(result)
    if not result.ok or OWN_SOURCES[result.source] then
        return
    end
    local services = self.services
    local def = services.registry:get(result.id)
    if def == nil or def.repeatable or def.group == "speech" or QUIET[result.id] then
        return
    end
    if result.id == "game.board" then
        if services.overlays:current() == "board" then
            self:say("board", "speech.board", services.boardCounts())
        end
        return
    end
    self:say("result", def.string)
end

-- Each new step of a running work sequence, once.
function Speech:update()
    local services = self.services
    local status = services.sequencer:status()
    local key = status ~= nil and (status.id .. ":" .. status.index) or nil
    if key ~= nil and key ~= self.stepKey then
        local line = services.hint()
        self:say("step", line.stringId, line.args)
    end
    self.stepKey = key
end

Taca.Speech = Speech
