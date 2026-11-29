local Helper = require("spec.commands.helper")
local Load = require("spec.support.load")

-- ARCHITECTURE §6, "Command catalogue", row by row.
local CATALOGUE = {
    "vehicle.engine",
    "vehicle.stop",
    "vehicle.speed.up",
    "vehicle.speed.down",
    "vehicle.speed.set",
    "vehicle.cruise",
    "vehicle.lights",
    "vehicle.beacon",
    "vehicle.direction",
    "vehicle.camera",
    "vehicle.lookbehind",
    "tool.lower",
    "tool.fold",
    "tool.power",
    "tool.attach",
    "tool.unload",
    "tool.pipe",
    "tool.cover",
    "tool.next",
    "assist.worker",
    "assist.steer",
    "assist.lines",
    "fleet.next",
    "fleet.prev",
    "fleet.enter",
    "fleet.leave",
    "fleet.picker",
    "mode.look",
    "mode.tool",
    "mode.toolaxes",
    "mode.walk",
    "walk.stop",
    "walk.faster",
    "walk.slower",
    "foot.enter",
    "smart.click",
    "work.start",
    "work.stop",
    "game.wheel",
    "game.board",
    "game.pause",
    "game.time.faster",
    "game.time.slower",
    "game.save",
    "worker.stop",
    "worker.send",
    "field.show",
    "board.dismiss",
    "wheel.more",
    "overlay.close",
    "game.settings",
    "game.actions",
    "speech.again",
    "speech.read",
    "voice.listen",
    "voice.heard",
}

-- The contexts the catalogue table gives; anything else is a drift between code and doc.
local CONTEXTS = {
    ["foot.enter"] = "foot",
    ["mode.walk"] = "foot",
    ["walk.stop"] = "foot",
    ["walk.faster"] = "foot",
    ["walk.slower"] = "foot",
}
local ANY = {
    "fleet.next",
    "fleet.prev",
    "fleet.enter",
    "fleet.picker",
    "smart.click",
    "game.wheel",
    "game.board",
    "game.pause",
    "game.time.faster",
    "game.time.slower",
    "game.save",
    "worker.stop",
    "worker.send",
    "field.show",
    "board.dismiss",
    "wheel.more",
    "overlay.close",
    "game.settings",
    "game.actions",
    "speech.again",
    "speech.read",
    "voice.listen",
    "voice.heard",
}
for _, id in ipairs(ANY) do
    CONTEXTS[id] = "any"
end

local REPEATABLE = {
    ["vehicle.stop"] = true,
    ["vehicle.speed.up"] = true,
    ["vehicle.speed.down"] = true,
    ["walk.stop"] = true,
    ["walk.faster"] = true,
    ["walk.slower"] = true,
}

