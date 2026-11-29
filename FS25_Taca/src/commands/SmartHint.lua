-- CTL-12: the single most likely action right now, shown as a hint and run by one click.
-- Deliberately short: a hint that is often wrong is worse than none.

local SmartHint = {}

-- Attaching while rolling faster than this would surprise the player.
local ATTACH_MAX_KPH = 2

local function hint(command, target)
    return {
        command = command,
        args = {},
        stringId = "cmd." .. command,
        textArgs = { name = target.name },
    }
end

function SmartHint.pick(state)
    if state.context == "foot" then
        local foot = state.foot
        if foot ~= nil and foot.enterTarget ~= nil then
            return hint("foot.enter", foot.enterTarget)
        end
        return nil
    end
    local vehicle = state.vehicle
    if vehicle == nil or vehicle.attachTarget == nil then
        return nil
    end
    -- An unknown speed is not a slow one.
    if type(vehicle.speedKph) ~= "number" or math.abs(vehicle.speedKph) >= ATTACH_MAX_KPH then
        return nil
    end
    return hint("tool.attach", vehicle.attachTarget)
end

Taca.SmartHint = SmartHint
