-- Builds the one `ports` table the rest of the mod runs on (ARCHITECTURE §5) from the engine
-- adapters. Each adapter returns the port groups it fills and, when it has per-session work,
-- a lifecycle { start, update(dtMs), stop }; the mod listener runs those in this order and
-- stops them in reverse.

local EnginePorts = {}

-- Every function the rest of the mod may call. A port that no adapter filled stops start-up
-- with its name, instead of failing as a nil call in the middle of a job. The spec holds the
-- test stand-in for ports to this same list, so specs and the game see one surface.
EnginePorts.CONTRACT = {
    clock = { "nowMs" },
    game = {
        "isPaused",
        "setPaused",
        "timeScale",
        "stepTimeScale",
        "canSave",
        "save",
        "day",
        "loadedMods",
        "context",
        "info",
        "log",
        "registerConsole",
    },
    vehicle = {
        "snapshot",
        "setMotor",
        "setSteer",
        "setTargetSpeed",
        "stop",
        "setLights",
        "setBeacon",
        "changeDirection",
        "nextCamera",
        "lookBehind",
        "setToolAxes",
        "toolAxisPairs",
    },
    tool = {
        "setLowered",
        "setUnfolded",
        "setOn",
        "attachNearest",
        "detachSelected",
        "toggleTip",
        "togglePipe",
        "toggleCover",
        "selectNext",
    },
    assist = { "setWorker", "setSteer", "toggleLines" },
    fleet = { "list", "enter", "leave" },
    player = { "snapshot", "setWalk", "enterNearest" },
    camera = { "setLookEnabled", "setZoomEnabled" },
    input = { "mouseDelta", "setCursor" },
    ai = {
        "activeJobs",
        "subscribe",
        "unsubscribe",
        "stopJob",
        "canSendToField",
        "sendToField",
    },
    fields = { "list", "scan", "rules", "canShowOnMap", "showOnMap" },
    animals = { "list" },
    storage = {
        "loadSettings",
        "saveSettings",
        "loadSave",
        "saveSave",
        "writeDiag",
        "settingsPath",
        "onGameSave",
    },
    sound = { "play" },
    bridge = {
        "dir",
        "readSession",
        "readCommand",
        "clearCommand",
        "openPipe",
        "closePipe",
        "writePipe",
        "writeFile",
    },
    render = { "rect", "frame", "icon", "text", "textWidth", "screen" },
}

-- Start order. Game and input come first: the clock and the mouse must work before anything
-- that reads them.
EnginePorts.ADAPTERS = {
    "GameAdapter",
    "InputAdapter",
    "RenderAdapter",
    "SoundAdapter",
    "StorageAdapter",
    "BridgeAdapter",
    "VehicleAdapter",
    "CameraAdapter",
    "AssistAdapter",
    "PlayerAdapter",
    "ToolAdapter",
    "FleetAdapter",
    "AiAdapter",
    "FieldsAdapter",
    "AnimalsAdapter",
}

-- Names of contract functions `ports` lacks, as "group.name", sorted.
function EnginePorts.missing(ports)
    local names = {}
    for group, functions in pairs(EnginePorts.CONTRACT) do
        local have = ports[group]
        for index = 1, #functions do
            local name = functions[index]
            if type(have) ~= "table" or type(have[name]) ~= "function" then
                names[#names + 1] = group .. "." .. name
            end
        end
    end
    table.sort(names)
    return names
end

-- Names of functions in `ports` that the contract does not list, sorted. Code written
-- against one of these would work in specs and fail in the game, or the other way round.
function EnginePorts.unlisted(ports)
    local names = {}
    for group, have in pairs(ports) do
        local listed = {}
        local functions = EnginePorts.CONTRACT[group] or {}
        for index = 1, #functions do
            listed[functions[index]] = true
        end
        for name in pairs(have) do
            if not listed[name] then
                names[#names + 1] = group .. "." .. name
            end
        end
    end
    table.sort(names)
    return names
end

-- Returns ports, lifecycles. Throws when two adapters fill the same function or the result
-- does not match the contract; the mod listener turns that into one ERROR line and stays off.
function EnginePorts.build(engine)
    local ports, lifecycles = {}, {}
    for index = 1, #EnginePorts.ADAPTERS do
        local adapterName = EnginePorts.ADAPTERS[index]
        local groups, lifecycle = Taca[adapterName].new(engine)
        for group, functions in pairs(groups) do
            ports[group] = ports[group] or {}
            for name, fn in pairs(functions) do
                if ports[group][name] ~= nil then
                    error(string.format("%s fills %s.%s a second time", adapterName, group, name))
                end
                ports[group][name] = fn
            end
        end
        if lifecycle ~= nil then
            lifecycles[#lifecycles + 1] = lifecycle
        end
    end
    local missing = EnginePorts.missing(ports)
    if #missing > 0 then
        error("no adapter fills: " .. table.concat(missing, ", "))
    end
    local unlisted = EnginePorts.unlisted(ports)
    if #unlisted > 0 then
        error("not in the ports contract: " .. table.concat(unlisted, ", "))
    end
    return ports, lifecycles
end

Taca.EnginePorts = EnginePorts
