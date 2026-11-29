-- The Farm Board overlay (BRD-1..8): three columns of big cards, one button each, at most
-- five to a column and fewer at a large UI scale (CFG-3), with "More" for the rest.
-- Everything is worked out in draw(), because the mod's update may not run while the
-- game is paused behind the board. The rectangles drawn are the ones clicks are tested
-- against, so what you see is what you can press.

local FarmBoard = {}
FarmBoard.__index = FarmBoard
FarmBoard.usesCursor = true

local ViewKit = Taca.ViewKit

-- Layout at 100%, in reference pixels. The columns run from below the header to the bottom
-- margin; "More" sits at the foot of its column whatever the number of cards.
local COLUMN_GAP = 24
local COLUMN_TOP = ViewKit.BODY_TOP - 4
local HEADING_H = 40
local CARD_TOP = 46
local CARD_H = 152
local CARD_GAP = 6
local MORE_GAP = 10
local PAD = 8
local ICON = 36

-- Commands that take the player away from the board close it first (BRD-1).
local CLOSES_FIRST = { ["fleet.enter"] = true, ["field.show"] = true }

local function buttonH(s)
    return Taca.Theme.SIZES.buttonMinH * s
end

function FarmBoard.new(services)
    local self = setmetatable({}, FarmBoard)
    self.services = services
    self.painter = Taca.Draw.new(services.ports.render)
    self.pages = { attention = 1, jobs = 1, next = 1 }
    self.board = nil
    self.hoverKey = nil
    ViewKit.reset(self)
    return self
end

function FarmBoard:onOpen()
    self.pages = { attention = 1, jobs = 1, next = 1 }
    self.hoverKey = nil
    self.services.scanner:requestAll()
end