describe("command catalogue", function()
    local h

    before_each(function()
        h = Helper.new()
    end)

    it("passes the audit (D14, N5)", function()
        local ok, problems = Taca.Commands.audit(h.reg, h.ports)
        assert.same({}, problems)
        assert.is_true(ok)
    end)

    it("registers exactly the commands of ARCHITECTURE §6", function()
        local registered = {}
        for _, def in ipairs(h.reg:list()) do
            registered[#registered + 1] = def.id
        end
        table.sort(registered)
        local expected = {}
        for index = 1, #CATALOGUE do
            expected[index] = CATALOGUE[index]
        end
        table.sort(expected)
        assert.same(expected, registered)
    end)

    it("gives each command the catalogue's context", function()
        for _, id in ipairs(CATALOGUE) do
            assert.equals(CONTEXTS[id] or "vehicle", h.reg:get(id).context, id)
        end
    end)

    it("exempts only Stop and the step commands from the rate limit", function()
        for _, def in ipairs(h.reg:list()) do
            assert.equals(REPEATABLE[def.id] == true, def.repeatable == true, def.id)
        end
    end)

    it("labels every command in at most 3 words, with a speak variant (CMD-1, ACT-4)", function()
        for _, def in ipairs(h.reg:list()) do
            local entry = Taca.Strings.TABLES.en[def.string]
            assert.is_not_nil(entry, def.string)
            assert.is_true(Taca.Util.wordCount(entry.label) <= 3, def.id .. ": " .. entry.label)
            assert.is_true(#entry.speak > 0, def.id)
        end
    end)

    it("gives every command a group and an icon", function()
        for _, def in ipairs(h.reg:list()) do
            assert.equals("string", type(def.group), def.id)
            assert.equals("string", type(def.icon), def.id)
        end
    end)

    it("has every Action Wheel command registered", function()
        for _, id in ipairs(Taca.WheelConfig.commandIds()) do
            assert.is_not_nil(h.reg:get(id), id)
        end
    end)

    -- The wheel calls canRun for every slice every frame: it must not touch the game.
    it("canRun never calls a port that changes anything", function()
        h.world:addVehicle({ id = "t2" })
        h.world.enterTarget = { id = "t2", name = "Other" }
        local footState = h.services.state()
        h.tractor({ hasToolAxes = true, attachTarget = { id = "p", name = "Plough" } })
        h.world:addTool("t1", { id = "s1", canFold = true })
        local vehicleState = h.services.state()
        h.world:clearCalls()
        for _, def in ipairs(h.reg:list()) do
            h.reg:canRun(def.id, footState)
            h.reg:canRun(def.id, vehicleState)
        end
        assert.same({}, h.world.calls)
    end)
end)

describe("command purity", function()
    local ALLOWED = {
        "assert",
        "error",
        "getmetatable",
        "ipairs",
        "math",
        "next",
        "pairs",
        "pcall",
        "rawequal",
        "rawget",
        "rawset",
        "select",
        "setmetatable",
        "string",
        "table",
        "tonumber",
        "tostring",
        "type",
        "unpack",
    }

    -- ARCHITECTURE §1 rule 2: commands never touch a game global, at load or at run time.
    it("loads and runs every command file using only the standard library and Taca", function()
        local h = Helper.new()
        local env = { Taca = Taca }
        for _, name in ipairs(ALLOWED) do
            env[name] = _G[name]
        end
        setmetatable(env, {
            __index = function(_, key)
                error("command code read the global '" .. tostring(key) .. "'", 2)
            end,
            __newindex = function(_, key)
                error("command code wrote the global '" .. tostring(key) .. "'", 2)
            end,
        })
        for _, file in ipairs(Taca.MANIFEST.commands) do
            local chunk = assert(loadfile(Load.ROOT .. file))
            setfenv(chunk, env)
            local ok, problem = pcall(chunk)
            assert.is_true(ok, file .. ": " .. tostring(problem))
        end
        -- Run the sandboxed definitions so a global read inside a run is caught too.
        local reg = Taca.CommandRegistry.new({ minIntervalMs = 0 })
        h.services.registry = reg
        h.services.sequencer = Taca.Sequencer.new(reg)
        h.services.dispatch = function(id, args, source)
            return reg:dispatch(id, h.services.state(), args, source)
        end
        Taca.Commands.registerAll(reg, h.services)
        local logged = Load.captureLog("error")
        h.tractor({ attachTarget = { id = "p", name = "Plough" } })
        h.world:addTool("t1", { id = "s1", canFold = true })
        for _, def in ipairs(reg:list()) do
            reg:dispatch(def.id, h.services.state(), {}, "test")
        end
        h.world:leave()
        for _, def in ipairs(reg:list()) do
            reg:dispatch(def.id, h.services.state(), {}, "test")
        end
        assert.same({}, logged)
    end)
end)

-- Many presses in any order, with any arguments, against a busy farm: nothing throws and every
-- result is a boolean with a known reason (CMD-3).
describe("command property: 500 random presses", function()
    it("never throws and always answers with a known reason", function()
        local h = Helper.new({ minIntervalMs = 250 })
        local world = h.world
        local logged = Load.captureLog("error")

        world:addVehicle({ id = "t1", name = "Fendt 942", hasToolAxes = true })
        world:addTool("t1", { id = "s1", kind = "seeder", canFold = true, workKph = 15 })
        world:addTool("t1", { id = "w1", kind = "trailer", canTip = true, hasCover = true })
        world:addVehicle({
            id = "c1",
            name = "Combine",
            canStartWorker = false,
            assistAvailable = false,
            attachTarget = { id = "h1", name = "Header", kind = "header", hasPipe = true },
        })
        world.fields = { { id = 1, name = "Field 1" } }
        world.foldDelayMs = 1500
        world.enterTarget = { id = "t1", name = "Fendt 942" }
        world:enter("t1")
        h.services.settings:set("input.smartClick", true)

        -- Park–Miller LCG, fixed seed, so a failure reproduces exactly.
        local seed = 20261129
        local function random(n)
            seed = (seed * 16807) % 2147483647
            return seed % n + 1
        end
        local function pick(list)
            return list[random(#list)]
        end

        local VALUES = { true, false, "yes", 0, -1, 1, 3, 12.5, 99, "t1", "c1", "s1", "zz", "" }
        local KEYS = { "on", "all", "toolId", "id", "kph", "direction", "detach", "jobId", "key" }
        local SOURCES = { "mouse", "wheel", "board", "console", "voice" }

        local ids = {}
        for _, def in ipairs(h.reg:list()) do
            ids[#ids + 1] = def.id
        end
        ids[#ids + 1] = "no.such.command"

        local succeeded = {}
        local okCount = 0
        for _ = 1, 500 do
            local args = nil
            if random(4) > 1 then
                args = {}
                for _ = 1, random(3) do
                    args[pick(KEYS)] = pick(VALUES)
                end
            end
            local id = pick(ids)
            local result = h.run(id, args, pick(SOURCES))
            assert.equals("boolean", type(result.ok), id)
            if result.ok then
                okCount = okCount + 1
                succeeded[id] = true
            else
                assert.is_true(
                    Taca.Reasons.isCode(result.reason),
                    id .. ": " .. tostring(result.reason)
                )
                assert.are_not.equal("engine_error", result.reason, id)
            end
            h.tick(random(400))
        end
        assert.same({}, logged)
        -- Not vacuous: the presses reached real work, not only refusals.
        assert.is_true(okCount >= 100, "only " .. okCount .. " presses succeeded")
        assert.is_true(#Taca.Util.sortedKeys(succeeded) >= 25, "too few commands succeeded")
    end)
end)
