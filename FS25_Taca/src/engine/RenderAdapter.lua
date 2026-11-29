-- The render port (docs/ARCHITECTURE.md section 9): a small immediate-mode surface in
-- reference pixels (1920 wide, origin top-left, y down) drawn with the game's normalised
-- bottom-left space (docs/engine/shell-ui.md section B).
--
-- Conversion: x/1920 across, and 1 - y/height down from the top, where height is the
-- reference height from the aspect ratio. A rectangle's game-space origin is its bottom-left
-- corner, so the top-left reference rectangle (x, y, w, h) is drawn at (x, y + h). One
-- reference pixel is the same physical size across and down.
--
-- Cost per call, in engine calls (the Farm Board draws a few hundred primitives a frame):
--   rect  1 (drawFilledRect)                 frame 4 (four rects)
--   icon  2 (setOverlayColor, renderOverlay), plus one createImageOverlay on first use
--   text  10 (five state sets, renderText, four state resets) - every text call restores the
--         game's text state, so Taca never leaks bold, alignment or colour into the game HUD
--   textWidth 1 (getTextWidth), 3 more when bold
-- Taca's own ui.scalePct is applied by the views; the game's UI scale is not applied here.

local RenderAdapter = {}

local WHITE = { r = 1, g = 1, b = 1, a = 1 }

local ALIGN_NAMES = { left = "ALIGN_LEFT", center = "ALIGN_CENTER", right = "ALIGN_RIGHT" }

-- Estimated advance of one character, in ems, when the game cannot measure text.
local FALLBACK_EM = 0.5

-- Fallback outline for a missing icon: thickness as a fraction of its size, and a floor.
local FALLBACK_EDGE = 0.08
local FALLBACK_EDGE_MIN = 2

local function channels(colour)
    local c = colour or WHITE
    return c.r or 1, c.g or 1, c.b or 1, c.a or 1
end

