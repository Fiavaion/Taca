-- What the mouse does (CTL-4, CTL-7, CTL-8, CTL-12). The mode machine holds the mode; the
-- control loops read it every frame.

local ModeCommands = {}

-- CTL-8: leaving tool mode stops every axis, whatever caused the leave. Returns true when the
-- mode was tool.
function ModeCommands.leaveToolMode(services, ports)
    if services.modes:mode() ~= "tool" then
        return false
    end
    ports.vehicle.setToolAxes(0, 0, services.toolAxes:pair())
    services.modes:toggleTool()
    return true
end

local function inToolMode(state)
    if state.mode ~= "tool" then
        return false, "not_supported"
    end
    return true
end

function ModeCommands.register(reg, services)
    reg:register({
        id = "mode.look",
        group = "mode",
        icon = "mode_look",
        string = "cmd.mode.look",
        context = "vehicle",
        run = function(state, args, ports)
            local current = state.mode == "look"
            local want = Taca.StateBuilder.wanted(args, current)
            if want == current then
                return false, "already"
            end
            ModeCommands.leaveToolMode(services, ports)
            if (services.modes:mode() == "look") ~= want then
                services.modes:toggleLook()
            end
            return true
        end,
    })

    reg:register({
        id = "mode.tool",
        group = "mode",
        icon = "mode_tool",
        string = "cmd.mode.tool",
        context = "vehicle",
        canRun = function(state)
            if not state.vehicle.hasToolAxes then
                return false, "not_supported"
            end
            return true
        end,
        run = function(state, args, ports)
            local current = state.mode == "tool"
            local want = Taca.StateBuilder.wanted(args, current)
            if want == current then
                return false, "already"
            end
            if not want then
                ModeCommands.leaveToolMode(services, ports)
                return true
            end
            local count = ports.vehicle.toolAxisPairs()
            if type(count) ~= "number" or count < 1 then
                return false, "not_supported"
            end
            services.toolAxes:setPairCount(count)
            services.modes:toggleTool()
            return true
        end,
    })

    reg:register({
        id = "mode.toolaxes",
        group = "mode",
        icon = "tool_axes",
        string = "cmd.mode.toolaxes",
        context = "vehicle",
        canRun = inToolMode,
        run = function(_, _, ports)
            -- The pair the mouse leaves must not keep its last movement.
            ports.vehicle.setToolAxes(0, 0, services.toolAxes:pair())
            services.toolAxes:next()
            return true
        end,
    })

    -- CTL-7: the walk latch. On starts at walking pace; off stops whatever the pace was.
    reg:register({
        id = "mode.walk",
        group = "mode",
        icon = "mode_walk",
        string = "cmd.mode.walk",
        context = "foot",
        run = function(_, args)
            local current = services.pace:level() ~= 0
            local want = Taca.StateBuilder.wanted(args, current)
            if want == current then
                return false, "already"
            end
            if want then
                services.pace:step(1)
            else
                services.pace:stop()
            end
            return true
        end,
    })

    local function paceStep(delta)
        return function()
            local before = services.pace:level()
            services.pace:step(delta)
            if services.pace:level() == before then
                return false, "already"
            end
            return true
        end
    end

    -- CTL-3: Stop on foot. Its own command, so the repeat filter that protects the walk
    -- toggle from a double press never holds back a Stop.
    reg:register({
        id = "walk.stop",
        group = "mode",
        icon = "stop",
        string = "cmd.walk.stop",
        context = "foot",
        repeatable = true,
        run = function()
            services.pace:stop()
            return true
        end,
    })

    reg:register({
        id = "walk.faster",
        group = "mode",
        icon = "walk_faster",
        string = "cmd.walk.faster",
        context = "foot",
        repeatable = true,
        run = paceStep(1),
    })

    reg:register({
        id = "walk.slower",
        group = "mode",
        icon = "walk_slower",
        string = "cmd.walk.slower",
        context = "foot",
        repeatable = true,
        run = paceStep(-1),
    })

    -- CTL-12: off by default until tested with the player.
    reg:register({
        id = "smart.click",
        group = "mode",
        icon = "smart",
        string = "cmd.smart.click",
        context = "any",
        canRun = function(state)
            if not services.settings:get("input.smartClick") then
                return false, "disabled"
            end
            if Taca.SmartHint.pick(state) == nil then
                return false, "nothing_in_range"
            end
            return true
        end,
        run = function(state)
            local hint = Taca.SmartHint.pick(state)
            if hint == nil then
                return false, "nothing_in_range"
            end
            -- The hinted command runs through the registry like any other press, with its own
            -- checks; smart click is a mouse button.
            local result = services.dispatch(hint.command, hint.args, "mouse")
            return result.ok, result.reason
        end,
    })
end

Taca.ModeCommands = ModeCommands
