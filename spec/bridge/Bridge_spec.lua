-- The mod's end of the bridge (docs/PROTOCOL.md, BRG-1..5), driven through the whole App on
-- the simulated farm: a companion is a session file that keeps changing, a pipe it hosts,
-- and a command file it writes.

local AppHelper = require("spec.app.app_helper")
local decode = require("spec.support.json_decode")

describe("Bridge", function()
    local ctx, world, link

    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({
            settings = options.settings,
            logLevel = options.logLevel,
            setup = function(w)
                AppHelper.tractor(w, "t1")
                if options.setup ~= nil then
                    options.setup(w)
                end
            end,
        })
        world = ctx.world
        link = world.bridge
    end

    -- Game time in steps of 100 ms, the companion's heartbeat once a second.
    local function run(ms, beating)
        local spent = 0
        while spent < ms do
            if beating ~= false and link.session ~= nil and spent % 1000 == 0 then
                world:companionBeat()
            end
            ctx:frame(100)
            spent = spent + 100
        end
    end

    local function connect()
        world:companionStart("s1")
        run(4100)
    end

    local function frames(event)
        local found = {}
        for _, line in ipairs(link.lines) do
            local frame = decode(line)
            if frame.event == event then
                found[#found + 1] = frame
            end
        end
        return found
    end

    local function last(event)
        local found = frames(event)
        return found[#found]
    end

    local function fileFrame(name)
        return decode(link.files[name])
    end

    local function count(name)
        return #world:callNames(name)
    end

    describe("with no companion (BRG-5)", function()
        it("checks for a session every two seconds and does nothing else", function()
            farm()
            world:clearCalls()
            run(10000)
            assert.equals(5, count("bridge.readSession"))
            assert.equals(0, count("bridge.openPipe"))
            assert.equals(0, count("bridge.readCommand"))
            assert.equals(0, count("bridge.writeFile"))
            assert.same({}, link.files)
            assert.is_false(ctx.app.services.bridge:isPresent())
        end)

        it("is not woken by a session file that never changes", function()
            farm()
            world:companionStart("old")
            run(10000, false)
            assert.is_false(ctx.app.services.bridge:isPresent())
            assert.equals(0, count("bridge.openPipe"))
        end)

        it("drops an event instead of keeping it for later", function()
            farm()
            assert.is_false(ctx.app.services.bridge:emit({ event = "say" }))
            connect()
            assert.equals(0, last("state").seq)
            assert.same({}, last("state").recent)
        end)
    end)

    describe("when a companion appears", function()
        it("says hello, lists the commands, then sends state four times a second", function()
            farm()
            connect()
            assert.is_true(ctx.app.services.bridge:isPresent())
            local first = decode(link.lines[1])
            assert.same({
                event = "hello",
                protocol = 1,
                mod = "FS25_Taca",
                modVersion = "0.1.0-test",
            }, first)
            assert.equals("commands", decode(link.lines[2]).event)
            local before = #frames("state")
            run(1000)
            assert.equals(4, #frames("state") - before)
        end)

        it("deletes a command left over from an earlier session before reading any", function()
            farm({
                setup = function(w)
                    w.bridge.command = { id = "old", name = "vehicle.lights" }
                end,
            })
            world:enter("t1")
            connect()
            assert.is_false(world.vehicles.t1.lightsOn)
            assert.is_nil(link.command)
        end)

        it("works from the files alone when the pipe will not open", function()
            farm()
            world:companionStart("s1")
            link.pipeHosted = false
            run(4100)
            assert.same({}, link.lines)
            assert.equals("state", fileFrame("state.json").event)
            assert.equals("commands", fileFrame("commands.json").event)
        end)

        it("tries the pipe again every five seconds while it will not open", function()
            farm()
            world:companionStart("s1")
            link.pipeHosted = false
            run(4100)
            world:clearCalls()
            run(10000)
            assert.equals(2, count("bridge.openPipe"))
            link.pipeHosted = true
            run(5000)
            assert.equals("hello", decode(link.lines[1]).event)
        end)

        it("warns once when the companion speaks another protocol", function()
            farm()
            world:companionStart("s1", "2")
            run(8000)
            local warnings = 0
            for _, line in ipairs(ctx.log) do
                if line:find("protocol", 1, true) ~= nil then
                    warnings = warnings + 1
                end
            end
            assert.equals(1, warnings)
            assert.is_true(ctx.app.services.bridge:isPresent())
        end)
    end)

    describe("the state frame", function()
        it("carries what PROTOCOL.md lists, on the pipe and in the file", function()
            farm({ settings = { ["speech.enabled"] = true, ["speech.ratePct"] = 115 } })
            world:enter("t1")
            connect()
            local frame = last("state")
            assert.equals(1, frame.protocol)
            assert.equals("0.1.0-test", frame.modVersion)
            assert.equals(link.dir, frame.dir)
            assert.equals("en", frame.language)
            assert.same({
                speech = true,
                ratePct = 115,
                volumePct = 100,
                voice = false,
                saveClips = false,
            }, frame.settings)
            assert.equals("vehicle", frame.context)
            assert.equals("drive", frame.mode)
            assert.is_nil(frame.overlay)
            assert.is_false(frame.paused)
            assert.equals("t1", frame.vehicle.id)
            assert.equals(0, frame.vehicle.setKph)
            assert.is_false(frame.vehicle.workerActive)
            assert.same({ attention = 0, working = 0, next = 0 }, frame.board)
            assert.is_false(frame.listening)
            assert.same(frame, fileFrame("state.json"))
        end)

        it("counts frames and running time from the load", function()
            farm()
            connect()
            local a = last("state")
            run(1000)
            local b = last("state")
            assert.equals(4, b.n - a.n)
            assert.equals(1000, b.upMs - a.upMs)
        end)

        it("lists exactly the commands that would run now", function()
            farm()
            connect()
            local onFoot = last("state").can
            world:enter("t1")
            run(500)
            local inVehicle = last("state").can
            local function has(list, id)
                for _, item in ipairs(list) do
                    if item == id then
                        return true
                    end
                end
                return false
            end
            assert.is_true(has(onFoot, "mode.walk"))
            assert.is_false(has(onFoot, "vehicle.stop"))
            assert.is_true(has(inVehicle, "vehicle.stop"))
            assert.is_false(has(inVehicle, "mode.walk"))
            local state = ctx.app.services.state()
            for _, id in ipairs(inVehicle) do
                assert.is_true(ctx.app.services.registry:canRun(id, state), id)
            end
        end)

        it("names the open overlay and has no vehicle on foot", function()
            farm()
            connect()
            assert.is_nil(last("state").vehicle)
            ctx:press("board")
            run(500)
            assert.equals("board", last("state").overlay)
            assert.equals("foot", last("state").context)
        end)

        it("keeps going while the game is paused", function()
            farm()
            connect()
            world.paused = true
            local before = #frames("state")
            for _ = 1, 10 do
                world:advance(100)
                world:companionBeat()
                world.draw = {}
                ctx.app:draw()
            end
            assert.equals(4, #frames("state") - before)
            assert.is_true(last("state").paused)
        end)
    end)

    describe("the commands frame", function()
        it("lists the whole registry with label, speak, icon and what can be said", function()
            farm()
            connect()
            local frame = last("commands")
            assert.equals("en", frame.language)
            assert.equals("en", frame.voiceLanguage)
            assert.equals(#ctx.app.services.registry:list(), #frame.items)
            local stop
            for _, item in ipairs(frame.items) do
                if item.id == "vehicle.stop" then
                    stop = item
                end
            end
            assert.same({
                id = "vehicle.stop",
                label = "Stop",
                speak = "Stop",
                icon = "stop",
                phrases = { "stop", "stop the tractor", "halt" },
            }, stop)
            assert.same(frame, fileFrame("commands.json"))
        end)

        it("is sent once, not with every state frame", function()
            farm()
            connect()
            run(3000)
            assert.equals(1, #frames("commands"))
        end)
    end)

    describe("a command from the companion", function()
        local function send(command)
            link.command = command
            run(200)
        end

        it("runs through the registry and is deleted", function()
            farm()
            world:enter("t1")
            connect()
            send({ id = "k1", name = "vehicle.lights" })
            assert.is_true(world.vehicles.t1.lightsOn)
            assert.is_nil(link.command)
        end)

        it("is polled ten times a second", function()
            farm()
            connect()
            world:clearCalls()
            run(1000)
            assert.equals(10, count("bridge.readCommand"))
        end)

        it("takes typed arguments", function()
            farm()
            world:enter("t1")
            connect()
            send({
                id = "k1",
                name = "vehicle.lights",
                args = { { key = "on", type = "b", value = "false" } },
                req = "r1",
            })
            assert.is_false(world.vehicles.t1.lightsOn)
            assert.equals("already", last("ack").reason)
        end)

        it("is answered with an ack that carries the request id", function()
            farm()
            world:enter("t1")
            connect()
            send({ id = "k1", req = "r17", name = "vehicle.lights" })
            local ack = last("ack")
            assert.same({ event = "ack", seq = ack.seq, req = "r17", ok = true }, ack)
        end)

        it("is refused like a click would be, with the reason in words", function()
            farm()
            connect()
            send({ id = "k1", req = "r1", name = "vehicle.lights" })
            local ack = last("ack")
            assert.is_false(ack.ok)
            assert.equals("wrong_context", ack.reason)
            assert.equals(Taca.Strings.label("reason.wrong_context"), ack.text)
        end)

        it("cannot name anything outside the registry (BRG-2)", function()
            farm()
            connect()
            send({ id = "k1", req = "r1", name = "os.execute" })
            assert.equals("unknown_command", last("ack").reason)
        end)

        it("without a request id gets no ack", function()
            farm()
            world:enter("t1")
            connect()
            send({ id = "k1", name = "vehicle.lights" })
            assert.same({}, frames("ack"))
        end)

        it("is ignored when its id is the one just handled", function()
            farm()
            world:enter("t1")
            connect()
            send({ id = "k1", name = "vehicle.lights" })
            run(1000)
            send({ id = "k1", name = "vehicle.lights" })
            assert.is_true(world.vehicles.t1.lightsOn)
            run(1000)
            send({ id = "k2", name = "vehicle.lights" })
            assert.is_false(world.vehicles.t1.lightsOn)
        end)

        it("is marked as coming from the bridge, or from voice when it says so", function()
            farm()
            world:enter("t1")
            connect()
            local sources = {}
            ctx.app.services.registry:onResult(function(result)
                sources[#sources + 1] = result.source
            end)
            send({ id = "k1", name = "vehicle.beacon" })
            send({ id = "k2", name = "vehicle.beacon", source = "voice" })
            send({ id = "k3", name = "vehicle.beacon", source = "mouse" })
            assert.same({ "bridge", "voice", "bridge" }, sources)
        end)

        it("with no name or a bad argument fails and runs nothing", function()
            farm()
            world:enter("t1")
            connect()
            send({ id = "k1", req = "r1" })
            assert.equals("failed", last("ack").reason)
            send({
                id = "k2",
                req = "r2",
                name = "vehicle.lights",
                args = { { key = "on", type = "b", value = "maybe" } },
            })
            assert.equals("r2", last("ack").req)
            assert.equals("failed", last("ack").reason)
            assert.is_false(world.vehicles.t1.lightsOn)
        end)

        it("with a speed that is not a number sets nothing", function()
            farm()
            world:enter("t1")
            connect()
            send({
                id = "k1",
                req = "r1",
                name = "vehicle.speed.set",
                args = { { key = "kph", type = "n", value = "1e999" } },
            })
            assert.equals("failed", last("ack").reason)
            assert.equals(0, ctx.app.services.speed:signedKph())
        end)

        it("that throws inside the port costs that step only, and one log line", function()
            farm()
            connect()
            ctx.ports.bridge.readCommand = function()
                error("boom")
            end
            local before = #frames("state")
            run(2000)
            assert.is_true(ctx.app.services.bridge:isPresent())
            assert.is_true(#frames("state") - before >= 7)
            local warnings = 0
            for _, line in ipairs(ctx.log) do
                if line:find("bridge.command", 1, true) ~= nil then
                    warnings = warnings + 1
                end
            end
            assert.equals(1, warnings)
        end)
    end)

    describe("events", function()
        it("are numbered, sent once on the pipe and kept in the state frame", function()
            farm()
            connect()
            local bridge = ctx.app.services.bridge
            assert.is_true(bridge:emit({ event = "say", speak = "one" }))
            assert.is_true(bridge:emit({ event = "say", speak = "two" }))
            run(300)
            local said = frames("say")
            assert.equals(2, #said)
            assert.same({ 1, 2 }, { said[1].seq, said[2].seq })
            local state = last("state")
            assert.equals(2, state.seq)
            assert.same({ "one", "two" }, { state.recent[1].speak, state.recent[2].speak })
        end)

        it("only the last sixteen are kept", function()
            farm()
            connect()
            for index = 1, 20 do
                ctx.app.services.bridge:emit({ event = "say", speak = tostring(index) })
            end
            run(300)
            local state = last("state")
            assert.equals(16, #state.recent)
            assert.equals(5, state.recent[1].seq)
            assert.equals(20, state.recent[16].seq)
        end)
    end)

    describe("when the companion restarts or leaves", function()
        it("opens the pipe again at once when the session id changes", function()
            farm()
            connect()
            link.lines = {}
            world:companionStart("s2")
            run(2100)
            assert.equals("hello", decode(link.lines[1]).event)
            assert.equals("commands", decode(link.lines[2]).event)
        end)

        it("takes the first command of a restarted companion whatever its id", function()
            farm()
            world:enter("t1")
            connect()
            link.command = { id = "k1", name = "vehicle.lights" }
            run(200)
            world:companionStart("s2")
            run(2100)
            link.command = { id = "k1", name = "vehicle.lights" }
            run(200)
            assert.is_false(world.vehicles.t1.lightsOn)
        end)

        it("stops sending and polling six seconds after the last heartbeat", function()
            farm()
            connect()
            world:companionStop()
            run(8100, false)
            assert.is_false(ctx.app.services.bridge:isPresent())
            assert.is_false(link.pipeOpen)
            world:clearCalls()
            run(4000, false)
            assert.equals(0, count("bridge.writeFile"))
            assert.equals(0, count("bridge.readCommand"))
            assert.equals(0, count("bridge.writePipe"))
        end)

        it("comes back without a reload when the companion returns", function()
            farm()
            connect()
            world:companionStop()
            run(8100, false)
            link.lines = {}
            world:companionStart("s3")
            run(4100)
            assert.is_true(ctx.app.services.bridge:isPresent())
            assert.equals("hello", decode(link.lines[1]).event)
            assert.is_not_nil(last("state"))
        end)

        it("notices a pipe that broke and reconnects after the wait", function()
            farm()
            connect()
            link.pipeOpen = false
            run(1000)
            link.lines = {}
            run(5000)
            assert.equals("hello", decode(link.lines[1]).event)
        end)

        it("closes the pipe when the mod stops", function()
            farm()
            connect()
            assert.is_true(link.pipeOpen)
            ctx.app:stop()
            assert.is_false(link.pipeOpen)
        end)
    end)

    describe("parseCommand", function()
        it("reads strings, numbers and booleans", function()
            local command = Taca.Bridge.parseCommand({
                id = "k1",
                name = "fleet.enter",
                args = {
                    { key = "id", type = "s", value = "t1" },
                    { key = "n", type = "n", value = "2.5" },
                    { key = "on", type = "b", value = "true" },
                },
            })
            assert.is_true(command.valid)
            assert.same({ id = "t1", n = 2.5, on = true }, command.args)
            assert.equals("bridge", command.source)
        end)

        it("marks a file with an unreadable argument as not valid", function()
            for _, arg in ipairs({
                { key = "n", type = "n", value = "x" },
                { key = "n", type = "n", value = "nan" },
                { key = "n", type = "n", value = "inf" },
                { key = "n", type = "n", value = "-inf" },
                { key = "n", type = "n", value = "1e999" },
                { key = "n", type = "n", value = "-1e999" },
                { key = "", type = "s", value = "x" },
                { key = "a", type = "q", value = "x" },
                { key = "a", type = "s" },
            }) do
                local command =
                    Taca.Bridge.parseCommand({ id = "k", req = "r", name = "x", args = { arg } })
                assert.is_false(command.valid)
                assert.equals("r", command.req)
            end
        end)

        it("treats empty attributes as missing", function()
            local command = Taca.Bridge.parseCommand({ id = "", req = "", name = "" })
            assert.is_nil(command.id)
            assert.is_nil(command.req)
            assert.is_false(command.valid)
        end)
    end)
end)