function RenderAdapter.new(engine)
    local reported = {}
    -- iconId -> overlay id, or false when the file would not load (not retried every frame)
    local overlays = {}
    local created = {}

    local function reportOnce(tag, fmt, ...)
        if not reported[tag] then
            reported[tag] = true
            Taca.Log.warn(fmt, ...)
        end
    end

    local render = {}

    -- shell-ui.md: drawFilledRect (VERIFIED: base game code, x, y bottom-left, w, h, r, g, b, a)
    function render.rect(x, y, w, h, colour)
        if type(drawFilledRect) ~= "function" then
            reportOnce("drawFilledRect", "render: drawFilledRect is missing, rectangles not drawn")
            return
        end
        local sw, sh = engine:screen()
        local r, g, b, a = channels(colour)
        drawFilledRect(x / sw, 1 - (y + h) / sh, w / sw, h / sh, r, g, b, a)
    end

    -- An outline drawn inside the rectangle: top and bottom full width, sides between them.
    function render.frame(x, y, w, h, thickness, colour)
        local t = math.min(thickness, w / 2, h / 2)
        if t <= 0 then
            return
        end
        render.rect(x, y, w, t, colour)
        render.rect(x, y + h - t, w, t, colour)
        render.rect(x, y + t, t, h - 2 * t, colour)
        render.rect(x + w - t, y + t, t, h - 2 * t, colour)
    end

    -- shell-ui.md: createImageOverlay. A failed load returns 0 (GuiOverlay: `imageOverlay ~= 0`).
    local function overlayFor(iconId)
        local cached = overlays[iconId]
        if cached ~= nil then
            return cached
        end
        local dir = Taca.MOD_DIRECTORY
        if type(dir) ~= "string" or type(createImageOverlay) ~= "function" then
            reportOnce(
                "icon.engine",
                "render: icons cannot load (mod directory or createImageOverlay missing)"
            )
            return false
        end
        local path = dir .. "icons/" .. tostring(iconId) .. ".dds"
        local ok, id = Taca.Safe.call("render.icon." .. tostring(iconId), createImageOverlay, path)
        if ok and type(id) == "number" and id ~= 0 then
            overlays[iconId] = id
            created[#created + 1] = id
            return id
        end
        Taca.Log.warn("render: icon '%s' did not load from %s", tostring(iconId), path)
        overlays[iconId] = false
        return false
    end

    -- A square tinted icon. shell-ui.md: setOverlayColor, renderOverlay (x, y bottom-left).
    function render.icon(iconId, x, y, size, colour)
        local id = overlayFor(iconId)
        if id and type(setOverlayColor) == "function" and type(renderOverlay) == "function" then
            local sw, sh = engine:screen()
            local r, g, b, a = channels(colour)
            setOverlayColor(id, r, g, b, a)
            renderOverlay(id, x / sw, 1 - (y + size) / sh, size / sw, size / sh)
            return
        end
        render.frame(x, y, size, size, math.max(FALLBACK_EDGE_MIN, size * FALLBACK_EDGE), colour)
    end

    local function textReady()
        return type(renderText) == "function"
            and type(setTextColor) == "function"
            and type(setTextBold) == "function"
            and type(setTextAlignment) == "function"
            and type(setTextVerticalAlignment) == "function"
            and type(RenderText) == "table"
    end

    -- shell-ui.md: "Text state reset convention"
    local function resetTextState()
        setTextBold(false)
        setTextAlignment(RenderText.ALIGN_LEFT)
        setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_BASELINE)
        setTextColor(1, 1, 1, 1)
    end

    -- One line. `y` is the top of a line box `sizePx` tall; the text is centred vertically
    -- on that box (VERTICAL_ALIGN_MIDDLE) and anchored on `x` by `align`.
    -- shell-ui.md: renderText, setTextColor / setTextBold, setTextAlignment,
    -- setTextVerticalAlignment.
    function render.text(x, y, sizePx, text, colour, align, bold)
        if text == nil or text == "" then
            return
        end
        if not textReady() then
            reportOnce("text", "render: text functions are missing, text not drawn")
            return
        end
        local sw, sh = engine:screen()
        local r, g, b, a = channels(colour)
        setTextBold(bold and true or false)
        setTextAlignment(RenderText[ALIGN_NAMES[align or "left"] or "ALIGN_LEFT"])
        setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_MIDDLE)
        setTextColor(r, g, b, a)
        local ok, err =
            pcall(renderText, x / sw, 1 - (y + sizePx / 2) / sh, sizePx / sh, tostring(text))
        resetTextState()
        if not ok then
            reportOnce("renderText", "render: renderText failed: %s", tostring(err))
        end
    end

    -- Width in reference pixels. Width depends on the bold flag (shell-ui.md: getTextWidth),
    -- so a bold measure sets it and clears it again.
    function render.textWidth(sizePx, text, bold)
        local str = tostring(text or "")
        if type(getTextWidth) ~= "function" then
            reportOnce("getTextWidth", "render: getTextWidth is missing, text widths estimated")
            return #str * sizePx * FALLBACK_EM
        end
        local sw, sh = engine:screen()
        if bold and type(setTextBold) == "function" then
            setTextBold(true)
        end
        local ok, width = pcall(getTextWidth, sizePx / sh, str)
        if bold and type(setTextBold) == "function" then
            setTextBold(false)
        end
        if not ok or type(width) ~= "number" then
            reportOnce("getTextWidth.call", "render: getTextWidth failed, text widths estimated")
            return #str * sizePx * FALLBACK_EM
        end
        return width * sw
    end

    function render.screen()
        return engine:screen()
    end

    local lifecycle = {}

    -- shell-ui.md: "Overlay deletion". Drawing an icon afterwards loads it again.
    function lifecycle.stop()
        if type(delete) == "function" then
            for index = 1, #created do
                Taca.Safe.call("render.delete", delete, created[index])
            end
        end
        created = {}
        overlays = {}
    end

    return { render = render }, lifecycle
end

Taca.RenderAdapter = RenderAdapter
