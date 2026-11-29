-- "Listening" at the top centre of the screen for as long as a voice recording is open
-- (SPK-4). It is drawn over every screen, with an icon and a word on its own panel, so the
-- state is never shown by colour alone or hidden by an overlay (CTL-6, D12).

local ListenBadge = {}
ListenBadge.__index = ListenBadge

local MARGIN = 20

function ListenBadge.new(services)
    local self = setmetatable({}, ListenBadge)
    self.services = services
    self.canvas = Taca.Draw.new(services.ports.render)
    return self
end

function ListenBadge:draw()
    local services = self.services
    if not services.voice:isListening() then
        return
    end
    local sizes = Taca.Theme.SIZES
    local canvas = self.canvas
    local screenW = canvas:screen()
    local scale = canvas:fitScale(
        services.settings:get("ui.scalePct") or 100,
        sizes.toastW,
        sizes.toastH,
        MARGIN
    )
    local width = sizes.toastW * scale
    canvas:button(Taca.Layout.rect((screenW - width) / 2, MARGIN, width, sizes.toastH * scale), {
        icon = "voice_listen",
        text = Taca.Strings.label("voice.listening"),
        sizePx = sizes.label * scale,
        accent = true,
    })
end

Taca.ListenBadge = ListenBadge
