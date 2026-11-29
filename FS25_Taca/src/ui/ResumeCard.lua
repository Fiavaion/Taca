-- The resume card (FLT-5), shown after a save loads: where the player left off, in a few short
-- lines, with one big "Take me there" button. It draws what ResumeModel.build gives it and
-- closes itself if it was opened with nothing to show.

local ResumeCard = {}
ResumeCard.__index = ResumeCard
ResumeCard.usesCursor = true

local ViewKit = Taca.ViewKit

-- Layout at 100%, in reference pixels. The card is centred below the Close button's band. It
-- is small and cannot page, so it scales as a whole: the scale is the requested one, or the
-- largest at which this card still fits the screen.
local CARD_W = 1100
local PAD = 24
local TITLE_H = 64
local LINE_H = 72
local LINE_GAP = 8
local ICON = 56

function ResumeCard.new(services)
    local self = setmetatable({}, ResumeCard)
    self.services = services
    self.painter = Taca.Draw.new(services.ports.render)
    self.model = nil
    self.hoverKey = nil
    ViewKit.reset(self)
    return self
end

function ResumeCard:onOpen(params)
    self.model = params and params.model or nil
    self.hoverKey = nil
    ViewKit.reset(self)
end

function ResumeCard:go(primary)
    self.services.overlays:close()
    self.services.dispatch(primary.command, primary.args, "board")
    ViewKit.reset(self)
end

-- The height of the card at 100%: the title, a row for each line and the button, if any.
local function cardHeight(model)
    local height = PAD + TITLE_H + #model.lines * (LINE_H + LINE_GAP) + PAD
    if model.primary ~= nil then
        height = height + Taca.Theme.SIZES.buttonMinH + PAD
    end
    return height
end

function ResumeCard:draw()
    local model = self.model
    if model == nil then
        self.services.overlays:close()
        return
    end
    local painter = self.painter
    ViewKit.reset(self)
    local cardH = cardHeight(model)
    local frame =
        ViewKit.frame(painter, self.services.settings:get("ui.scalePct"), ViewKit.BODY_TOP + cardH)
    local s = frame.s
    local bandBottom = ViewKit.header(self, painter, frame, nil)

    local top = bandBottom + ViewKit.HEADER_GAP * s
    local free = frame.bottom - top
    local width = math.min(CARD_W * s, frame.w)
    local card = {
        x = frame.x + (frame.w - width) / 2,
        y = top + (free - cardH * s) / 2,
        w = width,
        h = cardH * s,
    }
    painter:panel(card)

    local pad = PAD * s
    local titleText = Taca.Strings.label(model.titleId)
    local titleRect = { x = card.x + pad, y = card.y + pad, w = card.w - 2 * pad, h = TITLE_H * s }
    painter:label(titleRect, titleText, Taca.Theme.SIZES.title * s, "text", "left", true)
    local titleTarget = { stringId = model.titleId, args = {} }
    ViewKit.add(self, titleRect, "title", titleText, titleTarget, nil)

    local y = titleRect.y + titleRect.h
    for index, line in ipairs(model.lines) do
        local row = { x = card.x + pad, y = y, w = card.w - 2 * pad, h = LINE_H * s }
        painter:fill(row, "card")
        local icon = ICON * s
        painter:icon(line.icon, row.x + 8 * s, row.y + (row.h - icon) / 2, icon, "text")
        local textX = row.x + 8 * s + icon + 12 * s
        local textRect = { x = textX, y = row.y, w = row.x + row.w - 8 * s - textX, h = row.h }
        local text = Taca.Strings.label(line.stringId, line.args)
        painter:label(textRect, text, Taca.Theme.SIZES.card * s, "text", "left", false)
        local described = { stringId = line.stringId, args = line.args }
        ViewKit.add(self, row, "line:" .. index, text, described, nil)
        y = y + (LINE_H + LINE_GAP) * s
    end

    if model.primary ~= nil then
        local primary = model.primary
        local rect = {
            x = card.x + pad,
            y = y + pad,
            w = card.w - 2 * pad,
            h = Taca.Theme.SIZES.buttonMinH * s,
        }
        ViewKit.button(self, painter, rect, "primary", primary.stringId, function()
            self:go(primary)
        end, { accent = true })
    end
end

ResumeCard.pointer = ViewKit.pointer
ResumeCard.click = ViewKit.click
ResumeCard.describeAt = ViewKit.describeAt

Taca.ResumeCard = ResumeCard
