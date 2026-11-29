-- The bridge port against the engine stand-ins: files under modSettings/FS25_Taca/bridge/
-- read through the XML API, a pipe and two JSON files written through io.open.

local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Shellio = require("spec.support.engine.shellio")

describe("BridgeAdapter", function()
    local engine, rec, bridge, lifecycle, written, opened, pipe, failures

    local PROFILE = "C:/Profile/FarmingSimulator2025/"
    local DIR = PROFILE .. "modSettings/FS25_Taca/bridge/"
    local SESSION = DIR .. "session.xml"
    local COMMAND = DIR .. "command.xml"

    -- An io.open that hands out one pipe and stores files, recording what was asked for.
    local function open(path, mode)
        opened[#opened + 1] = { path, mode }
        if path == Taca.BridgeAdapter.PIPE then
            if pipe.refused then
                return nil, "no such pipe"
            end
            pipe.closed = false
            local handle = {}
            function handle:write(text)
                if pipe.broken then
                    error("broken pipe")
                end
                pipe.pending[#pipe.pending + 1] = text
            end
            function handle:flush()
                for _, text in ipairs(pipe.pending) do
                    pipe.lines[#pipe.lines + 1] = text
                end
                pipe.pending = {}
            end
            function handle:close()
                pipe.closed = true
            end
            return handle
        end
        return Shellio.memoryOpen(written)(path, mode)
    end

    local function build(deps)
        local groups
        groups, lifecycle = Taca.BridgeAdapter.new(engine, deps or { open = open })
        bridge = groups.bridge
    end

    local function session(attrs)
        rec.files[SESSION] = { root = "session", attrs = attrs }
    end

    local function command(attrs)
        rec.files[COMMAND] = { root = "command", attrs = attrs }
    end

    before_each(function()
        Load.groups({ "core", "engine" })
        FakeEngine.install()
        rec = Shellio.install(FakeEngine, { profile = PROFILE })
        engine = Taca.Engine.new()
        written, opened, failures = {}, {}, {}
        pipe = { lines = {}, pending = {}, closed = true, refused = false, broken = false }
        build()
    end)

    after_each(function()
        assert.equals(0, rec.liveXml)
        assert.same(failures, Taca.Safe.failures())
        FakeEngine.uninstall()
    end)

    it("fills exactly the bridge group of the ports contract", function()
        local names = {}
        for name in pairs(bridge) do
            names[#names + 1] = name
        end
        table.sort(names)
        local listed = Taca.Util.copy(Taca.EnginePorts.CONTRACT.bridge)
        table.sort(listed)
        assert.same(listed, names)
    end)

    describe("the folder", function()
        it("is modSettings/FS25_Taca/bridge/, which the mod does not create", function()
            assert.equals(DIR, bridge.dir())
            bridge.readSession()
            bridge.readCommand()
            bridge.writeFile("state.json", "{}")
            assert.same({
                PROFILE .. "modSettings/",
                PROFILE .. "modSettings/FS25_Taca/",
            }, rec.folders)
        end)

        it("is unknown without a profile path, and then nothing is read or written", function()
            FakeEngine.define("getUserProfileAppPath", nil)
            assert.is_nil(bridge.dir())
            assert.is_nil(bridge.readSession())
            assert.is_nil(bridge.readCommand())
            assert.is_true(bridge.clearCommand())
            assert.same({ false, "failed" }, { bridge.writeFile("state.json", "{}") })
            assert.same({}, written)
        end)
    end)

    describe("readSession", function()
        it("is nil, and loads no XML, while the companion has written no file (BRG-5)", function()
            assert.is_nil(bridge.readSession())
            assert.equals(0, rec.loads)
        end)

        it("returns the three attributes as the companion wrote them", function()
            session({
                ["session#id"] = "a1b2",
                ["session#beat"] = "17",
                ["session#protocol"] = "1",
            })
            assert.same({ id = "a1b2", beat = "17", protocol = "1" }, bridge.readSession())
        end)

        it("is nil for a file without an id", function()
            session({ ["session#beat"] = "17" })
            assert.is_nil(bridge.readSession())
        end)

        it("leaves the session file in place", function()
            session({ ["session#id"] = "a", ["session#beat"] = "1" })
            bridge.readSession()
            assert.is_not_nil(rec.files[SESSION])
            assert.same({}, rec.deleted)
        end)

        it("is nil in a game without fileExists or without XMLFile", function()
            session({ ["session#id"] = "a", ["session#beat"] = "1" })
            FakeEngine.define("XMLFile", nil)
            assert.is_nil(bridge.readSession())
            FakeEngine.define("fileExists", nil)
            assert.is_nil(bridge.readSession())
        end)
    end)

    describe("readCommand", function()
        it("is nil, and loads no XML, when no command waits", function()
            assert.is_nil(bridge.readCommand())
            assert.equals(0, rec.loads)
            assert.same({}, rec.deleted)
        end)

        it("returns the attribute strings and deletes the file", function()
            command({
                ["command#id"] = "k7",
                ["command#req"] = "r7",
                ["command#name"] = "vehicle.lights",
                ["command#source"] = "voice",
                ["command.arg(0)#key"] = "on",
                ["command.arg(0)#type"] = "b",
                ["command.arg(0)#value"] = "true",
                ["command.arg(1)#key"] = "n",
                ["command.arg(1)#type"] = "n",
                ["command.arg(1)#value"] = "2",
            })
            assert.same({
                id = "k7",
                req = "r7",
                name = "vehicle.lights",
                source = "voice",
                args = {
                    { key = "on", type = "b", value = "true" },
                    { key = "n", type = "n", value = "2" },
                },
            }, bridge.readCommand())
            assert.is_nil(rec.files[COMMAND])
            assert.same({ COMMAND }, rec.deleted)
        end)

        it("stops at sixteen arguments", function()
            local attrs = { ["command#id"] = "k", ["command#name"] = "x" }
            for index = 0, 40 do
                attrs["command.arg(" .. index .. ")#key"] = "a" .. index
                attrs["command.arg(" .. index .. ")#type"] = "s"
                attrs["command.arg(" .. index .. ")#value"] = "v"
            end
            command(attrs)
            assert.equals(16, #bridge.readCommand().args)
        end)

        it("deletes a file it cannot read, so the next command can land", function()
            command({ ["command#id"] = "k" })
            XMLFile.loadIfExists = function()
                return nil
            end
            assert.is_nil(bridge.readCommand())
            assert.is_nil(rec.files[COMMAND])
        end)

        it("does not throw when the XML reader does", function()
            local lines = Load.captureLog("warn")
            XMLFile.loadIfExists = function()
                error("bad xml")
            end
            for _ = 1, 3 do
                command({ ["command#id"] = "k" })
                assert.is_nil(bridge.readCommand())
                assert.is_nil(rec.files[COMMAND])
            end
            -- said once, however often it happens
            assert.equals(1, #lines)
            failures = { "XMLFile.loadIfExists" }
        end)
    end)

    describe("clearCommand", function()
        it("deletes a waiting command and is quiet when there is none", function()
            assert.is_true(bridge.clearCommand())
            assert.same({}, rec.deleted)
            command({ ["command#id"] = "old" })
            assert.is_true(bridge.clearCommand())
            assert.is_nil(rec.files[COMMAND])
        end)
    end)

    describe("the pipe", function()
        it("is opened for writing by its fixed name", function()
            assert.equals("\\\\.\\pipe\\FS25_Taca", Taca.BridgeAdapter.PIPE)
            assert.is_true(bridge.openPipe())
            assert.same({ { Taca.BridgeAdapter.PIPE, "w" } }, opened)
        end)

        it("gives no handle while no companion hosts it", function()
            pipe.refused = true
            assert.same({ false, "failed" }, { bridge.openPipe() })
            assert.same({ false, "failed" }, { bridge.writePipe("x\n") })
        end)

        it("writes and flushes each line", function()
            bridge.openPipe()
            assert.is_true(bridge.writePipe("one\n"))
            assert.is_true(bridge.writePipe("two\n"))
            assert.same({ "one\n", "two\n" }, pipe.lines)
            assert.same({}, pipe.pending)
        end)

        it("drops the handle when a write fails, without reporting an error", function()
            bridge.openPipe()
            pipe.broken = true
            assert.same({ false, "failed" }, { bridge.writePipe("x\n") })
            assert.is_true(pipe.closed)
            pipe.broken = false
            assert.same({ false, "failed" }, { bridge.writePipe("x\n") })
            assert.same({}, pipe.lines)
        end)

        it("closes the old handle before opening again", function()
            bridge.openPipe()
            pipe.closed = false
            bridge.openPipe()
            assert.equals(2, #opened)
            assert.is_false(pipe.closed)
            bridge.closePipe()
            assert.is_true(pipe.closed)
            assert.is_true(bridge.closePipe())
        end)

        it("is closed when the mod unloads", function()
            bridge.openPipe()
            lifecycle.stop()
            assert.is_true(pipe.closed)
            assert.is_nil(lifecycle.start)
        end)

        it("is not supported in a game without io.open", function()
            build({})
            local realIo = _G.io
            _G.io = nil
            local answer = { bridge.openPipe() }
            local wrote = { bridge.writeFile("state.json", "{}") }
            _G.io = realIo
            assert.same({ false, "not_supported" }, answer)
            assert.same({ false, "not_supported" }, wrote)
        end)
    end)

    describe("writeFile", function()
        it("writes state.json and commands.json into the bridge folder", function()
            assert.is_true(bridge.writeFile("state.json", '{"a":1}'))
            assert.is_true(bridge.writeFile("commands.json", "{}"))
            assert.same(
                { [DIR .. "state.json"] = '{"a":1}', [DIR .. "commands.json"] = "{}" },
                written
            )
        end)

        it("refuses every other name", function()
            for _, name in ipairs({
                "session.xml",
                "command.xml",
                "../x.json",
                "state.json.bak",
                "",
            }) do
                assert.same({ false, "failed" }, { bridge.writeFile(name, "x") })
            end
            assert.same({}, written)
            assert.same({}, opened)
        end)

        it("closes the file when the write throws", function()
            local closed = 0
            build({
                open = function()
                    return {
                        write = function()
                            error("disk full")
                        end,
                        close = function()
                            closed = closed + 1
                        end,
                    }
                end,
            })
            assert.same({ false, "failed" }, { bridge.writeFile("state.json", "{}") })
            assert.equals(1, closed)
            failures = { "bridge.file.write" }
        end)

        it("fails quietly when the file cannot be opened", function()
            build({
                open = function()
                    return nil, "denied"
                end,
            })
            assert.same({ false, "failed" }, { bridge.writeFile("state.json", "{}") })
        end)
    end)
end)
