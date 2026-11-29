-- The single source of which command sits where on the Action Wheel (ACT-3, ACT-5, D11).
-- Positions are fixed: nothing is reordered at runtime, and a command that cannot run now is
-- dimmed in place by the UI, never removed. Stop is the first, largest slice of every vehicle
-- ring and `wheel.more` is in the same slice on both, so the second ring is one click away
-- and Stop never moves. `game.actions` opens the screen with every command that has no
-- slice here (Taca.ActionsConfig), so the mouse reaches them all (G3).

local WheelConfig = {}

WheelConfig.RINGS = {
    vehicle = {
        {
            { id = "vehicle.stop", weight = 2 },
            { id = "work.start" },
            { id = "work.stop" },
            { id = "tool.attach" },
            { id = "tool.lower" },
            { id = "assist.worker" },
            { id = "wheel.more" },
        },
        {
            { id = "vehicle.stop", weight = 2 },
            { id = "vehicle.engine" },
            { id = "vehicle.lights" },
            { id = "tool.fold" },
            { id = "tool.unload" },
            { id = "game.actions" },
            { id = "wheel.more" },
        },
    },
    foot = {
        {
            { id = "foot.enter", weight = 2 },
            { id = "mode.walk" },
            { id = "fleet.next" },
            { id = "game.board" },
            { id = "game.pause" },
            { id = "game.actions" },
            { id = "fleet.picker" },
        },
    },
}

WheelConfig.MAX_RINGS = 2

-- A copy, so a caller can never disturb the fixed layout.
function WheelConfig.ring(context, ringIndex)
    local rings = WheelConfig.RINGS[context]
    if rings == nil or rings[ringIndex] == nil then
        return nil
    end
    return Taca.Util.deepCopy(rings[ringIndex])
end

function WheelConfig.ringCount(context)
    local rings = WheelConfig.RINGS[context]
    return rings and #rings or 0
end

-- The ring that "More" opens: the next one, wrapping to the first. Nil for an unknown context.
function WheelConfig.nextRing(context, ringIndex)
    local count = WheelConfig.ringCount(context)
    if count == 0 then
        return nil
    end
    return ringIndex % count + 1
end

function WheelConfig.commandIds()
    local seen = {}
    for _, rings in pairs(WheelConfig.RINGS) do
        for ringIndex = 1, #rings do
            for sliceIndex = 1, #rings[ringIndex] do
                seen[rings[ringIndex][sliceIndex].id] = true
            end
        end
    end
    return Taca.Util.sortedKeys(seen)
end

-- Returns ok, problems (a list of readable strings). Run by the spec and by `tacaCheck` in
-- the game, so a bad edit to RINGS fails before it reaches the player.
function WheelConfig.validate()
    local problems = {}
    for _, context in ipairs(Taca.Util.sortedKeys(WheelConfig.RINGS)) do
        local rings = WheelConfig.RINGS[context]
        if #rings > WheelConfig.MAX_RINGS then
            problems[#problems + 1] = context .. ": more than " .. WheelConfig.MAX_RINGS .. " rings"
        end
        local positions = {}
        for ringIndex = 1, #rings do
            local slices = rings[ringIndex]
            local where = context .. " ring " .. ringIndex
            if #slices > Taca.WheelLayout.UNITS then
                problems[#problems + 1] = where .. ": more than 8 slices"
            end
            local _, reason = Taca.WheelLayout.sectors(slices)
            if reason ~= nil then
                problems[#problems + 1] = where .. ": " .. reason
            end
            for sliceIndex = 1, #slices do
                local id = slices[sliceIndex].id
                if positions[id] ~= nil and positions[id] ~= sliceIndex then
                    problems[#problems + 1] = where
                        .. ": "
                        .. id
                        .. " moved from slice "
                        .. positions[id]
                end
                positions[id] = positions[id] or sliceIndex
            end
        end
    end
    for _, id in ipairs(WheelConfig.commandIds()) do
        if not Taca.Strings.has("cmd." .. id) then
            problems[#problems + 1] = "no string cmd." .. id
        end
    end
    return #problems == 0, problems
end

Taca.WheelConfig = WheelConfig
