-- The player on foot: what the game would let them enter, walking with no key held, and the
-- game's own "enter vehicle". Port group `player` (docs/ARCHITECTURE.md §5).
--
-- Walking is PROVISIONAL (spike S3). No reference mod walks the player from code. The route
-- the evidence supports: the on-foot state machine runs the input component's `update(dt)`
-- and then moves the player from the values the game's own move and run handlers left in it,
-- which are cleared again for the next frame (control.md: PlayerInputComponent move handlers).
-- So the wanted pace is fed through those same handlers just before `update(dt)`, once per
-- `setWalk` call: when the walk latch stops calling, the player stops.

local PlayerAdapter = {}

-- The game's interaction cool-down in PlayerInputComponent:onInputEnter, in ms.
local ENTER_COOLDOWN_MS = 200

function PlayerAdapter.new(engine)
    local wanted = nil
    local installed = false

    -- control.md: PlayerInputComponent move handlers. The handler subtracts its input from
    -- `moveForward`, so walking forward is a negative input (sign: control.md open item).
    local function inject(component)
        local player = g_localPlayer
        if wanted == nil or type(player) ~= "table" or component ~= player.inputComponent then
            return
        end
        local walk = wanted
        wanted = nil
        if walk.forward ~= 0 then
            engine:call(component, "onInputMoveForward", nil, -walk.forward)
        end
        if walk.run then
            engine:call(component, "onInputRun", nil, 1)
        end
    end

    local function start()
        local class = PlayerInputComponent
        if installed or type(class) ~= "table" then
            return
        end
        installed = engine.hooks:prepend(class, "update", "PlayerInputComponent.update", inject)
    end

    local function stop()
        wanted = nil
    end

    -- control.md: Vehicle in range for entering (mission.interactiveVehicleInRange)
    local function enterTarget()
        local mission = engine:mission()
        if type(mission) ~= "table" then
            return nil
        end
        local vehicle = mission.interactiveVehicleInRange
        if type(vehicle) ~= "table" then
            return nil
        end
        return vehicle
    end

    local player = {}

    function player.snapshot()
        if engine:controlledVehicle() ~= nil then
            return nil
        end
        local target = enterTarget()
        if target == nil then
            return { enterTarget = nil }
        end
        return { enterTarget = { id = engine:vehicleId(target), name = engine:vehicleName(target) } }
    end

    function player.setWalk(forward, run)
        if engine:controlledVehicle() ~= nil then
            wanted = nil
            return false, "wrong_context"
        end
        if not installed then
            return false, "not_supported"
        end
        if type(forward) ~= "number" then
            forward = 0
        end
        wanted = { forward = math.max(-1, math.min(1, forward)), run = run == true }
        return true
    end

    -- control.md: PlayerInputComponent:onInputEnter, the game's own ENTER handler on foot.
    -- Called directly: the vehicle's ENTER action (leave) shares the action name.
    function player.enterNearest()
        if engine:controlledVehicle() ~= nil then
            return false, "wrong_context"
        end
        if enterTarget() == nil then
            return false, "nothing_in_range"
        end
        local mission = engine:mission()
        if
            type(g_time) == "number"
            and type(mission.lastInteractionTime) == "number"
            and g_time <= mission.lastInteractionTime + ENTER_COOLDOWN_MS
        then
            return false, "too_soon"
        end
        local component = type(g_localPlayer) == "table" and g_localPlayer.inputComponent or nil
        local ok, reason = engine:call(component, "onInputEnter")
        if not ok then
            return false, reason
        end
        return true
    end

    return { player = player }, { start = start, stop = stop }
end

Taca.PlayerAdapter = PlayerAdapter
