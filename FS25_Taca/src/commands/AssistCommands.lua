-- The game's own driving help (PRD §4.1 "Assists"): the AI worker, steering assist and its
-- guide lines. Taca switches them; it never imitates them.

local AssistCommands = {}

local function assistFitted(state)
    if not state.vehicle.assistAvailable then
        return false, "assist_unavailable"
    end
    return true
end

function AssistCommands.register(reg, services)
    reg:register({
        id = "assist.worker",
        group = "assist",
        icon = "worker",
        string = "cmd.assist.worker",
        context = "vehicle",
        canRun = function(state)
            local vehicle = state.vehicle
            if not vehicle.workerActive and not vehicle.canStartWorker then
                return false, "not_ready"
            end
            return true
        end,
        run = function(state, args, ports)
            local current = state.vehicle.workerActive == true
            local want = Taca.StateBuilder.wanted(args, current)
            if want == current then
                return false, "already"
            end
            if want and not state.vehicle.canStartWorker then
                return false, "not_ready"
            end
            local ok, reason = ports.assist.setWorker(want)
            if not ok then
                return false, reason
            end
            local confirmed, why = Taca.StateBuilder.confirmVehicle(ports, "workerActive", want)
            if not confirmed then
                return false, why
            end
            -- The worker drives now; a left-over setpoint would fight it the moment it stops.
            if want then
                services.speed:stop()
            end
            return true
        end,
    })

    -- CTL-13: while the assist steers, the drive loop leaves mouse X alone.
    reg:register({
        id = "assist.steer",
        group = "assist",
        icon = "auto_steer",
        string = "cmd.assist.steer",
        context = "vehicle",
        canRun = assistFitted,
        run = function(state, args, ports)
            local current = state.vehicle.assistActive == true
            local want = Taca.StateBuilder.wanted(args, current)
            if want == current then
                return false, "already"
            end
            local ok, reason = ports.assist.setSteer(want)
            if not ok then
                return false, reason
            end
            return Taca.StateBuilder.confirmVehicle(ports, "assistActive", want)
        end,
    })

    reg:register({
        id = "assist.lines",
        group = "assist",
        icon = "guide_lines",
        string = "cmd.assist.lines",
        context = "vehicle",
        canRun = assistFitted,
        run = function(state, args, ports)
            local current = state.vehicle.assistLines == true
            local want = Taca.StateBuilder.wanted(args, current)
            if want == current then
                return false, "already"
            end
            local ok, reason = ports.assist.toggleLines()
            if not ok then
                return false, reason
            end
            return Taca.StateBuilder.confirmVehicle(ports, "assistLines", want)
        end,
    })
end

Taca.AssistCommands = AssistCommands
