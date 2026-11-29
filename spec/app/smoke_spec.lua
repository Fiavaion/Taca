local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

describe("App smoke", function()
    local app, ports, world

    local function frame(ms)
        world:advance(ms or 16)
        app:update(ms or 16)
        world.draw = {}
        app:draw()
    end

    before_each(function()
        Load.upTo("app")
        ports, world = FakePorts.new()
        app = Taca.App.new(ports, { version = "0.1.0" })
    end)

    it("starts, runs frames on foot and in a vehicle, and stops, with no engine failure", function()
        local lines = Load.captureLog("warn")
        world:addVehicle({ id = "t1", name = "Fendt 942 Vario" })
        app:start()
        app:start()
        for _ = 1, 5 do
            frame()
        end
        world:enter("t1")
        for _ = 1, 5 do
            frame()
        end
        assert.is_true(app:input("faster"))
        frame()
        assert.equals(5, app.services.speed:signedKph())
        assert.is_true(app:input("stop"))
        assert.equals(0, app.services.speed:signedKph())
        app:stop()
        app:stop()
        assert.same({}, Taca.Safe.failures())
        for _, line in ipairs(lines) do
            assert.is_nil(line:find("ERROR", 1, true), line)
        end
    end)

    it("writes a passing self-test block at start", function()
        local lines = Load.captureLog("warn")
        app:start()
        local block = {}
        for _, line in ipairs(lines) do
            block[#block + 1] = (line:gsub("^%[Taca%] %u+ ", ""))
        end
        assert.equals("self-test begin", block[1])
        assert.equals("self-test end: OK", block[#block])
    end)

    it("opens every overlay and draws it", function()
        world:addVehicle({ id = "t1", name = "Fendt 942 Vario" })
        world:enter("t1")
        app:start()
        frame()
        for _, id in ipairs({ "game.wheel", "game.board", "fleet.picker", "game.settings" }) do
            local result = app.services.dispatch(id, {}, "test")
            assert.is_true(result.ok, id .. ": " .. tostring(result.reason))
            frame()
            assert.is_true(#world.draw > 0, id)
        end
        assert.same({}, Taca.Safe.failures())
    end)

    it("answers the console commands", function()
        app:start()
        for _, name in ipairs({ "tacaRun", "tacaList", "tacaDump", "tacaOverlay", "tacaCheck" }) do
            assert.is_not_nil(world.console[name], name)
            assert.equals("string", type(world.console[name].fn("")), name)
        end
        assert.same({}, Taca.Safe.failures())
    end)
end)
