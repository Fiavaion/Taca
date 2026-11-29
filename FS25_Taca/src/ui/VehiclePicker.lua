-- The vehicle picker overlay (FLT-2, FLT-4): a grid of large vehicle tiles, six to a page at
-- 100% and fewer at a large UI scale (CFG-3), with a "More" button for the rest. Each tile has
-- three big targets: the tile itself (go there), a Favourite toggle and a Tag button. Tagging
-- switches this same view to the tag editor for that vehicle; its "Done" brings the grid back.
-- Like the Farm Board it does all its work in draw(), click() and pointer().

local VehiclePicker = {}
VehiclePicker.__index = VehiclePicker
VehiclePicker.usesCursor = true

local ViewKit = Taca.ViewKit

-- Layout at 100%, in reference pixels. A tile is never smaller than TILE_MIN_W x TILE_MIN_H;
-- the grid has as many columns and rows of them as fit, and the tiles share what is left.
-- The tag editor needs less height than one row of tiles, so the tiles set the scale limit.
local MAX_COLUMNS = 3
local MAX_ROWS = 2
local TILE_MIN_W = 560
local TILE_MIN_H = 340
local TILE_GAP = 16
local GRID_GAP = 12
local BAR_W = 420
local PAD = 10
local ICON = 72
local LINE_H = 32

local function buttonH(s)
    return Taca.Theme.SIZES.buttonMinH * s
end

function VehiclePicker.new(services)
    local self = setmetatable({}, VehiclePicker)
    self.services = services
    self.painter = Taca.Draw.new(services.ports.render)
    self.editor = Taca.TagEditor.new(services)
    self.page = 1
    self.editing = nil
    self.hoverKey = nil
    ViewKit.reset(self)
    return self
end

-- `params.edit` (a vehicle id) opens straight into the tag editor for that vehicle.
function VehiclePicker:onOpen(params)
    self.page = 1
    self.editing = nil
    self.hoverKey = nil
    ViewKit.reset(self)
    if params ~= nil and params.edit ~= nil then
        self:edit(params.edit)
    end
end

function VehiclePicker:edit(vehicleId)
    local name = nil
    for _, vehicle in ipairs(self.services.vehicles()) do
        if vehicle.id == vehicleId then
            name = vehicle.name
        end
    end
    self.editing = vehicleId
    self.editor:begin(vehicleId, name)
    ViewKit.reset(self)
end

function VehiclePicker:enter(vehicleId)
    self.services.overlays:close()
    self.services.dispatch("fleet.enter", { id = vehicleId }, "board")
    ViewKit.reset(self)
end

-- A line of text with a small mark in front of it.
local function paintStatus(self, rect, iconId, stringId, s, args)
    local painter = self.painter
    local size = Taca.Theme.SIZES.label * s
    painter:icon(iconId, rect.x, rect.y + (rect.h - size) / 2, size, "text")
    local text = { x = rect.x + size + 8 * s, y = rect.y, w = rect.w - size - 8 * s, h = rect.h }
    painter:label(text, Taca.Strings.label(stringId, args), size, "text", "left", false)
end

local function paintTile(self, card, rect, s)
    local painter = self.painter
    local pad = PAD * s
    local height = buttonH(s)
    painter:fill(rect, "card")

    local bodyKey = "tile:" .. card.id
    local body = { x = rect.x, y = rect.y, w = rect.w, h = rect.h - height - 2 * pad }
    if self.hoverKey == bodyKey then
        painter:fill(body, "cardHover")
        painter:outline(body, 6, "focus")
    end
    local enter = { stringId = "cmd.fleet.enter", args = {} }
    ViewKit.add(self, body, bodyKey, card.name, enter, function()
        self:enter(card.id)
    end)

    local icon = ICON * s
    painter:icon(card.icon, body.x + pad, body.y + pad, icon, "text")
    local right = body.x + pad + icon + pad
    if card.shape ~= nil and card.colour ~= nil then
        painter:badge(right, body.y + pad, icon, card.shape, card.colour)
        right = right + icon + pad
    end
    if card.crewNameId ~= nil then
        local crew = { x = right, y = body.y + pad, w = body.x + body.w - pad - right, h = icon }
        painter:label(
            crew,
            Taca.Strings.label(card.crewNameId),
            Taca.Theme.SIZES.label * s,
            "textMuted",
            "left",
            false
        )
    end

    local inner = { x = body.x + pad, w = body.w - 2 * pad, h = LINE_H * s }
    local y = body.y + pad + icon + 6 * s
    painter:label(
        { x = inner.x, y = y, w = inner.w, h = 40 * s },
        card.name,
        Taca.Theme.SIZES.heading * s,
        "text",
        "left",
        true
    )
    y = y + 40 * s
    if card.fuelPct ~= nil then
        local fuel = Taca.Strings.label("picker.fuel", { pct = math.floor(card.fuelPct + 0.5) })
        painter:label(
            { x = inner.x, y = y, w = inner.w, h = inner.h },
            fuel,
            Taca.Theme.SIZES.label * s,
            "text",
            "left",
            false
        )
    end
    y = y + inner.h
    if card.workerActive then
        local line = { x = inner.x, y = y, w = inner.w, h = inner.h }
        paintStatus(self, line, "worker", "picker.working", s)
    end
    y = y + inner.h
    if card.isCurrent then
        local here = { x = inner.x, y = y, w = inner.w, h = inner.h }
        paintStatus(self, here, Taca.Theme.STATE_MARKS.selected, "picker.here", s)
    end

    local half = (rect.w - 3 * pad) / 2
    local row = rect.y + rect.h - pad - height
    local favRect = { x = rect.x + pad, y = row, w = half, h = height }
    ViewKit.button(self, painter, favRect, "fav:" .. card.id, "fleet.favourite", function()
        self.services.fleet:toggleFavourite(card.id)
        ViewKit.reset(self)
    end, {
        icon = card.favourite and Taca.Theme.STATE_MARKS.selected or nil,
        accent = card.favourite,
    })
    local tagRect = { x = rect.x + 2 * pad + half, y = row, w = half, h = height }
    ViewKit.button(self, painter, tagRect, "tag:" .. card.id, "fleet.tag.title", function()
        self:edit(card.id)
    end, {})
