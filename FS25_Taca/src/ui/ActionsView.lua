-- The "All actions" screen (G3): a grid of large buttons, one for every command that has no
-- mouse button or Action Wheel slice of its own, in the fixed order of `Taca.ActionsConfig`.
-- A command that cannot run now stays in its place, dimmed and marked, and the line at the
-- bottom says why while the pointer is on it (ACT-3, ACT-4). One click runs a command and
-- closes the screen. Fifteen to a page at 100%, fewer at a large UI scale, then "More".

local ActionsView = {}
ActionsView.__index = ActionsView
ActionsView.usesCursor = true

local ViewKit = Taca.ViewKit

-- Layout at 100%, in reference pixels.
local MAX_COLUMNS = 3
local MAX_ROWS = 5
local BUTTON_MIN_W = 560
local BUTTON_H = 110
local GAP = 12
local BAR_GAP = 12
local MORE_W = 420
local PAD = 16
-- The tallest page that must always fit: the header, one row of buttons and the bottom bar.
local MIN_H = ViewKit.BODY_TOP + BUTTON_H + BAR_GAP + Taca.Theme.SIZES.buttonMinH

function ActionsView.new(services)
    local self = setmetatable({}, ActionsView)
    self.services = services
    self.painter = Taca.Draw.new(services.ports.render)
    self.ids = Taca.ActionsConfig.commandIds()
    self.page = 1
    self.px = nil
    self.py = nil
    self.hoverKey = nil
    ViewKit.reset(self)
    return self
end

function ActionsView:onOpen()
    self.page = 1
    self.hoverKey = nil
    ViewKit.reset(self)
end

-- The screen closes first, so a command that opens another screen finds none in its way.
function ActionsView:run(id)
    self.services.overlays:close()
    self.services.dispatch(id, {}, "actions")
    ViewKit.reset(self)
end

function ActionsView:iconOf(id)
    local def = self.services.registry:get(id)
    return def and def.icon or nil
end

-- One command button. Returns what the bottom line should say when the pointer is on it:
-- the command's name, or the reason it cannot run now.
local function paintAction(self, id, rect, state)
    local runnable, reason = self.services.registry:canRun(id, state)
    local action = nil
    if runnable then
        action = function()
            self:run(id)
        end
    end
    ViewKit.button(self, self.painter, rect, "a:" .. id, "cmd." .. id, action, {
        icon = self:iconOf(id),
        disabled = not runnable,
    })
    if self.px == nil or not Taca.Layout.contains(rect, self.px, self.py) then
        return nil
    end
    return runnable and ("cmd." .. id) or Taca.Reasons.stringId(reason)
end

function ActionsView:draw(state)
    local painter = self.painter
    local frame = ViewKit.frame(painter, self.services.settings:get("ui.scalePct") or 100, MIN_H)
    local s = frame.s
    ViewKit.reset(self)
    local top = ViewKit.header(self, painter, frame, "actions.title") + ViewKit.HEADER_GAP * s

    local barH = Taca.Theme.SIZES.buttonMinH * s
    local barY = frame.bottom - barH
    local gap = GAP * s
    local area = { x = frame.x, y = top, w = frame.w, h = barY - BAR_GAP * s - top }
    local columns = ViewKit.fitCount(area.w, BUTTON_MIN_W * s, gap, MAX_COLUMNS)
    local rows = ViewKit.fitCount(area.h, BUTTON_H * s, gap, MAX_ROWS)
    local perPage = columns * rows
    local pageCount = math.max(1, math.ceil(#self.ids / perPage))
    self.page = Taca.Util.clamp(self.page, 1, pageCount)

    local grid = { x = area.x, y = area.y, w = area.w, h = rows * BUTTON_H * s + (rows - 1) * gap }
    local cells = Taca.Layout.grid(grid, columns, rows, gap)
    local first = (self.page - 1) * perPage
    local lineId = "ui.hint.wheel"
    for index = 1, perPage do
        local id = self.ids[first + index]
        if id ~= nil then
            lineId = paintAction(self, id, cells[index], state) or lineId
        end
    end

    local moreW = pageCount > 1 and (MORE_W * frame.sx + gap) or 0
    local line = { x = frame.x, y = barY, w = frame.w - moreW, h = barH }
    local lineText = Taca.Strings.label(lineId)
    painter:panel(line)
    painter:label(
        { x = line.x + PAD * s, y = line.y, w = line.w - 2 * PAD * s, h = line.h },
        lineText,
        Taca.Theme.SIZES.label * s,
        "text",
        "left",
        true
    )
    ViewKit.add(self, line, "line", lineText, { stringId = lineId, args = {} }, nil)

    if pageCount > 1 then
        local rect = { x = line.x + line.w + gap, y = barY, w = MORE_W * frame.sx, h = barH }
        ViewKit.pageButton(
            self,
            painter,
            rect,
            "more",
            "ui.more",
            self.page,
            pageCount,
            s,
            function()
                self.page = self.page % pageCount + 1
                ViewKit.reset(self)
            end
        )
    end
end

function ActionsView:pointer(x, y)
    self.px = x
    self.py = y
    ViewKit.pointer(self, x, y)
end

ActionsView.click = ViewKit.click
ActionsView.describeAt = ViewKit.describeAt

Taca.ActionsView = ActionsView
