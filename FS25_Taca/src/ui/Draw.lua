-- Shared drawing helpers for every view. Works in reference pixels (1920 wide, origin
-- top-left, y down) on top of `ports.render`; views never call the engine.
--
-- Accessibility rules built in here so no view can forget them (D12, CTL-6):
--   * a disabled or urgent control always gets a mark icon as well as a colour change;
--   * text over the 3D scene always sits on a backing panel;
--   * a button is never drawn smaller than Theme.SIZES.targetMin.

local Draw = {}
Draw.__index = Draw

-- A text that is wider than its room by less than this is not worth shortening.
local ROUNDING = 0.001

function Draw.new(render)
    return setmetatable({ render = render }, Draw)
end

local function colour(name)
    return Taca.Theme.COLOURS[name] or Taca.Theme.BADGE_COLOURS[name] or Taca.Theme.COLOURS.text
end

function Draw:screen()
    return self.render.screen()
end

-- The largest scale, up to `requestedPct`, at which a block of `neededW` x `neededH` (measured
-- at 100%) still fits the screen with `margin` around it (CFG-3: every control stays on
-- screen at 160%). A nil `neededW` leaves the width out of it.
function Draw:fitScale(requestedPct, neededW, neededH, margin)
    local screenW, screenH = self.render.screen()
    local space = margin or 0
    local limit = (screenH - 2 * space) / neededH
    if neededW ~= nil then
        limit = math.min(limit, (screenW - 2 * space) / neededW)
    end
    local wanted = (requestedPct or 100) / 100
    return math.max(0.5, math.min(wanted, limit))
end

function Draw:scrim()
    local screenW, screenH = self.render.screen()
    self.render.rect(0, 0, screenW, screenH, colour("scrim"))
end

function Draw:fill(rect, colourName)
    self.render.rect(rect.x, rect.y, rect.w, rect.h, colour(colourName))
end

function Draw:outline(rect, thickness, colourName)
    self.render.frame(rect.x, rect.y, rect.w, rect.h, thickness, colour(colourName))
end

function Draw:panel(rect)
    self:fill(rect, "panel")
end

-- The longest prefix of `text` of at most `length` bytes that ends on a whole UTF-8
-- character (a byte from 128 to 191 continues the character before it).
local function wholeChars(text, length)
    while length > 0 do
        local following = string.byte(text, length + 1)
        if following == nil or following < 128 or following > 191 then
            return length
        end
        length = length - 1
    end
    return 0
end

