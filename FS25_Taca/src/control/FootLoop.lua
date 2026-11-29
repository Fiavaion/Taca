-- Runs every frame on foot: the walk latch moves the player with no key held (CTL-7). The
-- mouse always turns the player on foot, so pace is the only thing to push.

local FootLoop = {}
FootLoop.__index = FootLoop

function FootLoop.new(services)
    local self = setmetatable({}, FootLoop)
    self.services = services
    self.walking = false
    return self
end

function FootLoop:update(state)
    local services = self.services
    if state.context ~= "foot" then
        -- Getting into a vehicle ends the walk; getting out later must not resume it, so the
        -- last walk the player port was given is cleared too.
        services.pace:stop()
        if self.walking then
            services.ports.player.setWalk(0, false)
            self.walking = false
        end
        return
    end

    -- Under a full-screen overlay the player cannot see where they are going, so they stand.
    local overlay = state.overlay
    local blind = overlay ~= nil and overlay ~= "wheel"
    local forward, run = services.pace:output()
    if forward ~= 0 and not blind then
        services.ports.player.setWalk(forward, run)
        self.walking = true
    elseif self.walking then
        services.ports.player.setWalk(0, false)
        self.walking = false
    end
end

Taca.FootLoop = FootLoop
