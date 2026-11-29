-- Driving commands (PRD §4.1 "Vehicle"). None of them pushes a speed to the game: the drive
-- loop does that every frame from services.speed, so a command only moves the setpoint.

local VehicleCommands = {}

local function workerDriving(state)
    if state.vehicle.workerActive then
        return false, "worker_active"
    end
    return true
end

-- A setpoint step or set that starts the vehicle from standstill also starts its motor, so one
-- wheel turn is enough to drive off (CTL-2). A motor that will not start is not a failure here:
-- the setpoint is remembered and applies once it runs.
local function startMotorIfNeeded(state, services, ports)
    if services.speed:signedKph() == 0 and not state.vehicle.motorOn then
        ports.vehicle.setMotor(true)
    end
end

-- A toggle backed by one vehicle port and one snapshot field, confirmed by read-back (CMD-4).
local function portToggle(field, portName)
    return function(state, args, ports)
        local want = Taca.StateBuilder.wanted(args, state.vehicle[field] == true)
        if want == (state.vehicle[field] == true) then
            return false, "already"
        end
        local ok, reason = ports.vehicle[portName](want)
        if not ok then
            return false, reason
        end
        return Taca.StateBuilder.confirmVehicle(ports, field, want)
    end
end

local function speedStep(services, delta)
    return function(state, _, ports)
        startMotorIfNeeded(state, services, ports)
        local before = services.speed:signedKph()
        services.speed:step(delta)
        if services.speed:signedKph() == before then
            return false, "already"
        end
        return true
    end
end

function VehicleCommands.register(reg, services)
    reg:register({
        id = "vehicle.engine",
        group = "vehicle",
        icon = "engine",
        string = "cmd.vehicle.engine",
        context = "vehicle",
        canRun = workerDriving,
        run = portToggle("motorOn", "setMotor"),
    })

    -- CTL-3: Stop must always work, so it has no canRun and is never rate limited.
    reg:register({
        id = "vehicle.stop",
        group = "vehicle",
        icon = "stop",
        string = "cmd.vehicle.stop",
        context = "vehicle",
        repeatable = true,
        run = function(state, _, ports)
            services.speed:stop()
            local ok, reason = ports.vehicle.stop()
            if state.vehicle.workerActive then
                local stopped, why = ports.assist.setWorker(false)
                if ok and not stopped then
                    ok, reason = false, why
                end
            end
            return ok, reason
        end,
    })

    reg:register({
        id = "vehicle.speed.up",
        group = "vehicle",
        icon = "faster",
        string = "cmd.vehicle.speed.up",
        context = "vehicle",
        repeatable = true,
        canRun = workerDriving,
        run = speedStep(services, 1),
    })

    reg:register({
        id = "vehicle.speed.down",
        group = "vehicle",
        icon = "slower",
        string = "cmd.vehicle.speed.down",
        context = "vehicle",
        repeatable = true,
        canRun = workerDriving,
        run = speedStep(services, -1),
    })

    reg:register({
        id = "vehicle.speed.set",
        group = "vehicle",
        icon = "speed",
        string = "cmd.vehicle.speed.set",
        context = "vehicle",
        canRun = workerDriving,
        run = function(state, args, ports)
            -- written so that NaN and infinity are refused along with a negative speed
            if type(args.kph) ~= "number" or not (args.kph >= 0 and args.kph < math.huge) then
                return false, "failed"
            end
            if args.kph > 0 then
                startMotorIfNeeded(state, services, ports)
            end
            services.speed:set(args.kph, args.direction == -1 and -1 or 1)
            return true
        end,
    })

    -- "Hold speed": the setpoint takes over at the speed the vehicle has now. Off lets the
    -- vehicle roll out to the zero setpoint rather than braking hard.
    reg:register({
        id = "vehicle.cruise",
        group = "vehicle",
        icon = "cruise",
        string = "cmd.vehicle.cruise",
        context = "vehicle",
        canRun = function(state)
            if not state.vehicle.motorOn then
                return false, "engine_off"
            end
            return true
        end,
        run = function(state, args)
            local holding = services.speed:signedKph() ~= 0
            local want = Taca.StateBuilder.wanted(args, holding)
            if want == holding then
                return false, "already"
            end
            if not want then
                services.speed:stop()
                return true
            end
            local kph = Taca.Util.round(math.abs(state.vehicle.speedKph or 0))
            services.speed:set(math.max(kph, services.speed.stepKph), state.vehicle.direction)
            return true
        end,
    })

    reg:register({
        id = "vehicle.lights",
        group = "vehicle",
        icon = "lights",
        string = "cmd.vehicle.lights",
        context = "vehicle",
        run = portToggle("lightsOn", "setLights"),
    })

    reg:register({
        id = "vehicle.beacon",
        group = "vehicle",
        icon = "beacon",
        string = "cmd.vehicle.beacon",
        context = "vehicle",
        run = portToggle("beaconOn", "setBeacon"),
    })

    reg:register({
        id = "vehicle.direction",
        group = "vehicle",
        icon = "direction",
        string = "cmd.vehicle.direction",
        context = "vehicle",
        canRun = function(state)
            if state.vehicle.direction == nil then
                return false, "not_supported"
            end
            return true
        end,
        run = function(state, _, ports)
            local ok, reason = ports.vehicle.changeDirection()
            if not ok then
                return false, reason
            end
            local confirmed, why =
                Taca.StateBuilder.confirmVehicle(ports, "direction", -state.vehicle.direction)
            if not confirmed then
                return false, why
            end
            -- A moving setpoint follows the new direction, so the vehicle does not snap back.
            local kph = services.speed:signedKph()
            if kph ~= 0 then
                services.speed:set(math.abs(kph), -Taca.Util.sign(kph))
            end
            return true
        end,
    })

    reg:register({
        id = "vehicle.camera",
        group = "vehicle",
        icon = "camera",
        string = "cmd.vehicle.camera",
        context = "vehicle",
        run = function(_, _, ports)
            return ports.vehicle.nextCamera()
        end,
    })

    -- D4: looking behind is a latch, not a held key.
    reg:register({
        id = "vehicle.lookbehind",
        group = "vehicle",
        icon = "look_behind",
        string = "cmd.vehicle.lookbehind",
        context = "vehicle",
        run = function(_, args, ports)
            local current = services.flags.lookBehind == true
            local want = Taca.StateBuilder.wanted(args, current)
            if want == current then
                return false, "already"
            end
            local ok, reason = ports.vehicle.lookBehind(want)
            if not ok then
                return false, reason
            end
            services.flags.lookBehind = want
            return true
        end,
    })
end

Taca.VehicleCommands = VehicleCommands
