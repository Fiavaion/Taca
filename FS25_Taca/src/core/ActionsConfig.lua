-- The "All actions" screen: every command that has no mouse button and no Action Wheel slice
-- of its own, in one fixed order (G3, D11). The order never changes at runtime; a command
-- that cannot run now is dimmed in place with its reason.
--
-- `spec/commands/reach_spec.lua` holds the whole catalogue to this: a command must be on the
-- wheel, in this list, or on a named mouse route.

local ActionsConfig = {}

ActionsConfig.LIST = {
    -- the vehicle and its tools
    "fleet.leave",
    "mode.tool",
    "tool.power",
    "tool.next",
    "tool.pipe",
    "tool.cover",
    "vehicle.cruise",
    "vehicle.direction",
    "vehicle.camera",
    "vehicle.lookbehind",
    "vehicle.beacon",
    "assist.steer",
    "assist.lines",
    -- the fleet and the game
    "fleet.picker",
    "fleet.next",
    "fleet.prev",
    "game.board",
    "game.pause",
    "game.time.slower",
    "game.time.faster",
    "game.save",
    "game.settings",
    -- speech
    "speech.again",
    "voice.listen",
}

function ActionsConfig.commandIds()
    return Taca.Util.copy(ActionsConfig.LIST)
end

-- Returns ok, problems (a list of readable strings). Run by the spec and by `tacaCheck`.
function ActionsConfig.validate()
    local problems = {}
    local seen = {}
    for index = 1, #ActionsConfig.LIST do
        local id = ActionsConfig.LIST[index]
        if seen[id] then
            problems[#problems + 1] = id .. " is listed twice"
        end
        seen[id] = true
        if not Taca.Strings.has("cmd." .. id) then
            problems[#problems + 1] = "no string cmd." .. id
        end
    end
    return #problems == 0, problems
end

Taca.ActionsConfig = ActionsConfig
