-- Pace on foot (CTL-7), mirroring SpeedSetpoint: the wheel steps through back, stop, walk, run.

local WalkPace = {}
WalkPace.__index = WalkPace

local BACK, RUN = -1, 2
local NAMES = { [-1] = "back", [0] = "stop", [1] = "walk", [2] = "run" }

function WalkPace.new()
    local self = setmetatable({}, WalkPace)
    self.current = 0
    return self
end

function WalkPace:step(delta)
    self.current = Taca.Util.clamp(self.current + Taca.Util.sign(delta), BACK, RUN)
end

function WalkPace:stop()
    self.current = 0
end

function WalkPace:level()
    return self.current
end

-- Returns forward (-1, 0 or 1) and whether to run (only at level 2).
function WalkPace:output()
    return Taca.Util.clamp(self.current, -1, 1), self.current == RUN
end

function WalkPace:name()
    return NAMES[self.current]
end

Taca.WalkPace = WalkPace
