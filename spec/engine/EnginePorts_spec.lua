local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local FakePorts = require("spec.support.fake_ports")

describe("EnginePorts", function()
    local Ports

    -- Replace every adapter with one that fills exactly its share of the contract.
    local function stubAdapters(share)
        for index, name in ipairs(Ports.ADAPTERS) do
            local groups = share(index, name)
            Taca[name] = {
                new = function()
                    return groups.ports, groups.lifecycle
                end,
            }
        end
    end

    local function wholeContract()
        local ports = {}
        for group, functions in pairs(Ports.CONTRACT) do
            ports[group] = {}
            for _, name in ipairs(functions) do
                ports[group][name] = function() end
            end
        end
        return ports
    end

    before_each(function()
        Load.groups({ "core", "engine" })
        Ports = Taca.EnginePorts
    end)

    describe("the contract", function()
        it("is exactly what the test stand-in for ports offers", function()
            local ports = FakePorts.new()
            assert.same({}, Ports.missing(ports))
            assert.same({}, Ports.unlisted(ports))
        end)

        it("names what is missing, sorted", function()
            local ports = wholeContract()
            ports.vehicle.stop = nil
            ports.animals = nil
            ports.clock.nowMs = 5
            assert.same({ "animals.list", "clock.nowMs", "vehicle.stop" }, Ports.missing(ports))
        end)

        it("names what is not listed, sorted", function()
            local ports = wholeContract()
            ports.vehicle.fly = function() end
            ports.cheats = { money = function() end }
            assert.same({ "cheats.money", "vehicle.fly" }, Ports.unlisted(ports))
        end)

        it("lists every adapter file of the engine group once", function()
            local listed = {}
            for _, name in ipairs(Ports.ADAPTERS) do
                assert.is_nil(listed[name], name)
                listed[name] = true
            end
            for _, file in ipairs(Taca.MANIFEST.engine) do
                local name = string.match(file, "([%a]+Adapter)%.lua$")
                if name ~= nil then
                    assert.is_true(listed[name] == true, name .. " is not built into the ports")
                    listed[name] = nil
                end
            end
            assert.same({}, listed)
        end)
    end)

    describe("build", function()
        it("merges the groups of every adapter, function by function", function()
            local whole = wholeContract()
            stubAdapters(function(index)
                if index == 1 then
                    local first = { vehicle = { stop = whole.vehicle.stop } }
                    whole.vehicle.stop = nil
                    return { ports = first }
                elseif index == 2 then
                    return { ports = whole }
                end
                return { ports = {} }
            end)
            local ports = Ports.build({})
            assert.same({}, Ports.missing(ports))
            assert.equals("function", type(ports.vehicle.stop))
            assert.equals("function", type(ports.vehicle.snapshot))
        end)

        it("returns the lifecycles in adapter order, skipping adapters without one", function()
            local whole = wholeContract()
            local made = {}
            stubAdapters(function(index, name)
                local lifecycle = nil
                if index % 2 == 0 then
                    lifecycle = { name = name }
                    made[#made + 1] = lifecycle
                end
                return { ports = index == 1 and whole or {}, lifecycle = lifecycle }
            end)
            local _, lifecycles = Ports.build({})
            assert.same(made, lifecycles)
            assert.equals(Ports.ADAPTERS[2], lifecycles[1].name)
        end)

        it("refuses two adapters filling the same function", function()
            local whole = wholeContract()
            stubAdapters(function(index)
                if index == 3 then
                    return { ports = { sound = { play = function() end } } }
                end
                return { ports = index == 1 and whole or {} }
            end)
            assert.has_error(function()
                Ports.build({})
            end, Ports.ADAPTERS[3] .. " fills sound.play a second time")
        end)

        it("refuses to start with a port missing, naming it", function()
            local whole = wholeContract()
            whole.tool.toggleCover = nil
            stubAdapters(function(index)
                return { ports = index == 1 and whole or {} }
            end)
            local ok, err = pcall(Ports.build, {})
            assert.is_false(ok)
            assert.is_not_nil(string.find(err, "no adapter fills: tool.toggleCover", 1, true))
        end)

        it("refuses a function the contract does not list", function()
            local whole = wholeContract()
            whole.game.sellEverything = function() end
            stubAdapters(function(index)
                return { ports = index == 1 and whole or {} }
            end)
            local ok, err = pcall(Ports.build, {})
            assert.is_false(ok)
            assert.is_not_nil(
                string.find(err, "not in the ports contract: game.sellEverything", 1, true)
            )
        end)
    end)

    after_each(FakeEngine.uninstall)
end)
