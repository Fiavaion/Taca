-- Console commands (DIA-2, DIA-3, DIA-4): they dispatch through the same registry as every
-- other input, so the console can do nothing the player cannot.

local AppHelper = require("spec.app.app_helper")
local Load = require("spec.support.load")

describe("ConsoleCommands", function()
    local ctx, world

    local function farm(inVehicle, setup)
        ctx = AppHelper.new({
            setup = function(w)
                AppHelper.tractor(w, "t1")
                AppHelper.seeder(w, "t1")
                if inVehicle then
                    w:enter("t1")
                end
                if setup ~= nil then
                    setup(w)
                end
            end,
        })
        world = ctx.world
        ctx:frame()
    end

    local function console(name, text)
        return world.console[name].fn(text or "")
    end

    describe("parseArgs", function()
        local parse

        before_each(function()
            Load.upTo("app")
            parse = Taca.ConsoleCommands.parseArgs
        end)

        it("reads booleans, numbers and text", function()
            assert.same(
                { on = true, all = false, kph = 12.5, id = "abc", neg = -3 },
                parse({ "on=true", "all=false", "kph=12.5", "id=abc", "neg=-3" })
            )
        end)

        it("ignores a word with no equals sign or no key", function()
            assert.same({ on = true }, parse({ "stray", "on=true", "=x" }))
            assert.same({}, parse({ "stray", "=x", "a b" }))
        end)

        it("keeps text that only looks a little like a number", function()
            assert.same({ id = "12abc", name = "true1" }, parse({ "id=12abc", "name=true1" }))
        end)

        it("keeps an empty value as empty text and splits only at the first equals", function()
            assert.same({ key = "", expr = "a=b" }, parse({ "key=", "expr=a=b" }))
        end)

        it("returns nothing for no words", function()
            assert.same({}, parse({}))
        end)

        it("lets the later word win for a repeated key", function()
            assert.same({ kph = 9 }, parse({ "kph=3", "kph=9" }))
        end)
    end)

    describe("tacaRun", function()
        it("runs a command and says ok", function()
            farm(true)
            assert.equals("vehicle.lights: ok", console("tacaRun", "vehicle.lights"))
            assert.is_true(ctx:vehicle().lightsOn)
        end)

        it("passes key=value arguments", function()
            farm(true)
            assert.equals(
                "vehicle.speed.set: ok",
                console("tacaRun", "vehicle.speed.set kph=12 direction=-1")
            )
            ctx:frame()
            assert.equals(12, ctx:vehicle().targetKph)
            assert.equals(-1, ctx:vehicle().targetDirection)
        end)

        it("forces a toggle with on=", function()
            farm(true)
            console("tacaRun", "vehicle.lights on=true")
            ctx:frames(20)
            assert.equals(
                "vehicle.lights: already (Already done)",
                console("tacaRun", "vehicle.lights on=true")
            )
            assert.is_true(ctx:vehicle().lightsOn)
        end)

        it("says the reason code and the plain words when a command fails", function()
            farm(false)
            assert.equals(
                "vehicle.lights: wrong_context (Not here)",
                console("tacaRun", "vehicle.lights")
            )
        end)

        it("names an unknown command", function()
            farm(true)
            assert.equals(
                "no.such.command: unknown_command (Not a command)",
                console("tacaRun", "no.such.command")
            )
        end)

        it("explains itself when given nothing", function()
            farm(true)
            assert.matches("usage: tacaRun", console("tacaRun", ""))
            assert.matches("usage: tacaRun", console("tacaRun", "   "))
        end)

        it("is limited by the same rate limit as every other source", function()
            farm(true)
            console("tacaRun", "vehicle.lights")
            assert.matches("too_soon", console("tacaRun", "vehicle.lights"))
        end)

        it("is recorded as coming from the console", function()
            farm(true)
            local sources = {}
            ctx.app.services.registry:onResult(function(result)
                sources[#sources + 1] = result.source
            end)
            console("tacaRun", "vehicle.beacon")
            assert.same({ "console" }, sources)
        end)

        it("cannot do what the player cannot", function()
            farm(true)
            for _, id in ipairs({ "sell.all", "buy.vehicle", "delete.save", "reset.game" }) do
                assert.matches("unknown_command", console("tacaRun", id))
            end
        end)

        it("never throws, even when a port does", function()
            farm(true)
            ctx.ports.vehicle.setLights = function()
                error("boom")
            end
            assert.matches("engine_error", console("tacaRun", "vehicle.lights"))
        end)
    end)

    describe("tacaList", function()
        it("lists every command with its context and why it cannot run", function()
            farm(false)
            local lines = {}
            for line in console("tacaList"):gmatch("[^\n]+") do
                lines[#lines + 1] = line
            end
            local defs = ctx.app.services.registry:list()
            assert.equals(#defs, #lines)
            for index, def in ipairs(defs) do
                assert.is_truthy(lines[index]:find(def.id, 1, true), def.id)
                assert.is_truthy(lines[index]:find(def.context, 1, true), def.id)
            end
            local byId = {}
            for _, line in ipairs(lines) do
                byId[line:match("^(%S+)")] = line
            end
            assert.matches("wrong_context", byId["vehicle.lights"])
            assert.matches("yes$", byId["game.board"])
            assert.matches("nothing_in_range", byId["foot.enter"])
        end)

        it("shows what can run in a vehicle", function()
            farm(true)
            local text = console("tacaList")
            assert.matches("vehicle.lights%s+vehicle%s+yes", text)
            assert.matches("mode.walk%s+foot%s+wrong_context", text)
            assert.matches("mode.tool%s+vehicle%s+not_supported", text)
        end)

        it("shows a command that is turned off", function()
            farm(true)
            assert.matches("smart.click%s+any%s+disabled", console("tacaList"))
        end)
    end)

    describe("tacaDump (DIA-3)", function()
        it("writes the state file and says where", function()
            farm(true)
            assert.equals("written: fake/modSettings/FS25_Taca/diag/state.txt", console("tacaDump"))
            assert.is_string(world.diag["state.txt"])
        end)

        it("holds the mode, the vehicle and its tools", function()
            farm(true)
            console("tacaDump")
            local text = world.diag["state.txt"]
            assert.matches('mode: "drive"', text)
            assert.matches('name: "Fendt 942 Vario"', text)
            assert.matches('id: "t1"', text)
            assert.matches('name: "Seeder"', text)
            assert.matches('kind: "seeder"', text)
        end)

        it("holds the active jobs", function()
            farm(true)
            world:addJob({
                jobId = 7,
                vehicleId = "t1",
                vehicleName = "Fendt 942 Vario",
                kind = "fieldwork",
            })
            ctx:frames(80)
            console("tacaDump")
            local jobs = world.diag["state.txt"]:match("# jobs\n(.-)\n\n# ")
            assert.matches("jobId: 7", jobs)
            assert.matches('vehicleId: "t1"', jobs)
        end)

        it("holds the attention items", function()
            farm(true)
            world:addJob({ jobId = 7, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            world:stopJob(7, "out_of_fill")
            console("tacaDump")
            local attention = world.diag["state.txt"]:match("# attention\n(.-)\n\n# ")
            assert.matches('key: "worker:t1"', attention)
            assert.matches("attn.worker.out_of_fill", attention)
        end)

        it("holds the settings and the engine failures", function()
            farm(true)
            Taca.Safe.call("some.port", function()
                error("x")
            end)
            console("tacaDump")
            local text = world.diag["state.txt"]
            assert.matches("# settings", text)
            assert.matches("steer.sensitivity: 2", text)
            assert.matches("# engine failures", text)
            assert.matches('"some.port"', text)
        end)

        it("shows the foot context when the player is out", function()
            farm(false)
            console("tacaDump")
            assert.matches('context: "foot"', world.diag["state.txt"])
            assert.matches('mode: "walk"', world.diag["state.txt"])
        end)

        it("says so when the file cannot be written", function()
            farm(true)
            ctx.ports.storage.writeDiag = function()
                return false, "disk_full"
            end
            assert.equals("dump failed: disk_full", console("tacaDump"))
        end)
    end)

    describe("tacaOverlay (DIA-4)", function()
        it("toggles on and off and says which", function()
            farm(true)
            assert.equals("debug overlay: on", console("tacaOverlay"))
            assert.equals("debug overlay: off", console("tacaOverlay"))
        end)
    end)

    describe("tacaCheck", function()
        local function checkLines()
            local out = {}
            for _, line in ipairs(ctx.log) do
                local text = line:match("^%[Taca%] %u+ (check .*)$")
                if text ~= nil then
                    out[#out + 1] = text
                end
            end
            return out
        end

        local function joined()
            return table.concat(checkLines(), "\n")
        end

        it("answers with the summary line and logs every check", function()
            farm(true)
            local answer = console("tacaCheck")
            local lines = checkLines()
            assert.equals("check begin", lines[1])
            assert.equals(lines[#lines], answer)
            assert.matches("^check end: %d+ passed, %d+ failed, %d+ skipped$", answer)
        end)

        it("passes everything in a parked vehicle with a tool attached", function()
            farm(true)
            assert.matches("0 failed", console("tacaCheck"))
            assert.matches("check vehicle.snapshot: PASS", joined())
            assert.matches("check vehicle.tools: PASS %(1 attached, first is seeder%)", joined())
            assert.matches("check vehicle.lights: PASS", joined())
            assert.matches("check vehicle.beacon: PASS", joined())
        end)

        it("puts the lights and the beacon back as it found them", function()
            farm(true)
            console("tacaRun", "vehicle.lights")
            ctx:frames(20)
            console("tacaCheck")
            assert.is_true(ctx:vehicle().lightsOn)
            assert.is_false(ctx:vehicle().beaconOn)
        end)

        it("skips the vehicle checks on foot instead of failing", function()
            farm(false)
            local answer = console("tacaCheck")
            assert.matches("check vehicle.snapshot: SKIP %(not in a vehicle%)", joined())
            assert.matches("check vehicle.lights: SKIP", joined())
            assert.matches("check vehicle.beacon: SKIP", joined())
            assert.matches("0 failed", answer)
        end)

        it("skips the tool check when no tool is attached", function()
            farm(true, function(w)
                w.vehicles.t1.tools = {}
            end)
            console("tacaCheck")
            assert.matches("check vehicle.tools: SKIP %(no tool attached%)", joined())
        end)

        it("fails a check whose port throws, and carries on", function()
            farm(true)
            ctx.ports.fleet.list = function()
                error("fleet exploded")
            end
            local answer = console("tacaCheck")
            assert.matches("check fleet.list: FAIL %(.*fleet exploded", joined())
            assert.matches("check animals.list: PASS", joined())
            assert.matches("1 failed", answer)
        end)

        it("fails a read that returns the wrong shape", function()
            farm(true)
            ctx.ports.game.loadedMods = function()
                return "FS25_Taca"
            end
            ctx.ports.ai.activeJobs = function()
                return 5
            end
            ctx.ports.fleet.list = function()
                return { { id = 1, name = "x" } }
            end
            ctx.ports.game.day = function()
                return "monday"
            end
            ctx.ports.render.screen = function()
                return 1280, 720
            end
            local answer = console("tacaCheck")
            assert.matches("check game.loadedMods: FAIL", joined())
            assert.matches("check ai.activeJobs: FAIL", joined())
            assert.matches("check fleet.list: FAIL %(card 1 has no id or name%)", joined())
            assert.matches("check game.day: FAIL", joined())
            assert.matches("check render.screen: FAIL", joined())
            assert.matches("5 failed", answer)
        end)

        it("fails when an engine call has failed since load", function()
            farm(true)
            Taca.Safe.call("input.globalEvents", function()
                error("x")
            end)
            console("tacaCheck")
            assert.matches("check engine calls: FAIL %(input.globalEvents%)", joined())
        end)

        it("reads a field when one is owned", function()
            farm(true, function(w)
                w.fields = { { id = 4, name = "4" } }
                w.fieldScans[4] = { id = 4, name = "4", stage = "growing" }
            end)
            console("tacaCheck")
            assert.matches("check fields.scan: PASS %(field 4 is growing%)", joined())
        end)

        it("fails a field whose scan gives nothing", function()
            farm(true, function(w)
                w.fields = { { id = 4, name = "4" } }
            end)
            console("tacaCheck")
            assert.matches("check fields.scan: FAIL %(no reading for field 4%)", joined())
        end)

        it("changes nothing in the game beyond the two switches it puts back", function()
            farm(true)
            world:clearCalls()
            console("tacaCheck")
            for _, name in ipairs(world:callNames()) do
                assert.is_truthy(name == "vehicle.setLights" or name == "vehicle.setBeacon", name)
            end
        end)

        it("leaves the rate limit between presses as it was", function()
            farm(true)
            console("tacaCheck")
            assert.equals(250, ctx.app.services.registry.minIntervalMs)
        end)
    end)
end)
