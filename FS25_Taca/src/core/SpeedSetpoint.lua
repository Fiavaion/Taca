-- Speed by mouse wheel (CTL-2): a setpoint on a signed line, negative = reverse. The vehicle
-- holds it with no input held. Stop is always reachable (CTL-3).

local SpeedSetpoint = {}
SpeedSetpoint.__index = SpeedSetpoint

-- Guards float error when a value sits on a step multiple.
local EPSILON = 1e-9

function SpeedSetpoint.new(options)
    local self = setmetatable({}, SpeedSetpoint)
    self.stepKph = (options and options.stepKph) or 5
    self.maxKph = (options and options.maxKph) or 50
    self.reverseMaxKph = (options and options.reverseMaxKph) or 15
    self.value = 0
    return self
end

function SpeedSetpoint:clampValue(value)
    return Taca.Util.clamp(value, -self.reverseMaxKph, self.maxKph)
end

-- Moves to the adjacent step multiple; a limit that is not a multiple is still reachable
-- because the result is clamped.
function SpeedSetpoint:step(delta)
    local direction = Taca.Util.sign(delta)
    if direction == 0 then
        return
    end
    local units = self.value / self.stepKph
    local nextUnits
    if direction > 0 then
        nextUnits = math.floor(units + EPSILON) + 1
    else
        nextUnits = math.ceil(units - EPSILON) - 1
    end
    self.value = self:clampValue(nextUnits * self.stepKph)
end

function SpeedSetpoint:stop()
    self.value = 0
end

function SpeedSetpoint:set(kph, direction)
    local sign = direction == -1 and -1 or 1
    self.value = self:clampValue(sign * math.max(kph, 0))
end

function SpeedSetpoint:setLimits(maxKph, reverseMaxKph)
    self.maxKph = maxKph or self.maxKph
    self.reverseMaxKph = reverseMaxKph or self.reverseMaxKph
    self.value = self:clampValue(self.value)
end

function SpeedSetpoint:setStep(stepKph)
    if type(stepKph) == "number" and stepKph > 0 then
        self.stepKph = stepKph
    end
end

-- CTL-5: lookFactor slows the vehicle while the player looks around.
function SpeedSetpoint:target(lookFactor)
    local factor = Taca.Util.clamp(lookFactor or 1, 0, 1)
    return math.abs(self.value) * factor, Taca.Util.sign(self.value)
end

function SpeedSetpoint:signedKph()
    return self.value
end

-- Whole steps reached, counted from zero and truncated toward zero.
function SpeedSetpoint:index()
    local units = self.value / self.stepKph
    if units >= 0 then
        return math.floor(units + EPSILON)
    end
    return -math.floor(-units + EPSILON)
end

Taca.SpeedSetpoint = SpeedSetpoint
