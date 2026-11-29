-- Implement commands (PRD §4.1 "Implements"). Each acts on the selected tool, on one tool by
-- `args.toolId`, or on every capable tool with `args.all`.

local ToolCommands = {}

local function hasTools(state)
    return #Taca.StateBuilder.tools(state) > 0
end

-- Pure check shared by the wheel's dimming and by run: something attached, and something
-- attached that can do this.
local function capable(capability)
    return function(state)
        if not hasTools(state) then
            return false, "no_tool"
        end
        if #Taca.StateBuilder.tools(state, capability) == 0 then
            return false, "not_supported"
        end
        return true
    end
end

-- Returns the target tools and the toolId to hand the port, or nil and a reason. The selected
-- tool is named by its id rather than nil, so the call means the same thing whichever way the
-- adapter reads a nil.
local function targetsFor(state, args, capability)
    if not hasTools(state) then
        return nil, nil, "no_tool"
    end
    if args.all == true then
        local tools = Taca.StateBuilder.tools(state, capability)
        if #tools == 0 then
            return nil, nil, "not_supported"
        end
        return tools, "all"
    end
    local tool
    if type(args.toolId) == "string" then
        for _, candidate in ipairs(Taca.StateBuilder.tools(state)) do
            if candidate.id == args.toolId then
                tool = candidate
            end
        end
        if tool == nil then
            return nil, nil, "not_found"
        end
    else
        tool = Taca.StateBuilder.selectedTool(state)
        if tool == nil then
            return nil, nil, "no_tool"
        end
    end
    if not tool[capability] then
        return nil, nil, "not_supported"
    end
    return { tool }, tool.id
end

local function every(tools, field, value)
    for index = 1, #tools do
        if (tools[index][field] == true) ~= value then
            return false
        end
    end
    return true
end

local function confirmTools(ports, targets, field, want)
    local snapshot = ports.vehicle.snapshot()
    local byId = {}
    for _, tool in ipairs((snapshot and snapshot.tools) or {}) do
        byId[tool.id] = tool
    end
    for index = 1, #targets do
        local now = byId[targets[index].id]
        if now == nil or (now[field] == true) ~= want then
            return false, "failed"
        end
    end
    return true
end

-- Lower, fold and power: `args.on` true means lowered, unfolded (ready for work) and running.
-- Without it the targets flip; with `args.all` they all go to the state not all of them have.
local TOGGLES = {
    {
        id = "tool.lower",
        icon = "tool_lower",
        capability = "canLower",
        field = "lowered",
        port = "setLowered",
    },
    {
        id = "tool.fold",
        icon = "tool_fold",
        capability = "canFold",
        field = "unfolded",
        port = "setUnfolded",
    },
    -- Turning on is instant in the game, so it is read back (CMD-4); lowering and folding
    -- animate, and the sequencer's wait confirms them.
    {
        id = "tool.power",
        icon = "tool_power",
        capability = "canPower",
        field = "on",
        port = "setOn",
        instant = true,
    },
}

local function toggleRun(spec)
    return function(state, args, ports)
        local targets, toolId, reason = targetsFor(state, args, spec.capability)
        if targets == nil then
            return false, reason
        end
        -- A fold already moving has no settled state to flip from.
        for index = 1, #targets do
            if targets[index].folding then
                return false, "busy"
            end
        end
        local want = Taca.StateBuilder.wanted(args, every(targets, spec.field, true))
        if every(targets, spec.field, want) then
            return false, "already"
        end
        local ok, why = ports.tool[spec.port](toolId, want)
        if not ok then
            return false, why
        end
        if spec.instant then
            return confirmTools(ports, targets, spec.field, want)
        end
        return true
    end
end

