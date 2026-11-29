-- Runs every frame in a vehicle: turns mouse movement into steering (CTL-1), holds the speed
-- setpoint (CTL-2), and decides whether the mouse looks, steers or moves a tool (CTL-4, CTL-8).
-- Everything it does goes through `ports`; the maths lives in the core models.

local DriveLoop = {}
DriveLoop.__index = DriveLoop

-- Below this the vehicle counts as stopped and Taca lets go of the brake.
local STOPPED_KPH = 0.5
-- Reverse is for manoeuvring, so its top speed is capped whatever the vehicle can do.
local REVERSE_LIMIT_KPH = 15
local DEFAULT_MAX_KPH = 50

function DriveLoop.new(services)
    local self = setmetatable({}, DriveLoop)
    self.services = services
    self.vehicleId = nil
    self.lookEnabled = nil
    self.zoomEnabled = nil
    self.braking = false
    self.steerCfg = {}
    self.lookFactor = 1
    self:readSettings()
    services.settings:onChange(function()
        self:readSettings()
    end)
    return self
end

-- CTL-11: steering feel comes from the settings, read once per change, not per frame.
function DriveLoop:readSettings()
    local settings = self.services.settings
    self.steerCfg.sensitivity = settings:get("steer.sensitivity")
    self.steerCfg.deadZone = settings:get("steer.deadZone")
    self.steerCfg.speedReduce = settings:get("steer.speedReduce")
    self.steerCfg.autoCentre = settings:get("steer.autoCentre")
    self.lookFactor = settings:get("look.slowPct") / 100
end

-- The camera port is only told when the answer changes.
function DriveLoop:setLook(enabled)
    if enabled ~= self.lookEnabled then
        self.lookEnabled = enabled
        self.services.ports.camera.setLookEnabled(enabled)
    end
end

function DriveLoop:setZoom(enabled)
    if enabled ~= self.zoomEnabled then
        self.zoomEnabled = enabled
        self.services.ports.camera.setZoomEnabled(enabled)
    end
end

-- A different vehicle starts from rest: wheels straight, setpoint zero, drive mode.
function DriveLoop:enter(vehicle)
    local services = self.services
    self.vehicleId = vehicle.id
    self.braking = false
    services.steering:reset()
    services.speed:stop()
    local maxKph = type(vehicle.maxKph) == "number" and vehicle.maxKph or DEFAULT_MAX_KPH
    services.speed:setLimits(maxKph, math.min(REVERSE_LIMIT_KPH, maxKph))
    if services.modes:mode() == "tool" then
        services.modes:setMode("drive")
    end
end

-- On foot the game has its camera and mouse wheel back.
function DriveLoop:leave()
    if self.vehicleId == nil then
        return
    end
    self.vehicleId = nil
    self.braking = false
    self.services.steering:reset()
    self.services.speed:stop()
    self:setLook(true)
    self:setZoom(true)
end

function DriveLoop:update(dtMs, state)
    local vehicle = state.vehicle
    if vehicle == nil then
        self:leave()
        return
    end
    if vehicle.id ~= self.vehicleId then
        self:enter(vehicle)
    end

    local services = self.services
    local ports = services.ports
    local modes = services.modes
    local free = state.overlay == nil
    local dx, dy = ports.input.mouseDelta()
    if free then
        modes:update(dtMs, dx ~= 0 or dy ~= 0)
    end
    local mode = modes:mode()
    local assist = vehicle.assistActive == true

    if vehicle.workerActive then
        -- A worker drives: Taca steers nothing and sets no speed, and the mouse is free. The
        -- setpoint is cleared so the vehicle stands still when the worker stops.
        services.steering:reset()
        services.speed:stop()
        self.braking = false
        self:setLook(free)
        self:setZoom(true)
        return
    end

    self:setLook(free and (mode == "look" or assist))
    self:setZoom(false)

    if assist then
        -- CTL-13: the steering assist has the wheel; mouse X is ignored until it is off.
        services.steering:reset()
    else
        if modes:steersWithMouse(false) then
            services.steering:update(dx, dtMs, vehicle.speedKph or 0, self.steerCfg)
        end
        -- Sent every frame, also while looking or under an overlay, so the angle holds
        -- (CTL-4, ACT-6).
        ports.vehicle.setSteer(services.steering:axis())
    end

    if free and mode == "tool" then
        local x, y = services.toolAxes:output(dx, dy)
        ports.vehicle.setToolAxes(x, y, services.toolAxes:pair())
    end

    -- CTL-5: looking around slows the vehicle, unless the assist is steering.
    local factor = (mode == "look" and not assist) and self.lookFactor or 1
    local kph, direction = services.speed:target(factor)
    if kph > 0 then
        self.braking = true
        ports.vehicle.setTargetSpeed(kph, direction)
    elseif self.braking then
        -- Setpoint zero: brake to a halt, then hand the pedals back to the game.
        ports.vehicle.setTargetSpeed(0, 1)
        if math.abs(vehicle.speedKph or 0) < STOPPED_KPH then
            self.braking = false
        end
    end
end

Taca.DriveLoop = DriveLoop
