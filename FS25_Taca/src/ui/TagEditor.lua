-- The tag editor (FLT-1, FLT-3): one row of large choice buttons per attribute, all of them
-- pick-lists, so nothing is ever typed. A click applies at once. Rows are packed into pages,
-- with a "More" button, so buttons never shrink below their minimum size at a large scale; a
-- row with more choices than a page has lines continues on the next page.
-- It is drawn inside the area its owner gives it; the vehicle picker is that owner.

local TagEditor = {}
TagEditor.__index = TagEditor

local ViewKit = Taca.ViewKit

-- Sizes at 100%, in reference pixels.
local PREVIEW_H = 44
local LABEL_W = 230
local CHOICE_W = 230
local BUTTON_H = 96
local GAP = 10
local PAD = 8
local BAR_GAP = 12
local BAR_W = 420
local MARK = 28
local BADGE = 48

function TagEditor.new(services)
    local self = setmetatable({}, TagEditor)
    self.services = services
    self.vehicleId = nil
    self.vehicleName = nil
    self.page = 1
    self.first = 0
    self.hoverKey = nil
    ViewKit.reset(self)
    return self
end

-- Start editing one vehicle. `name` is the game's own name, used for the preview line.
function TagEditor:begin(vehicleId, name)
    self.vehicleId = vehicleId
    self.vehicleName = name
    self.page = 1
    self.hoverKey = nil
    local tag = self.services.fleet:tag(vehicleId) or {}
    self.first = tag.nickFirst or 0
    ViewKit.reset(self)
end

function TagEditor:setField(field, value)
    local fleet = self.services.fleet
    local tag = fleet:tag(self.vehicleId) or {}
    tag[field] = value
    fleet:setTag(self.vehicleId, tag)
end

-- A nickname needs its second word (FLT-1), so a first word picked on its own is kept here
-- until the second one arrives.
function TagEditor:setFirst(index)
    self.first = index
    local tag = self.services.fleet:tag(self.vehicleId) or {}
    if tag.nickSecond ~= nil then
        tag.nickFirst = index > 0 and index or nil
        self.services.fleet:setTag(self.vehicleId, tag)
    end
end

function TagEditor:setSecond(index)
    local tag = self.services.fleet:tag(self.vehicleId) or {}
    if index == 0 then
        self.first = 0
        tag.nickFirst = nil
        tag.nickSecond = nil
    else
        tag.nickFirst = self.first > 0 and self.first or nil
        tag.nickSecond = index
    end
    self.services.fleet:setTag(self.vehicleId, tag)
end

-- Reuses a crew that already has this name instead of creating a second one.
function TagEditor:setCrew(nameIndex)
    local fleet = self.services.fleet
    if nameIndex == 0 then
        fleet:removeFromCrew(self.vehicleId)
        return
    end
    local current = fleet:crewOf(self.vehicleId)
    if current ~= nil and current.nameIndex == nameIndex then
        return
    end
    local crewId = nil
    for _, crew in ipairs(fleet:crews()) do
        if crew.nameIndex == nameIndex then
            crewId = crew.id
            break
        end
    end
    if crewId == nil then
        crewId = fleet:createCrew(nameIndex)
    end
    fleet:addToCrew(crewId, self.vehicleId)
end

local function noneChoice(key, selected, apply)
    return { key = key .. ":0", stringId = "tag.none", selected = selected, apply = apply }
end