-- Unload, pipe and cover are raised as the game's own actions (PRD §4.1, spike S4), which
-- toggle every capable tool together; their animations take time, so no read-back.
local ACTIONS = {
    {
        id = "tool.unload",
        icon = "tool_unload",
        capability = "canTip",
        field = "tipping",
        port = "toggleTip",
    },
    {
        id = "tool.pipe",
        icon = "tool_pipe",
        capability = "hasPipe",
        field = "pipeOut",
        port = "togglePipe",
    },
    {
        id = "tool.cover",
        icon = "tool_cover",
        capability = "hasCover",
        field = "coverOpen",
        port = "toggleCover",
    },
}

local function actionRun(spec)
    return function(state, args, ports)
        local tools = Taca.StateBuilder.tools(state, spec.capability)
        -- They move together, so the first capable tool speaks for all.
        local current = tools[1][spec.field] == true
        local want = Taca.StateBuilder.wanted(args, current)
        if want == current then
            return false, "already"
        end
        return ports.tool[spec.port]()
    end
end

-- Safety: a stray click must not drop a running, lowered tool in the field.
local function detachBlocked(state)
    local tool = Taca.StateBuilder.selectedTool(state)
    return tool ~= nil and tool.lowered and tool.on
end

local function toolCount(ports)
    local snapshot = ports.vehicle.snapshot()
    return snapshot and #(snapshot.tools or {}) or 0
end

local function detach(state, ports)
    if not hasTools(state) then
        return false, "no_tool"
    end
    if detachBlocked(state) then
        return false, "blocked"
    end
    local before = #Taca.StateBuilder.tools(state)
    local ok, reason = ports.tool.detachSelected()
    if not ok then
        return false, reason
    end
    if toolCount(ports) ~= before - 1 then
        return false, "failed"
    end
    return true
end

function ToolCommands.register(reg)
    for _, spec in ipairs(TOGGLES) do
        reg:register({
            id = spec.id,
            group = "tool",
            icon = spec.icon,
            string = "cmd." .. spec.id,
            context = "vehicle",
            canRun = capable(spec.capability),
            run = toggleRun(spec),
        })
    end

    -- Attach what is in range; with nothing in range, detach the selected tool.
    reg:register({
        id = "tool.attach",
        group = "tool",
        icon = "tool_attach",
        string = "cmd.tool.attach",
        context = "vehicle",
        canRun = function(state)
            if state.vehicle.attachTarget ~= nil then
                return true
            end
            if not hasTools(state) then
                return false, "nothing_in_range"
            end
            if detachBlocked(state) then
                return false, "blocked"
            end
            return true
        end,
        run = function(state, args, ports)
            if args.detach == true or state.vehicle.attachTarget == nil then
                return detach(state, ports)
            end
            local before = #Taca.StateBuilder.tools(state)
            local ok, reason = ports.tool.attachNearest()
            if not ok then
                return false, reason
            end
            if toolCount(ports) ~= before + 1 then
                return false, "failed"
            end
            return true
        end,
    })

    for _, spec in ipairs(ACTIONS) do
        reg:register({
            id = spec.id,
            group = "tool",
            icon = spec.icon,
            string = "cmd." .. spec.id,
            context = "vehicle",
            canRun = capable(spec.capability),
            run = actionRun(spec),
        })
    end

    reg:register({
        id = "tool.next",
        group = "tool",
        icon = "tool_next",
        string = "cmd.tool.next",
        context = "vehicle",
        canRun = function(state)
            local count = #Taca.StateBuilder.tools(state)
            if count == 0 then
                return false, "no_tool"
            end
            if count == 1 then
                return false, "already"
            end
            return true
        end,
        run = function(state, _, ports)
            local before = Taca.StateBuilder.selectedTool(state)
            local ok, reason = ports.tool.selectNext()
            if not ok then
                return false, reason
            end
            local snapshot = ports.vehicle.snapshot()
            for _, tool in ipairs((snapshot and snapshot.tools) or {}) do
                if tool.selected and (before == nil or tool.id ~= before.id) then
                    return true
                end
            end
            return false, "failed"
        end,
    })
end

Taca.ToolCommands = ToolCommands