end

function VehiclePicker:draw()
    local painter = self.painter
    ViewKit.reset(self)
    local minHeight = ViewKit.BODY_TOP + TILE_MIN_H + GRID_GAP + Taca.Theme.SIZES.buttonMinH
    local frame = ViewKit.frame(painter, self.services.settings:get("ui.scalePct"), minHeight)
    local titleId = self.editing ~= nil and "fleet.tag.title" or "picker.title"
    ViewKit.header(self, painter, frame, titleId)

    local top = frame.y + ViewKit.BODY_TOP * frame.s
    if self.editing ~= nil then
        local area = { x = frame.x, y = top, w = frame.w, h = frame.bottom - top }
        self.editor:draw(painter, area, frame.s)
        return
    end
    self:drawGrid(frame, top)
end

function VehiclePicker:drawGrid(frame, top)
    local painter = self.painter
    local services = self.services
    local s = frame.s
    local vehicles = services.vehicles()
    local cards = services.fleet:pickerCards(vehicles)

    local barY = frame.bottom - buttonH(s)
    local area = { x = frame.x, y = top, w = frame.w, h = barY - GRID_GAP * s - top }
    local gap = TILE_GAP * s
    local columns = ViewKit.fitCount(area.w, TILE_MIN_W * s, gap, MAX_COLUMNS)
    local rows = ViewKit.fitCount(area.h, TILE_MIN_H * s, gap, MAX_ROWS)
    local perPage = columns * rows
    local pageCount = math.max(1, math.ceil(#cards / perPage))
    self.page = Taca.Util.clamp(self.page, 1, pageCount)

    if #cards == 0 then
        painter:panel(area)
        local text = Taca.Strings.label("picker.empty")
        painter:label(
            { x = area.x + 24 * s, y = area.y, w = area.w - 48 * s, h = 96 * s },
            text,
            Taca.Theme.SIZES.heading * s,
            "text",
            "left",
            false
        )
        ViewKit.add(self, area, "empty", text, { stringId = "picker.empty", args = {} }, nil)
    end
    local cells = Taca.Layout.grid(area, columns, rows, gap)
    local first = (self.page - 1) * perPage
    for index = 1, perPage do
        local card = cards[first + index]
        if card ~= nil then
            paintTile(self, card, cells[index], s)
        end
    end

    local current = nil
    for _, card in ipairs(cards) do
        if card.isCurrent then
            current = card
        end
    end
    local nextId = current and services.fleet:nextInCrew(current.id, vehicles) or nil
    local barW = BAR_W * s
    if nextId ~= nil then
        local rect = { x = frame.x, y = barY, w = barW, h = buttonH(s) }
        ViewKit.button(self, painter, rect, "crew", "fleet.crew.next", function()
            self:enter(nextId)
        end, { accent = true })
    end
    if pageCount > 1 then
        local rect = { x = frame.x + frame.w - barW, y = barY, w = barW, h = buttonH(s) }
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

function VehiclePicker:pointer(x, y)
    ViewKit.pointer(self, x, y)
    if self.editing ~= nil then
        self.editor:pointer(x, y)
    end
end

function VehiclePicker:click(x, y)
    local target = ViewKit.targetAt(self, x, y)
    if target ~= nil then
        if target.action ~= nil then
            target.action()
        end
        return
    end
    if self.editing ~= nil and self.editor:click(x, y) == "done" then
        self.editing = nil
        ViewKit.reset(self)
    end
end

function VehiclePicker:describeAt(x, y)
    local target = ViewKit.targetAt(self, x, y)
    if target ~= nil then
        return target.describe
    end
    if self.editing ~= nil then
        return self.editor:describeAt(x, y)
    end
    return nil
end

Taca.VehiclePicker = VehiclePicker
