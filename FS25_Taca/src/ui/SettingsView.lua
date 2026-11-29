-- The settings overlay (CFG-1, CFG-3, CFG-6). One page per settings group, chosen with large
-- tabs. Every setting is a discrete choice: a Less and a More button step through its
-- choices, and a yes/no setting is one toggle. Nothing is typed and nothing is dragged.
-- "Restore defaults" asks once, in this same view, before it does anything.

local SettingsView = {}
SettingsView.__index = SettingsView
SettingsView.usesCursor = true

local ViewKit = Taca.ViewKit

-- Layout at 100%, in reference pixels. A scale above 100% makes everything larger and the
-- rows per page fewer; the Less / value / More cluster takes at most CLUSTER_MAX of a row so
-- the setting's name keeps room.
local TABS_Y = ViewKit.BODY_TOP
local TAB_GAP = 12
local ROW_H = 96
local ROW_GAP = 10
local ROWS_GAP = 12
local BAR_GAP = 12
local BAR_W = 520
local STEP_W = 220
local VALUE_W = 460
local STEP_GAP = 16
local CLUSTER_W = 2 * STEP_W + VALUE_W + 2 * STEP_GAP
local CLUSTER_MAX = 0.62
local PAD = 16
local CONFIRM_W = 900
local CONFIRM_TOP = TABS_Y + 120
local CONFIRM_H = 320
-- The confirmation is the tallest page, so it sets the scale limit; it also leaves room for two
-- rows of tabs and a row of settings.
local MIN_H = CONFIRM_TOP + CONFIRM_H

function SettingsView.new(services)
    local self = setmetatable({}, SettingsView)
    self.services = services
    self.painter = Taca.Draw.new(services.ports.render)
    self.groups = Taca.SettingsSchema.groups()
    self.group = 1
    self.page = 1
    self.confirming = false
    self.hoverKey = nil
    ViewKit.reset(self)
    return self
end

function SettingsView:onOpen()
    self.group = 1
    self.page = 1
    self.confirming = false
    self.hoverKey = nil
    ViewKit.reset(self)
end

function SettingsView:step(key, direction)
    local settings = self.services.settings
    local value = Taca.SettingsSchema.next(key, settings:get(key), direction)
    settings:set(key, value)
end

function SettingsView:restoreDefaults()
    local defaults = Taca.SettingsSchema.defaults()
    for _, key in ipairs(Taca.Util.sortedKeys(defaults)) do
        self.services.settings:set(key, defaults[key])
    end
    self.confirming = false
    ViewKit.reset(self)
end

-- The value in words: a label from the string table when the setting has one.
local function valueText(def, value)
    local schema = Taca.SettingsSchema
    local index = schema.choiceIndex(def.key, value)
    local labelId = index ~= nil and schema.choiceLabelId(def.key, index) or nil
    if labelId ~= nil then
        return Taca.Strings.label(labelId), labelId
    end
    return tostring(value), def.stringId
end

-- A button at the end of its range has no action: it is drawn disabled and does nothing.
local function stepAction(self, def, direction, blocked)
    if blocked then
        return nil
    end
    return function()
        self:step(def.key, direction)
        ViewKit.reset(self)
    end
end

local function paintRow(self, def, rect, s)
    local painter = self.painter
    local settings = self.services.settings
    local value = settings:get(def.key)
    painter:panel(rect)

    -- Widths of the cluster scale with the text but never take more than their share of the row.
    local k = math.min(s, rect.w * CLUSTER_MAX / CLUSTER_W)
    local labelText = Taca.Strings.label(def.stringId)
    local labelRect = {
        x = rect.x + PAD * s,
        y = rect.y,
        w = rect.w - CLUSTER_W * k - 3 * PAD * s,
        h = rect.h,
    }
    painter:label(labelRect, labelText, Taca.Theme.SIZES.card * s, "text", "left", true)
    local labelTarget = { stringId = def.stringId, args = {} }
    ViewKit.add(self, labelRect, "label:" .. def.key, labelText, labelTarget, nil)

    local clusterX = rect.x + rect.w - CLUSTER_W * k - PAD * s
    if def.kind == "bool" then
        local toggle = { x = clusterX, y = rect.y, w = CLUSTER_W * k, h = rect.h }
        local stringId = value == true and "settings.on" or "settings.off"
        local key = "toggle:" .. def.key
        ViewKit.button(self, painter, toggle, key, stringId, function()
            self:step(def.key, 1)
            ViewKit.reset(self)
        end, {
            icon = value == true and Taca.Theme.STATE_MARKS.selected or nil,
            accent = value == true,
        })
        return
    end

    local index = Taca.SettingsSchema.choiceIndex(def.key, value)
    local atStart = index == 1
    local atEnd = index == #def.choices
    local less = { x = clusterX, y = rect.y, w = STEP_W * k, h = rect.h }
    local lessAction = stepAction(self, def, -1, atStart)
    ViewKit.button(self, painter, less, "less:" .. def.key, "settings.less", lessAction, {
        disabled = atStart,
    })

    local text, describedId = valueText(def, value)
    local valueRect = {
        x = clusterX + (STEP_W + STEP_GAP) * k,
        y = rect.y,
        w = VALUE_W * k,
        h = rect.h,
    }
    painter:label(valueRect, text, Taca.Theme.SIZES.card * s, "text", "center", true)
    local valueTarget = { stringId = describedId, args = {} }
    ViewKit.add(self, valueRect, "value:" .. def.key, text, valueTarget, nil)

    local more = {
        x = clusterX + (STEP_W + VALUE_W + 2 * STEP_GAP) * k,
        y = rect.y,
        w = STEP_W * k,
        h = rect.h,
    }
    local moreAction = stepAction(self, def, 1, atEnd)
    ViewKit.button(self, painter, more, "more:" .. def.key, "settings.more", moreAction, {
        disabled = atEnd,
    })
