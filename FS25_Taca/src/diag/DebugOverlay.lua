-- DIA-4: a small panel, toggled from the console, showing what the control loop sees: mode,
-- raw mouse movement, steering axis, speed setpoint and how the bridge is connected. Off
-- unless asked for.

local DebugOverlay = {}
DebugOverlay.__index = DebugOverlay

local MARGIN = 20
local WIDTH = 1200

function DebugOverlay.new(services)
    local self = setmetatable({}, DebugOverlay)
    self.services = services
    self.draw2d = Taca.Draw.new(services.ports.render)
    self.enabled = false
    return self
end

function DebugOverlay:toggle()
    self.enabled = not self.enabled
    return self.enabled
end

-- The line is built from the string table like every other text (rule 12).
function DebugOverlay:line(state)
    local services = self.services
    local dx, dy = services.ports.input.mouseDelta()
    return Taca.Strings.label("diag.state", {
        mode = state.mode,
        overlay = state.overlay or "-",
        dx = string.format("%.4f", dx),
        dy = string.format("%.4f", dy),
        steer = string.format("%.2f", services.steering:axis()),
        speed = string.format("%d", services.speed:signedKph()),
        bridge = services.bridge:status(),
    })
end

function DebugOverlay:draw(state)
    if not self.enabled then
        return
    end
    local sizes = Taca.Theme.SIZES
    local rect = { x = MARGIN, y = MARGIN, w = WIDTH, h = sizes.small + 2 * sizes.padding }
    self.draw2d:panel(rect)
    self.draw2d:label(Taca.Layout.inset(rect, sizes.padding), self:line(state), sizes.small, "text")
end

Taca.DebugOverlay = DebugOverlay