function FarmBoard:buildBoard(pageSize, state)
    local services = self.services
    local ports = services.ports
    local rules = ports.fields.rules()
    local advice = {}
    for _, snapshot in ipairs(services.scanner:results()) do
        advice[#advice + 1] = Taca.FieldAdvice.suggest(snapshot, rules)
    end
    return Taca.BoardModel.build({
        attention = services.attention:items(),
        jobs = services.jobs:list(),
        advice = Taca.FieldAdvice.sort(advice),
        vehicles = services.vehicles(),
        pages = self.pages,
        favourites = services.fleet:favourites(),
        pageSize = pageSize,
        canShowField = state.supports.showField,
    })
end

function FarmBoard:runCommand(command, args)
    if CLOSES_FIRST[command] then
        self.services.overlays:close()
    end
    self.services.dispatch(command, args, "board")
    ViewKit.reset(self)
end

-- The card's buttons: the primary alone, or sharing the row with the secondary.
local function paintButtons(self, card, row, columnId, pad)
    local painter = self.painter
    local primary = card.primary
    local secondary = card.secondary
    local primaryW = row.w
    local secondaryW = 0
    if secondary ~= nil then
        local primaryNeed = painter:buttonWidth(row.h, {
            text = Taca.Strings.label(primary.stringId),
            accent = true,
            urgent = card.urgent,
        })
        local secondaryNeed =
            painter:buttonWidth(row.h, { text = Taca.Strings.label(secondary.stringId) })
        primaryW, secondaryW = ViewKit.splitTwo(row.w, pad, primaryNeed, secondaryNeed)
    end
    local primaryRect = { x = row.x, y = row.y, w = primaryW, h = row.h }
    local primaryKey = "p:" .. columnId .. ":" .. card.key
    ViewKit.button(self, painter, primaryRect, primaryKey, primary.stringId, function()
        self:runCommand(primary.command, primary.args)
    end, { accent = true, urgent = card.urgent })
    if secondary ~= nil then
        local secondaryRect = {
            x = row.x + primaryW + pad,
            y = row.y,
            w = secondaryW,
            h = row.h,
        }
        local secondaryKey = "s:" .. columnId .. ":" .. card.key
        ViewKit.button(self, painter, secondaryRect, secondaryKey, secondary.stringId, function()
            self:runCommand(secondary.command, secondary.args)
        end, {})
    end
end

-- A card with nothing to click (a field no parked vehicle can work) is the text alone.
local function paintCard(self, card, rect, columnId, s)
    local painter = self.painter
    painter:fill(rect, "card")
    local pad = PAD * s
    local iconSize = ICON * s
    painter:icon(card.icon, rect.x + pad, rect.y + pad, iconSize, "text")
    local textX = rect.x + pad + iconSize + 10 * s
    local textRect =
        { x = textX, y = rect.y + pad, w = rect.x + rect.w - pad - textX, h = iconSize }
    local text = Taca.Strings.label(card.stringId, card.args)
    painter:label(textRect, text, Taca.Theme.SIZES.card * s, "text", "left", false)

    if card.primary ~= nil then
        local row = {
            x = rect.x + pad,
            y = rect.y + pad + iconSize + 4 * s,
            w = rect.w - 2 * pad,
            h = buttonH(s),
        }
        paintButtons(self, card, row, columnId, pad)
    end
    local textRow = { x = rect.x, y = rect.y, w = rect.w, h = pad + iconSize }
    ViewKit.add(self, textRow, "c:" .. columnId .. ":" .. card.key, text, {
        stringId = card.stringId,
        args = card.args,
    }, nil)
end

local function paintEmpty(self, column, rect, s)
    local painter = self.painter
    painter:fill(rect, "card")
    local inner = { x = rect.x + PAD * s, y = rect.y, w = rect.w - 2 * PAD * s, h = rect.h }
    local text = Taca.Strings.label(column.emptyId)
    painter:label(inner, text, Taca.Theme.SIZES.card * s, "text", "left", false)
    ViewKit.add(self, rect, "e:" .. column.id, text, { stringId = column.emptyId, args = {} }, nil)
end

local function paintColumn(self, column, rect, s, scanning)
    local painter = self.painter
    painter:panel(rect)
    local title = Taca.Strings.label(column.titleId)
    local headingW = rect.w
    if scanning ~= nil then
        -- The heading takes what its words need; the progress note gets the rest of the line.
        local size = Taca.Theme.SIZES.heading * s
        headingW = painter.render.textWidth(size, title, true) + 2 * PAD * s
    end
    local heading = { x = rect.x + PAD * s, y = rect.y, w = headingW - PAD * s, h = HEADING_H * s }
    painter:label(heading, title, Taca.Theme.SIZES.heading * s, "text", "left", true)
    local headingTarget = { stringId = column.titleId, args = {} }
    ViewKit.add(self, heading, "h:" .. column.id, title, headingTarget, nil)
    if scanning ~= nil then
        local progress = {
            x = rect.x + headingW + PAD * s,
            y = rect.y,
            w = rect.w - headingW - 2 * PAD * s,
            h = HEADING_H * s,
        }
        local text = Taca.Strings.label("board.scanning", scanning)
        painter:label(progress, text, Taca.Theme.SIZES.small * s, "textMuted", "right", false)
        local scanTarget = { stringId = "board.scanning", args = scanning }
        ViewKit.add(self, progress, "scan", text, scanTarget, nil)
    end

    local count = 0
    for index = 1, Taca.BoardModel.PAGE_SIZE do
        local card = column.cards[index]
        if card ~= nil then
            count = count + 1
            local slot = {
                x = rect.x + PAD * s,
                y = rect.y + (CARD_TOP + (index - 1) * (CARD_H + CARD_GAP)) * s,
                w = rect.w - 2 * PAD * s,
                h = CARD_H * s,
            }
            paintCard(self, card, slot, column.id, s)
        end
    end
    if count == 0 then
        local slot = {
            x = rect.x + PAD * s,
            y = rect.y + CARD_TOP * s,
            w = rect.w - 2 * PAD * s,
            h = CARD_H * s,
        }
        paintEmpty(self, column, slot, s)
    end
    if column.hasMore then
        local more = {
            x = rect.x + PAD * s,
            y = rect.y + rect.h - buttonH(s),
            w = rect.w - 2 * PAD * s,
            h = buttonH(s),
        }
        local board = self.board
        local key = "more:" .. column.id
        ViewKit.pageButton(
            self,
            painter,
            more,
            key,
            "ui.more",
            column.page,
            column.pageCount,
            s,
            function()
                self.pages[column.id] = Taca.BoardModel.nextPage(board, column.id)
                ViewKit.reset(self)
            end
        )
    end
end

function FarmBoard:draw(state)
    local painter = self.painter
    ViewKit.reset(self)
    local minHeight = ViewKit.BODY_TOP
        - 4
        + CARD_TOP
        + CARD_H
        + MORE_GAP
        + Taca.Theme.SIZES.buttonMinH
    local frame = ViewKit.frame(painter, self.services.settings:get("ui.scalePct"), minHeight)
    local s, sx = frame.s, frame.sx

    -- As many cards as fit between the headings and the foot of the column, up to five.
    local top = frame.y + COLUMN_TOP * s
    local height = frame.bottom - top
    local cardsH = height - (CARD_TOP + MORE_GAP) * s - buttonH(s)
    local pageSize = ViewKit.fitCount(cardsH, CARD_H * s, CARD_GAP * s, Taca.BoardModel.PAGE_SIZE)
    local board = self:buildBoard(pageSize, state)
    self.board = board

    ViewKit.header(self, painter, frame, "board.title")

    local done, total = self.services.scanner:progress()
    local scanning = nil
    if done < total then
        scanning = { done = done, total = total }
    end
    local columnW = (ViewKit.DESIGN_W - 2 * COLUMN_GAP) / 3
    for index, column in ipairs(board.columns) do
        local rect = {
            x = frame.x + (index - 1) * (columnW + COLUMN_GAP) * sx,
            y = top,
            w = columnW * sx,
            h = height,
        }
        paintColumn(self, column, rect, s, column.id == "next" and scanning or nil)
    end
end

FarmBoard.pointer = ViewKit.pointer
FarmBoard.click = ViewKit.click
FarmBoard.describeAt = ViewKit.describeAt

Taca.FarmBoard = FarmBoard
