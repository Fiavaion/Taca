-- `tacaCheck`: scripted checks that stand in for a person wherever a log line can prove the
-- result (PRD D18). Run it in the game, in a parked vehicle with a tool attached for the
-- fullest answer; it writes one PASS / FAIL / SKIP line per check to log.txt.
--
-- It only reads, and flips two harmless switches (lights, beacon) which it puts back. It
-- cannot judge feel, reach or readability: those stay on the PRD §8 checklist for a person.

local InGameCheck = {}

local function isList(value)
    return type(value) == "table"
end

-- Each read must answer with the shape ARCHITECTURE §5 promises.
local READS = {
    {
        "clock.nowMs",
        function(ports)
            return type(ports.clock.nowMs()) == "number"
        end,
    },
    {
        "game.day",
        function(ports)
            local day, minute = ports.game.day()
            return type(day) == "number" and type(minute) == "number"
        end,
    },
    {
        "game.timeScale",
        function(ports)
            return type(ports.game.timeScale()) == "number"
        end,
    },
    {
        "game.loadedMods",
        function(ports)
            return isList(ports.game.loadedMods())
        end,
    },
    {
        "fleet.list",
        function(ports)
            local cards = ports.fleet.list()
            if not isList(cards) then
                return false
            end
            for index = 1, #cards do
                if type(cards[index].id) ~= "string" or type(cards[index].name) ~= "string" then
                    return false, "card " .. index .. " has no id or name"
                end
            end
            return true, #cards .. " vehicles"
        end,
    },
    {
        "ai.activeJobs",
        function(ports)
            local jobs = ports.ai.activeJobs()
            return isList(jobs), isList(jobs) and (#jobs .. " jobs") or nil
        end,
    },
    {
        "fields.list",
        function(ports)
            local fields = ports.fields.list()
            return isList(fields), isList(fields) and (#fields .. " owned fields") or nil
        end,
    },
    {
        "fields.rules",
        function(ports)
            local rules = ports.fields.rules()
            return type(rules) == "table" and type(rules.plough) == "boolean"
        end,
    },
    {
        "fields.scan",
        function(ports)
            local fields = ports.fields.list()
            if #fields == 0 then
                return nil, "no owned field"
            end
            local snapshot = ports.fields.scan(fields[1].id)
            if type(snapshot) ~= "table" then
                return false, "no reading for field " .. tostring(fields[1].id)
            end
            return true, "field " .. tostring(fields[1].id) .. " is " .. tostring(snapshot.stage)
        end,
    },
    {
        "animals.list",
        function(ports)
            local pens = ports.animals.list()
            return isList(pens), isList(pens) and (#pens .. " pens") or nil
        end,
    },
    {
        "render.screen",
        function(ports)
            local width, height = ports.render.screen()
            return width == 1920 and type(height) == "number" and height > 0
        end,
    },
    {
        "render.textWidth",
        function(ports)
            local width = ports.render.textWidth(28, "Taca")
            return type(width) == "number" and width > 0
        end,
    },
}

-- A switch that must read back after it is flipped, and is then put back.
local SWITCHES = {
    { "vehicle.lights", "lightsOn" },
    { "vehicle.beacon", "beaconOn" },
}

local function record(results, name, ok, detail)
    local status = "SKIP"
    if ok == true then
        status = "PASS"
    elseif ok == false then
        status = "FAIL"
    end
    results[#results + 1] = { name = name, status = status, detail = detail }
end

local function checkReads(results, ports)
    for index = 1, #READS do
        local name, fn = READS[index][1], READS[index][2]
        local called, ok, detail = pcall(fn, ports)
        if called then
            record(results, name, ok, detail)
        else
            record(results, name, false, tostring(ok))
        end
    end
end

local function checkSwitches(results, services, state)
    -- Flipping and putting back happen in the same instant, which the rate limit between
    -- presses of one command (CMD-6) would refuse and leave the switch flipped.
    local registry = services.registry
    local interval = registry.minIntervalMs
    registry:setMinInterval(0)
    for index = 1, #SWITCHES do
        local id, field = SWITCHES[index][1], SWITCHES[index][2]
        if state.vehicle == nil then
            record(results, id, nil, "not in a vehicle")
        else
            local was = state.vehicle[field] == true
            local flipped = services.dispatch(id, { on = not was }, "check")
            local back = services.dispatch(id, { on = was }, "check")
            if flipped.ok and back.ok then
                record(results, id, true)
            else
                record(results, id, false, tostring(flipped.reason or back.reason))
            end
        end
    end
    registry:setMinInterval(interval)
end

-- Every command must answer canRun without an error; a refusal with a reason is a pass.
local function checkCommands(results, services, state)
    local broken = {}
    local defs = services.registry:list()
    for index = 1, #defs do
        local _, reason = services.registry:canRun(defs[index].id, state)
        if reason == "engine_error" then
            broken[#broken + 1] = defs[index].id
        end
    end
    record(results, "commands.canRun", #broken == 0, table.concat(broken, ", "))
end

-- D11, D14: the wheel layout and the command catalogue pass their own audits in the game
-- too, against the real ports.
local function checkCatalogue(results, services)
    local wheelOk, wheelProblems = Taca.WheelConfig.validate()
    record(results, "wheel.layout", wheelOk, table.concat(wheelProblems, "; "))
    local actionsOk, actionsProblems = Taca.ActionsConfig.validate()
    record(results, "actions.layout", actionsOk, table.concat(actionsProblems, "; "))
    local auditOk, auditProblems = Taca.Commands.audit(services.registry, services.ports)
    record(results, "commands.audit", auditOk, table.concat(auditProblems, "; "))
end

local function checkVehicle(results, state)
    local vehicle = state.vehicle
    if vehicle == nil then
        record(results, "vehicle.snapshot", nil, "not in a vehicle")
        return
    end
    local sound = type(vehicle.id) == "string"
        and type(vehicle.speedKph) == "number"
        and type(vehicle.motorOn) == "boolean"
        and type(vehicle.tools) == "table"
    record(results, "vehicle.snapshot", sound, tostring(vehicle.name))
    if #vehicle.tools == 0 then
        record(results, "vehicle.tools", nil, "no tool attached")
    else
        local tool = vehicle.tools[1]
        record(
            results,
            "vehicle.tools",
            type(tool.id) == "string" and type(tool.kind) == "string",
            #vehicle.tools .. " attached, first is " .. tostring(tool.kind)
        )
    end
end

-- Returns { results = { { name, status, detail }, ... }, passed, failed, skipped }.
function InGameCheck.run(services)
    local results = {}
    local state = services.state()
    checkReads(results, services.ports)
    checkVehicle(results, state)
    checkSwitches(results, services, state)
    checkCommands(results, services, state)
    checkCatalogue(results, services)
    local failures = Taca.Safe.failures()
    record(results, "engine calls", #failures == 0, table.concat(failures, ", "))

    local summary = { results = results, passed = 0, failed = 0, skipped = 0 }
    for index = 1, #results do
        local status = results[index].status
        if status == "PASS" then
            summary.passed = summary.passed + 1
        elseif status == "FAIL" then
            summary.failed = summary.failed + 1
        else
            summary.skipped = summary.skipped + 1
        end
    end
    return summary
end

-- One line per check, then the verdict, so a later session can read the run from log.txt.
function InGameCheck.lines(summary)
    local lines = { "check begin" }
    for index = 1, #summary.results do
        local result = summary.results[index]
        local line = "check " .. result.name .. ": " .. result.status
        if result.detail ~= nil and result.detail ~= "" then
            line = line .. " (" .. result.detail .. ")"
        end
        lines[#lines + 1] = line
    end
    lines[#lines + 1] = string.format(
        "check end: %d passed, %d failed, %d skipped",
        summary.passed,
        summary.failed,
        summary.skipped
    )
    return lines
end

Taca.InGameCheck = InGameCheck
