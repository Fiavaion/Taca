-- Tool mode (CTL-8): mouse X/Y drive a tool's axes with no button held; one click cycles
-- which pair of axes the mouse drives.

local ToolAxes = {}
ToolAxes.__index = ToolAxes

local DEFAULTS = { sensitivity = 60, deadZone = 0.0004 }

function ToolAxes.new()
    local self = setmetatable({}, ToolAxes)
    self.count = 0
    self.current = 0
    return self
end

function ToolAxes:setPairCount(n)
    self.count = math.max(math.floor(n), 0)
    if self.count == 0 then
        self.current = 0
    elseif self.current < 1 or self.current > self.count then
        self.current = 1
    end
end

function ToolAxes:pairCount()
    return self.count
end

function ToolAxes:pair()
    return self.current
end

function ToolAxes:next()
    if self.count > 0 then
        self.current = self.current % self.count + 1
    end
    return self.current
end

function ToolAxes:reset()
    self.current = self.count > 0 and 1 or 0
end

local function axisValue(d, sensitivity, deadZone)
    if math.abs(d) <= deadZone then
        return 0
    end
    return Taca.Util.clamp(d * sensitivity, -1, 1)
end

-- Positive dy (mouse moving down the screen) gives positive y.
function ToolAxes:output(dx, dy, cfg)
    if self.count == 0 then
        return 0, 0
    end
    local sensitivity = (cfg and cfg.sensitivity) or DEFAULTS.sensitivity
    local deadZone = (cfg and cfg.deadZone) or DEFAULTS.deadZone
    return axisValue(dx, sensitivity, deadZone), axisValue(dy, sensitivity, deadZone)
end

Taca.ToolAxes = ToolAxes
