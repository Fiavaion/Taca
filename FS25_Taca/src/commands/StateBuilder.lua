-- Builds the state snapshot every canRun and run reads (ARCHITECTURE §4), and the small
-- readers commands share. Plain tables only; an absent fact stays nil, never guessed.

local StateBuilder = {}

function StateBuilder.build(services)
    local ports = services.ports
    local vehicle = ports.vehicle.snapshot()
    local context = vehicle ~= nil and "vehicle" or "foot"
    -- The mode machine follows the player in and out of vehicles, whatever moved them.
    services.modes:setContext(context)
    return {
        nowMs = ports.clock.nowMs(),
        paused = ports.game.isPaused(),
        context = context,
        mode = services.modes:mode(),
        overlay = services.modes:overlay(),
        vehicle = vehicle,
        foot = ports.player.snapshot(),
        -- What this game build lets Taca do at all; a command that needs one says so in canRun.
        supports = {
            save = ports.game.canSave() == true,
            showField = ports.fields.canShowOnMap() == true,
            sendWorker = ports.ai.canSendToField() == true,
        },
    }
end

-- A canRun for a command that needs something only some game builds offer.
function StateBuilder.supported(name)
    return function(state)
        if not state.supports[name] then
            return false, "not_supported"
        end
        return true
    end
end

local function attached(state)
    local vehicle = state.vehicle
    return (vehicle ~= nil and vehicle.tools) or {}
end

function StateBuilder.selectedTool(state)
    local tools = attached(state)
    for index = 1, #tools do
        if tools[index].selected then
            return tools[index]
        end
    end
    return nil
end

-- Attached tools that have `capability` (e.g. "canFold"), in attach order; all of them when
-- `capability` is nil.
function StateBuilder.tools(state, capability)
    local tools = attached(state)
    local out = {}
    for index = 1, #tools do
        if capability == nil or tools[index][capability] then
            out[#out + 1] = tools[index]
        end
    end
    return out
end

-- The state a toggle should reach: `args.on` when it is a boolean, else the opposite of now.
function StateBuilder.wanted(args, current)
    if type(args.on) == "boolean" then
        return args.on
    end
    return not current
end

-- CMD-4: an instant change is confirmed by reading the vehicle back, never assumed.
function StateBuilder.confirmVehicle(ports, field, want)
    local snapshot = ports.vehicle.snapshot()
    if snapshot ~= nil and snapshot[field] == want then
        return true
    end
    return false, "failed"
end

Taca.StateBuilder = StateBuilder
