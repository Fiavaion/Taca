-- What the full-screen views share: hit targets, hover, the title and Close header, the
-- "More" page button, the scale arithmetic (CFG-3) and the bottom-bar layout of the HUD.
-- A view is any table with `targets`, `rects`, `hoverKey` and `services`; the functions here
-- are called with it as their first argument, and `pointer`, `click` and `describeAt` can be
-- used directly as the view's methods.
--
-- Scale rule (CFG-3, BRD-5): at scale S every control and text is drawn S times its 100% size
-- (widths only as far as the screen is wide), up to the largest scale at which one item per
-- page still fits. A view then shows as many items per page as fit (`fitCount`) and the rest
-- is reached with "More".

local ViewKit = {}

-- Layout at 100% shared by the full-screen views, in reference pixels. The block is centred
-- sideways and kept at the top, so Close is always in the top-right corner.
ViewKit.DESIGN_W = 1860
ViewKit.MARGIN = 20
ViewKit.HEADER_H = 96
ViewKit.CLOSE_W = 200
ViewKit.HEADER_GAP = 12
ViewKit.BODY_TOP = ViewKit.HEADER_H + ViewKit.HEADER_GAP

local TITLE_PAD = 24
local PAGE_PAD = 16
local TITLE_GAP = 16
-- Rounding slack so that exactly-fitting layouts such as 5 cards in 5 slots count as fitting.
local EPSILON = 1e-6

-- The HUD bottom bar: the mode indicator is centred, the hint line takes the left.
local BAR_MARGIN = 16
local BAR_GAP = 24
local HINT_MIN_W = 240

function ViewKit.reset(view)
    view.targets = {}
    view.rects = {}
end

