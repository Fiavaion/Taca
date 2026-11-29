-- The two-option picker (SPK-5): when the companion was not sure what was said, the one or
-- two commands it thinks likely are offered as large buttons. One click runs a command and
-- closes the screen; Close, or the second mouse button, runs nothing.

local VoiceChoice = {}
VoiceChoice.__index = VoiceChoice
VoiceChoice.usesCursor = true

local ViewKit = Taca.ViewKit

-- Layout at 100%, in reference pixels.
local BUTTON_W = 760
local BUTTON_H = 240
local GAP = 40

function VoiceChoice.new(services)
    local self = setmetatable({}, VoiceChoice)
    self.services = services
    self.painter = Taca.Draw.new(services.ports.render)
    self.options = {}
    self.hoverKey = nil
    ViewKit.reset(self)
    return self
end

function VoiceChoice:onOpen(params)
    self.options = params.options or {}
    self.hoverKey = nil
    ViewKit.reset(self)
end

-- The screen closes first, so a command that opens another screen finds none in its way.
function VoiceChoice:pick(id)
    self.services.overlays:close()
    self.services.voice:choose(id)
    ViewKit.reset(self)
end

function VoiceChoice:draw()
    local painter = self.painter
    local frame = ViewKit.frame(
        painter,
        self.services.settings:get("ui.scalePct") or 100,
        ViewKit.BODY_TOP + BUTTON_H
    )
    local s, sx = frame.s, frame.sx
    ViewKit.reset(self)
    local top = ViewKit.header(self, painter, frame, "voice.choose") + ViewKit.HEADER_GAP * s

    local count = #self.options
    local width = BUTTON_W * sx
    local gap = GAP * sx
    local height = BUTTON_H * s
    local x = frame.x + (frame.w - (count * width + (count - 1) * gap)) / 2
    local y = top + (frame.bottom - top - height) / 2
    for index, id in ipairs(self.options) do
        local def = self.services.registry:get(id)
        local rect = { x = x + (index - 1) * (width + gap), y = y, w = width, h = height }
        ViewKit.button(self, painter, rect, "o:" .. id, def.string, function()
            self:pick(id)
        end, { icon = def.icon, accent = true })
    end
end

VoiceChoice.pointer = ViewKit.pointer
VoiceChoice.click = ViewKit.click
VoiceChoice.describeAt = ViewKit.describeAt

Taca.VoiceChoice = VoiceChoice