-- Shorten text with an ellipsis until it fits `maxW` (to within rounding). `bold` is measured
-- as it is drawn.
function Draw:fitText(text, sizePx, maxW, bold)
    local measure = self.render.textWidth
    local room = maxW + ROUNDING
    if measure(sizePx, text, bold) <= room then
        return text
    end
    local cut = wholeChars(text, #text - 1)
    while cut > 0 do
        local candidate = string.sub(text, 1, cut) .. "..."
        if measure(sizePx, candidate, bold) <= room then
            return candidate
        end
        cut = wholeChars(text, cut - 1)
    end
    return "..."
end

-- One line of text. `y` is the top of the line box, which is `sizePx` tall.
function Draw:text(x, y, sizePx, text, colourName, align, bold)
    self.render.text(x, y, sizePx, text, colour(colourName), align or "left", bold or false)
end

-- Text centred vertically in a rect, aligned left, centre or right, shortened to fit.
function Draw:label(rect, text, sizePx, colourName, align, bold)
    local shown = self:fitText(text, sizePx, rect.w, bold)
    local y = rect.y + (rect.h - sizePx) / 2
    local x = rect.x
    if align == "center" then
        x = rect.x + rect.w / 2
    elseif align == "right" then
        x = rect.x + rect.w
    end
    self:text(x, y, sizePx, shown, colourName, align, bold)
end

function Draw:icon(iconId, x, y, size, colourName)
    self.render.icon(iconId, x, y, size, colour(colourName or "text"))
end

-- A vehicle badge: a shape plus a colour, never colour alone (FLT-1).
function Draw:badge(x, y, size, shape, colourName)
    self.render.icon("badge_" .. shape, x, y, size, colour(colourName))
end

-- The width a button `h` tall needs to show its icon, state mark and `opts.text` without
-- shortening the text; same options as Draw:button, of which only icon, text, sizePx, accent,
-- disabled and urgent matter. It counts the icon at its largest, so it never comes up short.
function Draw:buttonWidth(h, opts)
    local sizes = Taca.Theme.SIZES
    local padding = math.min(sizes.padding, h * 0.2)
    local iconSize = h - 2 * padding
    local grow = math.max(1, h / sizes.buttonMinH)
    local width = 2 * padding
    if opts.icon then
        width = width + iconSize + padding
    end
    if opts.disabled or opts.urgent then
        width = width + math.min(iconSize, sizes.small * 1.5 * grow) + padding
    end
    local textSize = opts.sizePx or sizes.label * grow
    return width + self.render.textWidth(textSize, opts.text, opts.accent)
end

-- A large button: optional icon on the left, text beside it. Without `sizePx` the text and the
-- state mark grow with the button's height over the 96 px minimum, so a button drawn at a UI
-- scale of 160% has 160% text.
-- opts = { icon, text, sizePx, hover, disabled, accent, urgent }
function Draw:button(rect, opts)
    local sizes = Taca.Theme.SIZES
    local w = math.max(rect.w, sizes.targetMin)
    local h = math.max(rect.h, sizes.targetMin)
    local box = { x = rect.x, y = rect.y, w = w, h = h }

    local fillName, textName = "card", "text"
    if opts.disabled then
        fillName, textName = "cardDisabled", "textDisabled"
    elseif opts.accent then
        fillName, textName = (opts.hover and "accentHover" or "accent"), "textOnAccent"
    elseif opts.hover then
        fillName = "cardHover"
    end
    self:fill(box, fillName)
    if opts.hover and not opts.disabled then
        self:outline(box, 4, "focus")
    end

    local padding = math.min(sizes.padding, h * 0.2)
    local iconSize = math.min(h - 2 * padding, w * 0.4)
    local textX = box.x + padding
    if opts.icon then
        self:icon(opts.icon, box.x + padding, box.y + (h - iconSize) / 2, iconSize, textName)
        textX = textX + iconSize + padding
    end

    local grow = math.max(1, h / sizes.buttonMinH)
    local markSize = math.min(iconSize, sizes.small * 1.5 * grow)
    local markName = nil
    if opts.disabled then
        markName = Taca.Theme.STATE_MARKS.disabled
    elseif opts.urgent then
        markName = Taca.Theme.STATE_MARKS.urgent
    end
    local textRight = box.x + w - padding
    if markName then
        local markColour = opts.disabled and textName or (opts.accent and textName or "warn")
        self:icon(markName, textRight - markSize, box.y + (h - markSize) / 2, markSize, markColour)
        textRight = textRight - markSize - padding
    end

    if opts.text then
        local area = { x = textX, y = box.y, w = math.max(0, textRight - textX), h = h }
        local textSize = opts.sizePx or sizes.label * grow
        self:label(area, opts.text, textSize, textName, "left", opts.accent)
    end
end

-- An icon above a short label, centred: used by Action Wheel tiles and picker cards.
-- opts = { icon, text, sizePx, hover, disabled, urgent }
function Draw:tile(rect, opts)
    local sizes = Taca.Theme.SIZES
    local fillName, textName = "card", "text"
    if opts.disabled then
        fillName, textName = "cardDisabled", "textDisabled"
    elseif opts.hover then
        fillName = "cardHover"
    end
    self:fill(rect, fillName)
    if opts.hover and not opts.disabled then
        self:outline(rect, 6, "focus")
    end

    local sizePx = opts.sizePx or sizes.small
    local padding = rect.h * 0.08
    local iconSize = rect.h - sizePx - 3 * padding
    if opts.icon then
        self:icon(opts.icon, rect.x + (rect.w - iconSize) / 2, rect.y + padding, iconSize, textName)
    end
    if opts.text then
        local edge = padding / 2
        local area = {
            x = rect.x + edge,
            y = rect.y + rect.h - sizePx - padding,
            w = rect.w - 2 * edge,
            h = sizePx,
        }
        self:label(area, opts.text, sizePx, textName, "center", false)
    end
    if opts.disabled then
        local markSize = iconSize * 0.4
        self:icon(
            Taca.Theme.STATE_MARKS.disabled,
            rect.x + padding,
            rect.y + padding,
            markSize,
            textName
        )
    elseif opts.urgent then
        local markSize = iconSize * 0.4
        self:icon(
            Taca.Theme.STATE_MARKS.urgent,
            rect.x + padding,
            rect.y + padding,
            markSize,
            "warn"
        )
    end
end

Taca.Draw = Draw
