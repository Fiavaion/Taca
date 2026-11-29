-- One line of feedback at the bottom left, never more than one thing at a time (in this
-- order): the step a running sequence is on, the outcome of the last command, then the smart
-- click hint. A failure is said in words with a mark; a plain success says nothing because
-- the game itself shows the effect.

local HintBar = {}
HintBar.__index = HintBar

local ViewKit = Taca.ViewKit

local RESULT_MS = 3000
local PADDING = 16
local ICON_GAP = 12

local FINISH_STRINGS = { ["work.start"] = "seq.done.start", ["work.stop"] = "seq.done.stop" }

function HintBar.new(services)
    local self = setmetatable({}, HintBar)
    self.services = services
    self.canvas = Taca.Draw.new(services.ports.render)
    self.result = nil
    self.resultAgeMs = 0
    self.lastState = nil
    self.listener = nil
    return self
end

-- `fn(line)` hears each outcome line as it appears, so that it can also be spoken.
function HintBar:onShow(fn)
    self.listener = fn
end

local function cursorOverlayOpen(services)
    local view = services.overlays:view()
    return view ~= nil and view.usesCursor == true
end

function HintBar:show(line)
    self.result = line
    self.resultAgeMs = 0
    if self.listener ~= nil then
        self.listener(line)
    end
end

-- Fed from registry:onResult.
function HintBar:onResult(result)
    if result.ok or result.reason == "too_soon" or result.source == "sequence" then
        return
    end
    -- The answer to a voice recording is told by the voice module itself (bridge/Voice.lua).
    if result.id == "voice.heard" then
        return
    end
    self:show({
        stringId = Taca.Reasons.stringId(result.reason),
        icon = Taca.Theme.STATE_MARKS.disabled,
    })
end

-- Fed from sequencer:onFinish. A sequence cut short by the player says nothing.
function HintBar:onSequenceFinish(info)
    if info.cancelled then
        self.result = nil
        return
    end
    if info.ok then
        local stringId = FINISH_STRINGS[info.id]
        if stringId ~= nil then
            self:show({ stringId = stringId, icon = Taca.Theme.STATE_MARKS.ok })
        end
        return
    end
    local step = info.failedLabel and Taca.Strings.label(info.failedLabel) or ""
    self:show({
        stringId = "seq.failed",
        args = { step = step },
        icon = Taca.Theme.STATE_MARKS.disabled,
    })
end

function HintBar:update(dtMs, state)
    self.lastState = state
    if self.result ~= nil then
        self.resultAgeMs = self.resultAgeMs + dtMs
        if self.resultAgeMs >= RESULT_MS then
            self.result = nil
        end
    end
end

-- What the bar says now: { stringId, args, icon } or nil. "Read this" speaks it.
function HintBar:current()
    local status = self.services.sequencer:status()
    if status ~= nil then
        return {
            stringId = "hud.sequence",
            args = {
                step = status.label and Taca.Strings.label(status.label) or "",
                index = status.index,
                count = status.count,
            },
        }
    end
    if self.result ~= nil then
        return self.result
    end
    if self.lastState ~= nil and self.services.settings:get("input.smartClick") then
        local pick = Taca.SmartHint.pick(self.lastState)
        if pick ~= nil then
            local def = self.services.registry:get(pick.command)
            return {
                stringId = "hud.hint",
                args = { action = Taca.Strings.label(pick.stringId, pick.textArgs) },
                icon = def ~= nil and def.icon or nil,
            }
        end
    end
    return nil
end

function HintBar:draw(state)
    if cursorOverlayOpen(self.services) then
        return
    end
    local line = self:current()
    if line == nil then
        return
    end

    local sizes = Taca.Theme.SIZES
    local canvas = self.canvas
    local render = canvas.render
    local text = Taca.Strings.label(line.stringId, line.args)
    local requested = self.services.settings:get("ui.scalePct") or 100
    -- The bar shares its scale and its room with the mode indicator (see ViewKit.bottomBar).
    local bar = ViewKit.bottomBar(canvas, requested, Taca.ModeIndicator.widestWidth)
    local scale = bar.scale
    local height = bar.height
    local shown = state or self.lastState
    local indicatorW = Taca.ModeIndicator.widestWidth(render, scale)
    if shown ~= nil then
        indicatorW = Taca.ModeIndicator.widthNow(self.services, render, shown, scale)
    end
    local room = ViewKit.hintRoom(canvas, bar, indicatorW)
    local textSize = sizes.label * scale
    local iconSize = height * 0.625
    local extras = 2 * PADDING * scale + (line.icon and iconSize + ICON_GAP * scale or 0)
    local width = math.min(extras + render.textWidth(textSize, text, false), room)
    local rect = Taca.Layout.rect(bar.hintX, bar.y, width, height)
    canvas:panel(rect)

    local x = rect.x + PADDING * scale
    if line.icon then
        canvas:icon(line.icon, x, rect.y + (height - iconSize) / 2, iconSize, "text")
        x = x + iconSize + ICON_GAP * scale
    end
    canvas:label(
        Taca.Layout.rect(x, rect.y, math.max(0, rect.x + width - PADDING * scale - x), height),
        text,
        textSize,
        "text",
        "left",
        false
    )
end

Taca.HintBar = HintBar
