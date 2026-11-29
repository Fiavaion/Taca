-- Getting into, out of and between vehicles (PRD §4.1 "Fleet", FLT-2, CTL-7).

local FleetCommands = {}

-- Before the player leaves a vehicle: nothing Taca drives may carry on without them. A worker
-- driving it is left alone, since braking would fight the worker.
local function releaseVehicle(state, services, ports)
    services.speed:stop()
    services.flags.lookBehind = false
    Taca.ModeCommands.leaveToolMode(services, ports)
    if state.vehicle ~= nil and not state.vehicle.workerActive then
        ports.vehicle.stop()
    end
end

-- After any entry: the new vehicle starts from a zero setpoint and the mouse drives it.
local function entered(services, ports, expectedId)
    local snapshot = ports.vehicle.snapshot()
    if snapshot == nil or (expectedId ~= nil and snapshot.id ~= expectedId) then
        return false, "failed"
    end
    services.speed:stop()
    services.modes:setContext("vehicle")
    return true
end

local function enterVehicle(state, services, ports, id)
    if state.vehicle ~= nil then
        releaseVehicle(state, services, ports)
    end
    local ok, reason = ports.fleet.enter(id)
    if not ok then
        return false, reason
    end
    return entered(services, ports, id)
end

local function cycle(services, direction)
    return function(state, _, ports)
        local currentId = state.vehicle and state.vehicle.id or nil
        local id = services.fleet:cycle(currentId, direction, ports.fleet.list() or {})
        if id == nil then
            return false, "not_found"
        end
        return enterVehicle(state, services, ports, id)
    end
end

function FleetCommands.register(reg, services)
    reg:register({
        id = "fleet.next",
        group = "fleet",
        icon = "fleet_next",
        string = "cmd.fleet.next",
        context = "any",
        run = cycle(services, 1),
    })

    reg:register({
        id = "fleet.prev",
        group = "fleet",
        icon = "fleet_prev",
        string = "cmd.fleet.prev",
        context = "any",
        run = cycle(services, -1),
    })

    reg:register({
        id = "fleet.enter",
        group = "fleet",
        icon = "fleet_enter",
        string = "cmd.fleet.enter",
        context = "any",
        run = function(state, args, ports)
            if type(args.id) ~= "string" or args.id == "" then
                return false, "not_found"
            end
            if state.vehicle ~= nil and state.vehicle.id == args.id then
                return false, "already"
            end
            return enterVehicle(state, services, ports, args.id)
        end,
    })

    reg:register({
        id = "fleet.leave",
        group = "fleet",
        icon = "fleet_leave",
        string = "cmd.fleet.leave",
        context = "vehicle",
        run = function(state, _, ports)
            releaseVehicle(state, services, ports)
            local ok, reason = ports.fleet.leave()
            if not ok then
                return false, reason
            end
            if ports.vehicle.snapshot() ~= nil then
                return false, "failed"
            end
            services.modes:setContext("foot")
            return true
        end,
    })

    reg:register({
        id = "fleet.picker",
        group = "fleet",
        icon = "fleet_picker",
        string = "cmd.fleet.picker",
        context = "any",
        run = function(state)
            return services.overlays:open("picker", {}, state)
        end,
    })

    reg:register({
        id = "foot.enter",
        group = "fleet",
        icon = "foot_enter",
        string = "cmd.foot.enter",
        context = "foot",
        canRun = function(state)
            if state.foot == nil or state.foot.enterTarget == nil then
                return false, "nothing_in_range"
            end
            return true
        end,
        run = function(state, _, ports)
            local ok, reason = ports.player.enterNearest()
            if not ok then
                return false, reason
            end
            return entered(services, ports, state.foot.enterTarget.id)
        end,
    })
end

Taca.FleetCommands = FleetCommands