-- The rows, with the current choice of each marked. Rebuilt every draw from the models.
function TagEditor:rows()
    local Fleet = Taca.FleetModel
    local tag = self.services.fleet:tag(self.vehicleId) or {}
    local crew = self.services.fleet:crewOf(self.vehicleId)
    local crewIndex = crew and crew.nameIndex or 0
    local secondIndex = tag.nickSecond or 0
    local rows = {}

    local icons = {}
    for _, id in ipairs(Fleet.ICONS) do
        icons[#icons + 1] = {
            key = "icon:" .. id,
            stringId = "tagicon." .. id,
            icon = id,
            selected = tag.icon == id,
            apply = function()
                self:setField("icon", id)
            end,
        }
    end
    rows[#rows + 1] = { id = "icon", titleId = "tag.icon", choices = icons }

    local shapes = {}
    for _, id in ipairs(Fleet.SHAPES) do
        shapes[#shapes + 1] = {
            key = "shape:" .. id,
            stringId = "shape." .. id,
            icon = "badge_" .. id,
            selected = tag.shape == id,
            apply = function()
                self:setField("shape", id)
            end,
        }
    end
    rows[#rows + 1] = { id = "shape", titleId = "tag.shape", choices = shapes }

    local colours = {}
    for _, id in ipairs(Fleet.COLOURS) do
        colours[#colours + 1] = {
            key = "colour:" .. id,
            stringId = "colour." .. id,
            badgeColour = id,
            badgeShape = tag.shape or "circle",
            selected = tag.colour == id,
            apply = function()
                self:setField("colour", id)
            end,
        }
    end
    rows[#rows + 1] = { id = "colour", titleId = "tag.colour", choices = colours }

    local firsts = {
        noneChoice("first", self.first == 0, function()
            self:setFirst(0)
        end),
    }
    for index = 1, #Fleet.NICK_FIRST do
        firsts[#firsts + 1] = {
            key = "first:" .. index,
            stringId = "nick.first." .. index,
            selected = self.first == index,
            apply = function()
                self:setFirst(index)
            end,
        }
    end
    rows[#rows + 1] = { id = "first", titleId = "tag.first", choices = firsts }

    local seconds = {
        noneChoice("second", secondIndex == 0, function()
            self:setSecond(0)
        end),
    }
    for index = 1, #Fleet.NICK_SECOND do
        seconds[#seconds + 1] = {
            key = "second:" .. index,
            stringId = "nick.second." .. index,
            selected = secondIndex == index,
            apply = function()
                self:setSecond(index)
            end,
        }
    end
    rows[#rows + 1] = { id = "second", titleId = "tag.second", choices = seconds }

    local crews = {
        noneChoice("crew", crewIndex == 0, function()
            self:setCrew(0)
        end),
    }
    for index = 1, #Fleet.CREW_NAMES do
        crews[#crews + 1] = {
            key = "crew:" .. index,
            stringId = "crew.name." .. index,
            selected = crewIndex == index,
            apply = function()
                self:setCrew(index)
            end,
        }
    end
    rows[#rows + 1] = { id = "crew", titleId = "tag.crew", choices = crews }
    return rows
end

-- Rows are kept whole and fill a page from the top; a row that no longer fits starts the next.
-- A row taller than a page is cut into pieces of a page each. Each piece is { row, from, to,
-- line }: the choices it holds and the line it starts on.
local function pack(rows, perLine, maxLines)
    local pages = { {} }
    local used = 0
    for _, row in ipairs(rows) do
        local perPiece = perLine * maxLines
        for from = 1, #row.choices, perPiece do
            local to = math.min(#row.choices, from + perPiece - 1)
            local lines = math.ceil((to - from + 1) / perLine)
            if used > 0 and used + lines > maxLines then
                pages[#pages + 1] = {}
                used = 0
            end
            local page = pages[#pages]
            page[#page + 1] = { row = row, from = from, to = to, line = used }
            used = used + lines
        end
    end
    return pages
end

-- A colour choice shows the colour as a badge, with the colour word beside it.
local function paintColourChoice(self, painter, rect, choice, s, text)
    local hover = self.hoverKey == choice.key
    painter:button(rect, { accent = choice.selected, hover = hover })
    local pad = PAD * 2 * s
    local badge = BADGE * s
    painter:badge(
        rect.x + pad,
        rect.y + (rect.h - badge) / 2,
        badge,
        choice.badgeShape,
        choice.badgeColour
    )
    local area = {
        x = rect.x + pad + badge + PAD * s,
        y = rect.y,
        w = rect.w - 2 * pad - badge - PAD * s,
        h = rect.h,
    }
    local textColour = choice.selected and "textOnAccent" or "text"
    painter:label(area, text, Taca.Theme.SIZES.label * s, textColour, "left", choice.selected)
end

local function paintChoice(self, painter, rect, choice, s)
    local text = Taca.Strings.label(choice.stringId)
    local described = { stringId = choice.stringId, args = {} }
    ViewKit.add(self, rect, choice.key, text, described, choice.apply)
    if choice.badgeColour ~= nil then
        paintColourChoice(self, painter, rect, choice, s, text)
    else
        local sizePx = choice.icon ~= nil and Taca.Theme.SIZES.small * s or nil
        painter:button(rect, {
            icon = choice.icon,
            text = text,
            sizePx = sizePx,
            accent = choice.selected,
            hover = self.hoverKey == choice.key,
        })
    end
    if choice.selected then
        painter:outline(rect, 6 * s, "focus")
        local mark = MARK * s
        painter:icon(
            Taca.Theme.STATE_MARKS.selected,
            rect.x + rect.w - mark - 6 * s,
            rect.y + 6 * s,
            mark,
            "textOnAccent"
        )
    end
end

function TagEditor:draw(painter, area, s)
    ViewKit.reset(self)
    painter:panel(area)
    local sizes = Taca.Theme.SIZES
    local pad = PAD * s
    local gap = GAP * s
    local lineH = BUTTON_H * s

    local name = self.services.fleet:displayName({ id = self.vehicleId, name = self.vehicleName })
    local previewText = Taca.Strings.label("tag.preview", { name = name })
    local preview = { x = area.x + pad, y = area.y, w = area.w - 2 * pad, h = PREVIEW_H * s }
    painter:label(preview, previewText, sizes.card * s, "text", "left", true)
    local previewTarget = { stringId = "tag.preview", args = { name = name } }
    ViewKit.add(self, preview, "preview", previewText, previewTarget, nil)

    local barY = area.y + area.h - lineH
    local rowsTop = area.y + (PREVIEW_H + PAD) * s
    local rowsBottom = barY - BAR_GAP * s
    local choicesX = area.x + (LABEL_W + 2 * PAD) * s
    local choiceW = CHOICE_W * s
    local perLine = ViewKit.fitCount(area.x + area.w - pad - choicesX, choiceW, gap)
    local maxLines = ViewKit.fitCount(rowsBottom - rowsTop, lineH, gap)
    local pages = pack(self:rows(), perLine, maxLines)
    self.page = Taca.Util.clamp(self.page, 1, #pages)

    for _, placed in ipairs(pages[self.page]) do
        local row = placed.row
        local top = rowsTop + placed.line * (lineH + gap)
        local labelRect = { x = area.x + pad, y = top, w = LABEL_W * s, h = lineH }
        local labelText = Taca.Strings.label(row.titleId)
        painter:label(labelRect, labelText, sizes.label * s, "text", "left", true)
        local rowTarget = { stringId = row.titleId, args = {} }
        ViewKit.add(self, labelRect, "row:" .. row.id, labelText, rowTarget, nil)
        for index = placed.from, placed.to do
            local column = (index - placed.from) % perLine
            local line = math.floor((index - placed.from) / perLine)
            local rect = {
                x = choicesX + column * (choiceW + gap),
                y = top + line * (lineH + gap),
                w = choiceW,
                h = lineH,
            }
            paintChoice(self, painter, rect, row.choices[index], s)
        end
    end

    local barW = math.min(BAR_W * s, (area.w - 2 * pad - 2 * gap) / 3)
    local clearRect = { x = area.x + pad, y = barY, w = barW, h = lineH }
    ViewKit.button(self, painter, clearRect, "clear", "tag.clear", function()
        self.services.fleet:clearTag(self.vehicleId)
        self.first = 0
    end, {})

    if #pages > 1 then
        local moreRect = { x = area.x + (area.w - barW) / 2, y = barY, w = barW, h = lineH }
        local pageCount = #pages
        ViewKit.pageButton(
            self,
            painter,
            moreRect,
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

    local doneRect = { x = area.x + area.w - pad - barW, y = barY, w = barW, h = lineH }
    ViewKit.button(self, painter, doneRect, "done", "ui.done", function()
        return "done"
    end, { accent = true })
end

TagEditor.pointer = ViewKit.pointer
TagEditor.describeAt = ViewKit.describeAt

-- Returns "done" when the player is finished, otherwise nil.
TagEditor.click = ViewKit.click

Taca.TagEditor = TagEditor