end

-- The tabs share the width equally, in as few rows as show every name in full. Returns the y
-- below them.
function SettingsView:paintTabs(frame)
    local painter = self.painter
    local s, sx = frame.s, frame.sx
    local count = #self.groups
    local sizePx = Taca.Theme.SIZES.small * s
    local need = 0
    for _, group in ipairs(self.groups) do
        local text = Taca.Strings.label("settings.group." .. group)
        local opts = { icon = true, accent = true, text = text, sizePx = sizePx }
        need = math.max(need, painter:buttonWidth(ROW_H * s, opts))
    end
    local gap = TAB_GAP * sx
    local rows = math.ceil(count / ViewKit.fitCount(frame.w, need, gap, count))
    local perRow = math.ceil(count / rows)
    local tabW = (frame.w - (perRow - 1) * gap) / perRow
    local top = frame.y + TABS_Y * s
    for index, group in ipairs(self.groups) do
        local row = math.floor((index - 1) / perRow)
        local rect = {
            x = frame.x + ((index - 1) % perRow) * (tabW + gap),
            y = top + row * (ROW_H + TAB_GAP) * s,
            w = tabW,
            h = ROW_H * s,
        }
        local current = index == self.group
        local key = "tab:" .. group
        ViewKit.button(self, painter, rect, key, "settings.group." .. group, function()
            self.group = index
            self.page = 1
            ViewKit.reset(self)
        end, {
            icon = current and Taca.Theme.STATE_MARKS.selected or nil,
            accent = current,
            sizePx = sizePx,
        })
    end
    return top + rows * ROW_H * s + (rows - 1) * TAB_GAP * s
end

function SettingsView:paintRows(frame, tabsBottom)
    local painter = self.painter
    local s = frame.s
    local defs = Taca.SettingsSchema.byGroup(self.groups[self.group])
    local top = tabsBottom + ROWS_GAP * s
    local barY = frame.bottom - ROW_H * s
    local perPage = ViewKit.fitCount(barY - BAR_GAP * s - top, ROW_H * s, ROW_GAP * s)
    local pageCount = math.max(1, math.ceil(#defs / perPage))
    self.page = Taca.Util.clamp(self.page, 1, pageCount)

    local first = (self.page - 1) * perPage
    for index = 1, perPage do
        local def = defs[first + index]
        if def ~= nil then
            local rect = {
                x = frame.x,
                y = top + (index - 1) * (ROW_H + ROW_GAP) * s,
                w = frame.w,
                h = ROW_H * s,
            }
            paintRow(self, def, rect, s)
        end
    end

    local barW = math.min(BAR_W * s, frame.w / 2 - BAR_GAP * s)
    local restore = { x = frame.x, y = barY, w = barW, h = ROW_H * s }
    ViewKit.button(self, painter, restore, "restore", "settings.restore", function()
        self.confirming = true
        ViewKit.reset(self)
    end, {})
    if pageCount > 1 then
        local more = { x = frame.x + frame.w - barW, y = barY, w = barW, h = ROW_H * s }
        local key = "page"
        ViewKit.pageButton(
            self,
            painter,
            more,
            key,
            "settings.pageMore",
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

-- The one confirmation step for "Restore defaults", drawn in place of the page.
function SettingsView:paintConfirm(frame)
    local painter = self.painter
    local s = frame.s
    local width = math.min(CONFIRM_W * s, frame.w)
    local card = {
        x = frame.x + (frame.w - width) / 2,
        y = frame.y + CONFIRM_TOP * s,
        w = width,
        h = CONFIRM_H * s,
    }
    painter:panel(card)
    local text = Taca.Strings.label("settings.restore.confirm")
    local question = { x = card.x + 24 * s, y = card.y + 24 * s, w = card.w - 48 * s, h = 80 * s }
    painter:label(question, text, Taca.Theme.SIZES.title * s, "text", "left", true)
    local described = { stringId = "settings.restore.confirm", args = {} }
    ViewKit.add(self, question, "confirm", text, described, nil)
    local buttonW = (card.w - 72 * s) / 2
    local row = card.y + card.h - 24 * s - ROW_H * s
    local yes = { x = card.x + 24 * s, y = row, w = buttonW, h = ROW_H * s }
    ViewKit.button(self, painter, yes, "yes", "ui.yes", function()
        self:restoreDefaults()
    end, { accent = true })
    local no = { x = card.x + 48 * s + buttonW, y = row, w = buttonW, h = ROW_H * s }
    ViewKit.button(self, painter, no, "no", "ui.no", function()
        self.confirming = false
        ViewKit.reset(self)
    end, {})
end

function SettingsView:draw()
    local painter = self.painter
    ViewKit.reset(self)
    local frame = ViewKit.frame(painter, self.services.settings:get("ui.scalePct"), MIN_H)
    ViewKit.header(self, painter, frame, "settings.title")

    if self.confirming then
        self:paintConfirm(frame)
        return
    end
    self:paintRows(frame, self:paintTabs(frame))
end

SettingsView.pointer = ViewKit.pointer
SettingsView.click = ViewKit.click
SettingsView.describeAt = ViewKit.describeAt

Taca.SettingsView = SettingsView
