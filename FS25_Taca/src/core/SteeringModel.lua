-- Position-based steering (CTL-1): the axis is a held position, so the wheels keep their
-- angle when the mouse stops. Tuning is adjustable (CTL-11).

local SteeringModel = {}
SteeringModel.__index = SteeringModel

SteeringModel.DEFAULTS = {
    sensitivity = 2.0,
    deadZone = 0.0004,
    speedReduce = 0.5,
    autoCentre = 0,
}

-- Speed at and above which the full speed reduction applies.
local FULL_REDUCE_KPH = 40

function SteeringModel.new()
    local self = setmetatable({}, SteeringModel)
    self.value = 0
    return self
end

function SteeringModel:axis()
    return self.value
end

function SteeringModel:reset()
    self.value = 0
end

function SteeringModel:set(axis)
    self.value = Taca.Util.clamp(axis, -1, 1)
end

local function setting(cfg, key)
    local value = cfg and cfg[key]
    if value == nil then
        return SteeringModel.DEFAULTS[key]
    end
    return value
end

-- Mouse movement is already a distance, so only auto-centre depends on frame time.
function SteeringModel:update(dx, dtMs, speedKph, cfg)
    local deadZone = setting(cfg, "deadZone")
    if math.abs(dx) > deadZone then
        local speedFraction = Taca.Util.clamp(math.abs(speedKph) / FULL_REDUCE_KPH, 0, 1)
        local scale = 1 - setting(cfg, "speedReduce") * speedFraction
        self.value = Taca.Util.clamp(self.value + dx * setting(cfg, "sensitivity") * scale, -1, 1)
        return self.value
    end

    -- CTL-11: gentle auto-centre only while the mouse is still, and never past zero.
    local rate = setting(cfg, "autoCentre")
    if rate > 0 and self.value ~= 0 then
        local back = rate * dtMs / 1000
        if math.abs(self.value) <= back then
            self.value = 0
        else
            self.value = self.value - Taca.Util.sign(self.value) * back
        end
    end
    return self.value
end

Taca.SteeringModel = SteeringModel
