-- The Action Wheel (ACT-1..6, CTL-3): large icons in fixed slices around a centre. The player
-- points in a direction and clicks once; the distance of the pointer does not matter. The
-- pointer is a virtual one fed by mouse movement, so the wheel needs no cursor, never pauses
-- and the vehicle keeps its steering angle and speed underneath (ACT-6).

local ActionWheel = {}
ActionWheel.__index = ActionWheel

local GAP = 16
local REASON_W = 640
local POINTER_SIZE = 24
-- The virtual pointer may travel this far past the drawn tile centres.
local TRAVEL = 1.2

function ActionWheel.new(services)
    local self = setmetatable({}, ActionWheel)
    self.services = services
    self.canvas = Taca.Draw.new(services.ports.render)
    self.usesCursor = false
    self.context = "foot"
    self.ringIndex = 1
    self.sliceList = {}
    self.px = 0
    self.py = 0
    self.selected = nil
    return self
end

local function contextOf(state)
    return state.context == "vehicle" and "vehicle" or "foot"
end

-- Centre, scale and distances for the current screen and `ui.scalePct`. The block that must
-- fit is the tile ring plus the reason line under it. It is the same for every ring, so the
-- wheel never shifts when "More" switches rings.
function ActionWheel:metrics()
    local sizes = Taca.Theme.SIZES
    local above = sizes.wheelRadius + sizes.wheelTile / 2
    local below = sizes.wheelRadius + sizes.wheelTile * 0.75
    local neededH = above + below + GAP + sizes.indicatorH
    local requested = self.services.settings:get("ui.scalePct") or 100
    local scale = self.canvas:fitScale(requested, 2 * above, neededH, GAP)
    local screenW, screenH = self.canvas:screen()
    return {
        scale = scale,
        cx = screenW / 2,
        cy = screenH / 2 - (neededH / 2 - above) * scale,
        radius = sizes.wheelRadius * scale,
        tile = sizes.wheelTile * scale,
        dead = sizes.wheelDeadRadius * scale,
        travel = sizes.wheelRadius * scale * TRAVEL,
        reasonY = (below + GAP) * scale,
    }
end

function ActionWheel:reselect()
    self.selected = Taca.WheelLayout.sliceAt(self.px, self.py, self.sliceList, self:metrics().dead)
end

function ActionWheel:loadRing(index)
    self.ringIndex = index
    self.sliceList = Taca.WheelConfig.ring(self.context, index) or {}
    self:reselect()
end

function ActionWheel:onOpen(params, state)
    self.context = contextOf(state)
    self.px = 0
    self.py = 0
    self:loadRing(1)
end

function ActionWheel:update(dtMs, state)
    if contextOf(state) ~= self.context then
        self.services.overlays:close()
        return
    end
    local dx, dy = self.services.ports.input.mouseDelta()
    local screenW, screenH = self.canvas:screen()
    local x = self.px + (dx or 0) * screenW
    local y = self.py + (dy or 0) * screenH
    local travel = self:metrics().travel
    local distance = math.sqrt(x * x + y * y)
    if distance > travel then
        x = x * travel / distance
        y = y * travel / distance
    end
    self.px = x
    self.py = y
    self:reselect()
end

-- The wheel.more command calls this. The pointer stays where it is.
function ActionWheel:nextRing()
    self:loadRing(Taca.WheelConfig.nextRing(self.context, self.ringIndex))
end

function ActionWheel:click(x, y, state)
    local slice = self.sliceList[self.selected]
    if slice == nil then
        self.services.overlays:close()
        return
    end
    local services = self.services
    if slice.id == "wheel.more" then
        services.dispatch(slice.id, {}, "wheel")
        return
    end
    if not services.registry:canRun(slice.id, state) then
        return
    end
    services.overlays:close()
    services.dispatch(slice.id, {}, "wheel")
end

function ActionWheel:iconOf(id)
    local def = self.services.registry:get(id)
    if def ~= nil then
        return def.icon
    end
    return (string.gsub(id, "%.", "_"))
end

function ActionWheel:draw(state)
    local canvas = self.canvas
    local sizes = Taca.Theme.SIZES
    local m = self:metrics()
    local label = Taca.Strings.label
    local textSize = sizes.small * m.scale
    local tiles = Taca.WheelLayout.tiles(m.cx, m.cy, self.sliceList, m.radius, m.tile)
    if tiles == nil then
        return
    end

    local lineText = label("ui.hint.wheel")
    for index = 1, #self.sliceList do
        local id = self.sliceList[index].id
        local runnable, reason = self.services.registry:canRun(id, state)
        local text = label("cmd." .. id)
        canvas:tile(tiles[index], {
            icon = self:iconOf(id),
            text = text,
            sizePx = textSize,
            hover = index == self.selected,
            disabled = not runnable,
        })
        if index == self.selected then
            lineText = runnable and text or label(Taca.Reasons.stringId(reason))
        end
    end

    local hub = Taca.Layout.rect(m.cx - m.dead, m.cy - m.dead, 2 * m.dead, 2 * m.dead)
    canvas:tile(hub, {
        icon = "cancel",
        text = label("ui.cancel"),
        sizePx = textSize,
        hover = self.selected == nil,
    })

    local line = Taca.Layout.rect(
        m.cx - REASON_W * m.scale / 2,
        m.cy + m.reasonY,
        REASON_W * m.scale,
        sizes.indicatorH * m.scale
    )
    canvas:panel(line)
    canvas:label(
        Taca.Layout.inset(line, sizes.padding * m.scale / 2),
        lineText,
        sizes.label * m.scale,
        "text",
        "center",
        true
    )

    local dot = POINTER_SIZE * m.scale
    local dotRect = Taca.Layout.rect(m.cx + self.px - dot / 2, m.cy + self.py - dot / 2, dot, dot)
    canvas:fill(dotRect, "focus")
    canvas:outline(dotRect, 3, "textOnAccent")
end

function ActionWheel:describeAt()
    local slice = self.sliceList[self.selected]
    if slice == nil then
        return nil
    end
    return { stringId = "cmd." .. slice.id }
end

Taca.ActionWheel = ActionWheel
