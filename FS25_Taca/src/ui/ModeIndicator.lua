-- Always shows what the mouse is doing (CTL-6): an icon and a word on a backing panel, fixed
-- at the bottom centre, with the speed setpoint, pace or worker state beside it. It stays
-- visible under the Action Wheel and steps aside for the cursor overlays, which cover it.

local ModeIndicator = {}
ModeIndicator.__index = ModeIndicator

local ViewKit = Taca.ViewKit

local PADDING = 16
local GAP = 24
local ICON_GAP = 12

function ModeIndicator.new(services)
    local self = setmetatable({}, ModeIndicator)
    self.services = services
    self.canvas = Taca.Draw.new(services.ports.render)
    self.lastRect = nil
    return self
end

local function cursorOverlayOpen(services)
    local view = services.overlays:view()
    return view ~= nil and view.usesCursor == true
end

local function speedText(speed)
    local kph, direction = speed:target()
    local shown = math.floor(kph + 0.5)
    if shown <= 0 or direction == 0 then
        return Taca.Strings.label("speed.stopped")
    end
    if direction < 0 then
        return Taca.Strings.label("speed.reverse", { kph = shown })
    end
    return Taca.Strings.label("speed.forward", { kph = shown })
end

-- The words beside the mode: what the vehicle or the player is doing right now.
local function statusTexts(services, state)
    local label = Taca.Strings.label
    local texts = {}
    local vehicle = state.vehicle
    if vehicle == nil then
        texts[1] = label("pace." .. services.pace:name())
        return texts
    end
    if vehicle.workerActive then
        texts[#texts + 1] = label("hud.worker")
    else
        texts[#texts + 1] = speedText(services.speed)
    end
    if vehicle.assistActive then
        texts[#texts + 1] = label("hud.assist")
    end
    return texts
end

-- Width of the whole panel with every size multiplied by `scale`. The mode word is bold.
local function panelWidth(render, modeText, statuses, scale)
    local sizes = Taca.Theme.SIZES
    local textSize = sizes.label * scale
    local width = 2 * PADDING * scale
    width = width + sizes.indicatorH * scale * 0.625 + ICON_GAP * scale
    width = width + render.textWidth(textSize, modeText, true)
    for index = 1, #statuses do
        width = width + GAP * scale + render.textWidth(textSize, statuses[index], false)
    end
    return width
end

local function widest(render, scale, texts, bold)
    local most = nil
    local mostW = -1
    for index = 1, #texts do
        local width = render.textWidth(Taca.Theme.SIZES.label * scale, texts[index], bold)
        if width > mostW then
            most, mostW = texts[index], width
        end
    end
    return most
end

-- The widest the panel can get at `scale`: the longest mode word, the longest status and the
-- auto steer words. The hint bar keeps clear of this much, so the two never meet (CFG-3).
function ModeIndicator.widestWidth(render, scale)
    local label = Taca.Strings.label
    local modes = {}
    for _, id in ipairs({ "mode.drive", "mode.look", "mode.tool", "mode.walk" }) do
        modes[#modes + 1] = label(id)
    end
    local statuses = { label("hud.worker"), label("speed.stopped") }
    statuses[#statuses + 1] = label("speed.forward", { kph = 100 })
    statuses[#statuses + 1] = label("speed.reverse", { kph = 100 })
    for _, id in ipairs({ "pace.back", "pace.stop", "pace.walk", "pace.run" }) do
        statuses[#statuses + 1] = label(id)
    end
    return panelWidth(render, widest(render, scale, modes, true), {
        widest(render, scale, statuses, false),
        label("hud.assist"),
    }, scale)
end

-- The panel's width now, for the hint bar to keep clear of.
function ModeIndicator.widthNow(services, render, state, scale)
    local modeText = Taca.Strings.label(services.modes:describe().stringId)
    return panelWidth(render, modeText, statusTexts(services, state), scale)
end

function ModeIndicator:draw(state)
    self.lastRect = nil
    if cursorOverlayOpen(self.services) then
        return
    end

    local sizes = Taca.Theme.SIZES
    local canvas = self.canvas
    local render = canvas.render
    local describe = self.services.modes:describe()
    local modeText = Taca.Strings.label(describe.stringId)
    local statuses = statusTexts(self.services, state)

    local screenW, screenH = canvas:screen()
    local requested = self.services.settings:get("ui.scalePct") or 100
    local bar = ViewKit.bottomBar(canvas, requested, ModeIndicator.widestWidth)
    local scale = bar.scale
    local width = panelWidth(render, modeText, statuses, scale)
    local rect = Taca.Layout.clampInto(
        Taca.Layout.rect((screenW - width) / 2, bar.y, width, bar.height),
        screenW,
        screenH
    )
    self.lastRect = rect
    canvas:panel(rect)

    local textSize = sizes.label * scale
    local iconSize = bar.height * 0.625
    local x = rect.x + PADDING * scale
    canvas:icon(describe.icon, x, rect.y + (bar.height - iconSize) / 2, iconSize, "text")
    x = x + iconSize + ICON_GAP * scale

    local words = { modeText }
    for index = 1, #statuses do
        words[#words + 1] = statuses[index]
    end
    for index = 1, #words do
        local bold = index == 1
        local wordW = render.textWidth(textSize, words[index], bold)
        canvas:label(
            Taca.Layout.rect(x, rect.y, wordW, bar.height),
            words[index],
            textSize,
            "text",
            "left",
            bold
        )
        x = x + wordW + GAP * scale
    end
end

function ModeIndicator:rect()
    return self.lastRect
end

Taca.ModeIndicator = ModeIndicator
