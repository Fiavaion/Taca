-- The developer console commands (DIA-2, DIA-3, DIA-4). They dispatch through the same
-- registry as every other input, so the console can do nothing the player cannot.
--
--   tacaRun <id> [key=value ...]   run a command, e.g. tacaRun tool.lower on=true all=true
--   tacaList                       every command and whether it can run now
--   tacaDump                       write the state dump file
--   tacaOverlay                    toggle the debug overlay
--   tacaCheck                      run the in-game checks and log each result

local ConsoleCommands = {}

ConsoleCommands.DUMP_FILE = "state.txt"

-- "on=true kph=12 id=abc" -> { on = true, kph = 12, id = "abc" }. A word with no "=" is
-- ignored: the console is typed by hand and a stray word should not become an argument.
function ConsoleCommands.parseArgs(words)
    local args = {}
    for index = 1, #words do
        local key, value = string.match(words[index], "^([%w_]+)=(.*)$")
        if key ~= nil then
            if value == "true" then
                args[key] = true
            elseif value == "false" then
                args[key] = false
            elseif tonumber(value) ~= nil then
                args[key] = tonumber(value)
            else
                args[key] = value
            end
        end
    end
    return args
end

local function split(text)
    local words = {}
    for word in string.gmatch(tostring(text or ""), "%S+") do
        words[#words + 1] = word
    end
    return words
end

function ConsoleCommands.run(app, text)
    local words = split(text)
    local id = table.remove(words, 1)
    if id == nil then
        return "usage: tacaRun <id> [key=value ...]"
    end
    local result = app.services.dispatch(id, ConsoleCommands.parseArgs(words), "console")
    if result.ok then
        return id .. ": ok"
    end
    local reason = tostring(result.reason)
    return id .. ": " .. reason .. " (" .. Taca.Strings.label(Taca.Reasons.stringId(reason)) .. ")"
end

function ConsoleCommands.list(app)
    local services = app.services
    local state = services.state()
    local lines = {}
    for _, def in ipairs(services.registry:list()) do
        local ok, reason = services.registry:canRun(def.id, state)
        lines[#lines + 1] =
            string.format("%-22s %-8s %s", def.id, def.context, ok and "yes" or tostring(reason))
    end
    return table.concat(lines, "\n")
end

function ConsoleCommands.dump(app)
    local services = app.services
    local text = Taca.StateDump.sections({
        { "state", services.state() },
        { "jobs", services.jobs:list() },
        { "attention", services.attention:items() },
        { "settings", services.settings:all() },
        { "engine failures", Taca.Safe.failures() },
    })
    local ok, reason = services.ports.storage.writeDiag(ConsoleCommands.DUMP_FILE, text)
    if not ok then
        return "dump failed: " .. tostring(reason)
    end
    return "written: "
        .. services.ports.storage.settingsPath()
        .. "diag/"
        .. ConsoleCommands.DUMP_FILE
end

function ConsoleCommands.overlay(app)
    return "debug overlay: " .. (app.debug:toggle() and "on" or "off")
end

function ConsoleCommands.check(app)
    local lines = Taca.InGameCheck.lines(Taca.InGameCheck.run(app.services))
    for index = 1, #lines do
        Taca.Log.always("%s", lines[index])
    end
    return lines[#lines]
end

local COMMANDS = {
    { "tacaRun", "Run a Taca command: tacaRun <id> [key=value ...]", ConsoleCommands.run },
    { "tacaList", "List Taca commands and whether each can run now", ConsoleCommands.list },
    { "tacaDump", "Write the Taca state dump file", ConsoleCommands.dump },
    { "tacaOverlay", "Toggle the Taca debug overlay", ConsoleCommands.overlay },
    { "tacaCheck", "Run the Taca in-game checks", ConsoleCommands.check },
}

function ConsoleCommands.register(app)
    local game = app.ports.game
    for index = 1, #COMMANDS do
        local name, help, fn = COMMANDS[index][1], COMMANDS[index][2], COMMANDS[index][3]
        game.registerConsole(name, help, function(text)
            local ok, answer = Taca.Safe.call("console." .. name, fn, app, text)
            if ok then
                return answer
            end
            return name .. " failed: " .. tostring(answer)
        end)
    end
end

Taca.ConsoleCommands = ConsoleCommands