-- A hit target: its rectangle, the text on it, what "Read this" says, and what a click does.
-- A target without an action is only there to be described.
function ViewKit.add(view, rect, key, text, describe, action)
    local target = { rect = rect, key = key, text = text, describe = describe, action = action }
    view.targets[#view.targets + 1] = target
    view.rects[#view.rects + 1] = rect
    return target
end

function ViewKit.targetAt(view, x, y)
    local index = Taca.Layout.hit(view.rects, x, y)
    if index == nil then
        return nil
    end
    return view.targets[index]
end

-- Only a target that does something is hovered.
function ViewKit.pointer(view, x, y)
    local target = ViewKit.targetAt(view, x, y)
    if target ~= nil and target.action ~= nil then
        view.hoverKey = target.key
    else
        view.hoverKey = nil
    end
end

-- Runs the action under the point and gives back what it returns.
function ViewKit.click(view, x, y)
    local target = ViewKit.targetAt(view, x, y)
    if target ~= nil and target.action ~= nil then
        return target.action()
    end
    return nil
end

function ViewKit.describeAt(view, x, y)
    local target = ViewKit.targetAt(view, x, y)
    return target and target.describe or nil
end

-- A large button that is also a hit target. With no action it is drawn disabled by the
-- caller's `opts`. `opts` is filled in and handed to Draw:button.
function ViewKit.button(view, painter, rect, key, stringId, action, opts)
    local text = Taca.Strings.label(stringId)
    ViewKit.add(view, rect, key, text, { stringId = stringId, args = {} }, action)
    opts.text = text
    opts.hover = view.hoverKey == key
    painter:button(rect, opts)
end

-- The button that steps to the next page, with "page n of m" inside it on the right.
function ViewKit.pageButton(view, painter, rect, key, stringId, page, count, s, action)
    ViewKit.button(view, painter, rect, key, stringId, action, {})
    local text = Taca.Strings.label("ui.page", { page = page, count = count })
    local inner =
        { x = rect.x + PAGE_PAD * s, y = rect.y, w = rect.w - 2 * PAGE_PAD * s, h = rect.h }
    painter:label(inner, text, Taca.Theme.SIZES.small * s, "textMuted", "right", false)
end

-- Widths for two buttons side by side in `total`, with `gap` between: equal halves when both
-- fit in a half, otherwise the one that needs more gets what it needs and the other the rest
-- (both shrink in proportion when even that is too little).
function ViewKit.splitTwo(total, gap, needFirst, needSecond)
    local room = total - gap
    local half = room / 2
    if needFirst <= half and needSecond <= half then
        return half, half
    end
    if needFirst + needSecond >= room then
        local first = room * needFirst / (needFirst + needSecond)
        return first, room - first
    end
    if needFirst > half then
        return needFirst, room - needFirst
    end
    return room - needSecond, needSecond
end

-- How many items of `itemSize`, with `gap` between them, fit in `avail`: at least 1 (the view's
-- scale is chosen so that one always fits) and at most `cap`.
function ViewKit.fitCount(avail, itemSize, gap, cap)
    local count = math.floor((avail + gap) / (itemSize + gap) + EPSILON)
    return Taca.Util.clamp(count, 1, cap or math.huge)
end

-- The block a full-screen view draws in. `minHeight` is the height at 100% of the page with one
-- item, measured from the top margin; the scale is the requested one, or less when that page
-- would not fit. `s` scales heights, text and icons; `sx` scales widths, which can only grow
-- as far as the screen is wide.
function ViewKit.frame(painter, requestedPct, minHeight)
    local screenW, screenH = painter:screen()
    local s = painter:fitScale(requestedPct, nil, minHeight, ViewKit.MARGIN)
    local w = math.min(ViewKit.DESIGN_W * s, screenW - 2 * ViewKit.MARGIN)
    return {
        s = s,
        sx = w / ViewKit.DESIGN_W,
        x = (screenW - w) / 2,
        y = ViewKit.MARGIN,
        w = w,
        bottom = screenH - ViewKit.MARGIN,
    }
end

-- Scrim, the title on its own panel (when there is one) and the Close button in the top-right
-- corner. Returns the y just below the header.
function ViewKit.header(view, painter, frame, titleId)
    local s, sx = frame.s, frame.sx
    local sizes = Taca.Theme.SIZES
    local height = ViewKit.HEADER_H * s
    painter:scrim()
    if titleId ~= nil then
        local panel = {
            x = frame.x,
            y = frame.y,
            w = (ViewKit.DESIGN_W - ViewKit.CLOSE_W - TITLE_GAP) * sx,
            h = height,
        }
        painter:panel(panel)
        local text = Taca.Strings.label(titleId)
        local inner = {
            x = panel.x + TITLE_PAD * s,
            y = panel.y,
            w = panel.w - 2 * TITLE_PAD * s,
            h = height,
        }
        painter:label(inner, text, sizes.title * s, "text", "left", true)
        ViewKit.add(view, panel, "title", text, { stringId = titleId, args = {} }, nil)
    end
    local close = {
        x = frame.x + (ViewKit.DESIGN_W - ViewKit.CLOSE_W) * sx,
        y = frame.y,
        w = ViewKit.CLOSE_W * sx,
        h = height,
    }
    ViewKit.button(view, painter, close, "close", "ui.close", function()
        view.services.dispatch("overlay.close", {}, "board")
        ViewKit.reset(view)
    end, {})
    view.closeRect = close
    return frame.y + height
end

-- The bottom bar of the HUD (CTL-6): the mode indicator centred, the hint line at the left,
-- both the same height on the same line. `widestWidth(render, scale)` gives the widest the
-- indicator can ever be at that scale; the scale is the requested one, or the largest at which
-- that and a short hint still fit side by side. Returns { scale, height, y, hintX }.
function ViewKit.bottomBar(painter, requestedPct, widestWidth)
    local screenH = select(2, painter:screen())
    local indicatorH = Taca.Theme.SIZES.indicatorH
    local needed = widestWidth(painter.render, 1) + 2 * (HINT_MIN_W + BAR_GAP)
    local scale = painter:fitScale(requestedPct, needed, indicatorH, BAR_MARGIN)
    local height = indicatorH * scale
    return {
        scale = scale,
        height = height,
        y = screenH - height - BAR_MARGIN * scale,
        hintX = BAR_MARGIN,
    }
end

-- The widest the hint can be, given the indicator in the middle is `indicatorW` wide: it
-- stops short of the indicator, so the two never touch.
function ViewKit.hintRoom(painter, bar, indicatorW)
    local screenW = painter:screen()
    return math.max(0, (screenW - indicatorW) / 2 - BAR_GAP * bar.scale - bar.hintX)
end

Taca.ViewKit = ViewKit
