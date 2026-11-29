-- Colours, sizes and the contrast rule. Overlays draw on a moving 3D scene, so every text
-- colour is paired with its own backing and every pairing is checked in the spec against
-- WCAG 2.x (4.5:1 text, 3:1 large text, icons and outlines).

local Theme = {}

Theme.COLOURS = {
    panel = { r = 0.07, g = 0.09, b = 0.12, a = 0.92 },
    card = { r = 0.14, g = 0.17, b = 0.22, a = 1 },
    cardHover = { r = 0.22, g = 0.27, b = 0.35, a = 1 },
    cardDisabled = { r = 0.11, g = 0.12, b = 0.14, a = 1 },
    scrim = { r = 0, g = 0, b = 0, a = 0.55 },
    text = { r = 0.97, g = 0.97, b = 0.97, a = 1 },
    textMuted = { r = 0.78, g = 0.82, b = 0.88, a = 1 },
    textDisabled = { r = 0.62, g = 0.65, b = 0.7, a = 1 },
    textOnAccent = { r = 0.02, g = 0.04, b = 0.08, a = 1 },
    accent = { r = 0.2, g = 0.55, b = 0.95, a = 1 },
    accentHover = { r = 0.4, g = 0.7, b = 1, a = 1 },
    danger = { r = 1, g = 0.45, b = 0.45, a = 1 },
    warn = { r = 1, g = 0.78, b = 0.2, a = 1 },
    ok = { r = 0.4, g = 0.85, b = 0.5, a = 1 },
    outline = { r = 0.85, g = 0.88, b = 0.92, a = 1 },
    focus = { r = 1, g = 0.9, b = 0.2, a = 1 },
}

-- Text sizes are pixels at 1080p and none is below 24 (accessibility rules). `buttonMinH` is
-- BRD-5; a wheel tile is never smaller than 150 square (ACT-2). `wheelRadius` is the distance
-- from the wheel centre to a tile centre, chosen so the 1-unit tiles of a full ring clear each
-- other (spec: WheelLayout).
Theme.SIZES = {
    title = 44,
    heading = 34,
    card = 30,
    label = 28,
    small = 24,
    targetMin = 24,
    buttonMinH = 96,
    cardH = 120,
    cardGap = 16,
    padding = 24,
    wheelRadius = 330,
    wheelTile = 160,
    wheelDeadRadius = 90,
    toastW = 560,
    toastH = 96,
    indicatorH = 64,
}

-- Every foreground/background pairing the UI draws. `large` is set only where the foreground
-- is a graphic or outline held to 3:1; all text is body text at 4.5:1.
Theme.PAIRS = {
    { fg = "text", bg = "panel", large = false },
    { fg = "textMuted", bg = "panel", large = false },
    { fg = "text", bg = "card", large = false },
    { fg = "textMuted", bg = "card", large = false },
    { fg = "text", bg = "cardHover", large = false },
    { fg = "textDisabled", bg = "cardDisabled", large = false },
    { fg = "textOnAccent", bg = "accent", large = false },
    { fg = "textOnAccent", bg = "accentHover", large = false },
    { fg = "danger", bg = "panel", large = false },
    { fg = "warn", bg = "panel", large = false },
    { fg = "ok", bg = "panel", large = false },
    { fg = "danger", bg = "card", large = false },
    { fg = "warn", bg = "card", large = false },
    { fg = "ok", bg = "card", large = false },
    { fg = "outline", bg = "card", large = true },
    { fg = "focus", bg = "card", large = true },
    { fg = "focus", bg = "panel", large = true },
}

-- A vehicle badge is a shape plus a colour, so it never relies on colour alone (FLT-1, D12).
Theme.BADGE_SHAPES = { "circle", "square", "triangle", "diamond", "star", "cross" }

Theme.BADGE_COLOURS = {
    orange = { r = 1, g = 0.6, b = 0.2, a = 1 },
    blue = { r = 0.35, g = 0.75, b = 1, a = 1 },
    green = { r = 0.45, g = 0.85, b = 0.45, a = 1 },
    pink = { r = 1, g = 0.5, b = 0.75, a = 1 },
    yellow = { r = 1, g = 0.9, b = 0.3, a = 1 },
    purple = { r = 0.72, g = 0.6, b = 1, a = 1 },
}

-- State is always a mark as well as a colour (D12).
Theme.STATE_MARKS = {
    disabled = "mark_disabled",
    urgent = "mark_urgent",
    ok = "mark_ok",
    selected = "mark_selected",
}

local function linear(channel)
    if channel <= 0.03928 then
        return channel / 12.92
    end
    return ((channel + 0.055) / 1.055) ^ 2.4
end

-- WCAG 2.x relative luminance of an sRGB colour; alpha is ignored.
function Theme.luminance(colour)
    return 0.2126 * linear(colour.r) + 0.7152 * linear(colour.g) + 0.0722 * linear(colour.b)
end

-- WCAG 2.x contrast ratio, 1 to 21, the same either way round.
function Theme.contrast(fg, bg)
    local a = Theme.luminance(fg)
    local b = Theme.luminance(bg)
    local lighter = math.max(a, b)
    local darker = math.min(a, b)
    return (lighter + 0.05) / (darker + 0.05)
end

Taca.Theme = Theme
