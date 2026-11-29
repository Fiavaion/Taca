-- Shows the current notices stacked at the top right (BRD-8): icon, short text, and the
-- urgent mark for urgent ones. A cursor overlay hides routine notices but never an urgent
-- one, because a stopped worker matters even while the player is tagging vehicles: it is
-- drawn on top of the overlay, to the left of the overlay's Close button so that Close stays
-- in view.

local ToastView = {}
ToastView.__index = ToastView

local MARGIN = 16
local GAP = 16

function ToastView.new(services)
    local self = setmetatable({}, ToastView)
    self.services = services
    self.canvas = Taca.Draw.new(services.ports.render)
    self.drawn = {}
    return self
end

-- Call once: plays each notice's sound cue as it first appears, when the setting allows it.
function ToastView.attach(services)
    services.toasts:onShow(function(toast)
        if services.settings:get("toast.sound") then
            services.ports.sound.play(toast.cue)
        end
    end)
end

local function cursorOverlayOpen(services)
    local view = services.overlays:view()
    return view ~= nil and view.usesCursor == true
end

function ToastView:shown()
    local all = self.services.toasts:visible()
    if not cursorOverlayOpen(self.services) then
        return all
    end
    local urgent = {}
    for index = 1, #all do
        if all[index].urgent then
            urgent[#urgent + 1] = all[index]
        end
    end
    return urgent
end

-- Where the stack starts: its right edge and its top. Under a cursor overlay that is just
-- left of the overlay's Close button, level with it.
local function corner(services, screenW, scale)
    local view = services.overlays:view()
    local close = view ~= nil and view.usesCursor and view.closeRect or nil
    if close then
        return close.x - GAP * scale, close.y
    end
    return screenW - MARGIN, MARGIN
end

function ToastView:draw()
    self.drawn = {}
    local list = self:shown()
    if #list == 0 then
        return
    end

    local sizes = Taca.Theme.SIZES
    local canvas = self.canvas
    local screenW = canvas:screen()
    local requested = self.services.settings:get("ui.scalePct") or 100
    local neededH = #list * sizes.toastH + (#list - 1) * GAP
    local scale = canvas:fitScale(requested, sizes.toastW, neededH, MARGIN)
    local right, top = corner(self.services, screenW, scale)

    for index = 1, #list do
        local toast = list[index]
        local rect = Taca.Layout.rect(
            right - sizes.toastW * scale,
            top + (index - 1) * (sizes.toastH + GAP) * scale,
            sizes.toastW * scale,
            sizes.toastH * scale
        )
        canvas:button(rect, {
            icon = toast.icon,
            text = Taca.Strings.label(toast.stringId, toast.args),
            sizePx = sizes.label * scale,
            urgent = toast.urgent,
        })
        self.drawn[index] = rect
    end
end

function ToastView:rects()
    return self.drawn
end

Taca.ToastView = ToastView
