-- Registers the whole command catalogue (ARCHITECTURE §6) and audits it against the safety
-- scope (D14, N5), the Action Wheel's slots and the "All actions" screen's list.

local Commands = {}

-- Registration order is the catalogue order `reg:list()` reports.
Commands.FILES = {
    "VehicleCommands",
    "ToolCommands",
    "AssistCommands",
    "FleetCommands",
    "ModeCommands",
    "GameCommands",
    "BoardCommands",
    "WorkSequences",
}

Commands.FORBIDDEN_WORDS = { "sell", "buy", "delete", "reset", "money", "shop", "destroy" }

-- A malformed definition is a programming error: it fails at load, naming the command, rather
-- than leaving a silent hole in the wheel.
local function strictRegistrar(reg)
    return {
        register = function(_, def)
            local ok, problem = reg:register(def)
            if not ok then
                error("command " .. tostring(def and def.id) .. " refused: " .. tostring(problem))
            end
            return true
        end,
    }
end

function Commands.registerAll(reg, services)
    reg.ports = services.ports
    local before = #reg:list()
    local registrar = strictRegistrar(reg)
    for _, name in ipairs(Commands.FILES) do
        Taca[name].register(registrar, services)
    end
    return #reg:list() - before
end

local function forbiddenWord(name)
    local lower = string.lower(name)
    for _, word in ipairs(Commands.FORBIDDEN_WORDS) do
        if string.find(lower, word, 1, true) then
            return word
        end
    end
    return nil
end

-- Returns ok, problems (a list of readable strings).
function Commands.audit(reg, ports)
    local problems = {}
    local function problem(text)
        problems[#problems + 1] = text
    end

    for _, def in ipairs(reg:list()) do
        local word = forbiddenWord(def.id)
        if word ~= nil then
            problem("command " .. def.id .. " contains '" .. word .. "'")
        end
        if def.string ~= "cmd." .. def.id then
            problem("command " .. def.id .. " uses string " .. tostring(def.string))
        elseif not Taca.Strings.has(def.string) then
            problem("no string " .. def.string)
        end
    end

    for _, group in ipairs(Taca.Util.sortedKeys(ports)) do
        local word = forbiddenWord(group)
        if word ~= nil then
            problem("port group " .. group .. " contains '" .. word .. "'")
        end
        if type(ports[group]) == "table" then
            for _, name in ipairs(Taca.Util.sortedKeys(ports[group])) do
                word = forbiddenWord(name)
                if word ~= nil then
                    problem("port " .. group .. "." .. name .. " contains '" .. word .. "'")
                end
            end
        end
    end

    for _, id in ipairs(Taca.WheelConfig.commandIds()) do
        if reg:get(id) == nil then
            problem("wheel command " .. id .. " is not registered")
        end
    end
    for _, id in ipairs(Taca.ActionsConfig.commandIds()) do
        if reg:get(id) == nil then
            problem("All actions command " .. id .. " is not registered")
        end
    end

    return #problems == 0, problems
end

Taca.Commands = Commands
