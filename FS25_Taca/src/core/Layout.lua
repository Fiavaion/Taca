-- Rectangles and grids in reference pixels: a 1920x1080 canvas, origin top-left, x right,
-- y down. The engine layer scales the result to the real screen; nothing here knows it.

local Layout = {}

Layout.REF_W = 1920
Layout.REF_H = 1080

function Layout.rect(x, y, w, h)
    return { x = x, y = y, w = w, h = h }
end

-- Left and top edges are inside, right and bottom are not, so adjacent rectangles never both
-- match one point.
function Layout.contains(rect, px, py)
    return px >= rect.x and px < rect.x + rect.w and py >= rect.y and py < rect.y + rect.h
end

-- Shrinks on every side. Size never goes negative; a rectangle that vanishes stays centred.
function Layout.inset(rect, n)
    local w = math.max(0, rect.w - 2 * n)
    local h = math.max(0, rect.h - 2 * n)
    return Layout.rect(rect.x + (rect.w - w) / 2, rect.y + (rect.h - h) / 2, w, h)
end

function Layout.centre(w, h, screenW, screenH)
    return Layout.rect((screenW - w) / 2, (screenH - h) / 2, w, h)
end

-- Moves a rectangle fully on screen (CFG-3). One larger than the screen is pinned to 0 and
-- shrunk to fit.
function Layout.clampInto(rect, screenW, screenH)
    local w = math.min(rect.w, screenW)
    local h = math.min(rect.h, screenH)
    local x = Taca.Util.clamp(rect.x, 0, screenW - w)
    local y = Taca.Util.clamp(rect.y, 0, screenH - h)
    return Layout.rect(x, y, w, h)
end

-- Row-major cells of equal size, gaps only between cells, exactly filling `area`.
function Layout.grid(area, cols, rows, gap)
    local cellW = (area.w - gap * (cols - 1)) / cols
    local cellH = (area.h - gap * (rows - 1)) / rows
    local cells = {}
    for row = 0, rows - 1 do
        for col = 0, cols - 1 do
            cells[#cells + 1] = Layout.rect(
                area.x + col * (cellW + gap),
                area.y + row * (cellH + gap),
                cellW,
                cellH
            )
        end
    end
    return cells
end

-- A vertical list from the top of `area`, full width. An item that would not fit entirely
-- inside `area` is left out rather than drawn off the end.
function Layout.stack(area, count, itemH, gap)
    local items = {}
    local bottom = area.y + area.h
    for index = 0, count - 1 do
        local y = area.y + index * (itemH + gap)
        if y + itemH > bottom then
            break
        end
        items[#items + 1] = Layout.rect(area.x, y, area.w, itemH)
    end
    return items
end

-- Equal-width, full-height columns.
function Layout.columns(area, count, gap)
    local width = (area.w - gap * (count - 1)) / count
    local cols = {}
    for index = 0, count - 1 do
        cols[#cols + 1] = Layout.rect(area.x + index * (width + gap), area.y, width, area.h)
    end
    return cols
end

-- UI scale is a percentage (CFG-3).
function Layout.scale(value, uiScalePct)
    return value * uiScalePct / 100
end

-- Scales position and size about an origin point (default top-left).
function Layout.scaleRect(rect, pct, originX, originY)
    local ox = originX or 0
    local oy = originY or 0
    return Layout.rect(
        ox + Layout.scale(rect.x - ox, pct),
        oy + Layout.scale(rect.y - oy, pct),
        Layout.scale(rect.w, pct),
        Layout.scale(rect.h, pct)
    )
end

-- Index of the first rectangle containing the point, or nil.
function Layout.hit(rects, px, py)
    for index = 1, #rects do
        if Layout.contains(rects[index], px, py) then
            return index
        end
    end
    return nil
end

Taca.Layout = Layout
