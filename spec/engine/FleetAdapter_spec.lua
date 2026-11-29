local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local State = require("spec.support.engine.state")

describe("FleetAdapter", function()
    local engine, fleet, world

    local function byId(cards)
        local out = {}
        for _, card in ipairs(cards) do
            out[card.id] = card
        end
        return out
    end

    local function ids(cards)
        local out = {}
        for index, card in ipairs(cards) do
            out[index] = card.id
        end
        return out
    end

    before_each(function()
        Load.groups({ "core", "engine" })
        FakeEngine.install()
        world = State.install()
        Taca.ToolAdapter = nil
        engine = Taca.Engine.new()
        fleet = Taca.FleetAdapter.new(engine).fleet
    end)

    after_each(FakeEngine.uninstall)

    describe("list", function()
        it("gives a card per vehicle with a seat, in the game's own order", function()
            local tractor = State.vehicle({
                id = "t1",
                name = "Fendt 942 Vario",
                fuel = { level = 300, capacity = 600 },
                damage = 0.25,
            })
            local seeder = State.vehicle({
                id = "s1",
                name = "Amazone Cirrus",
                enterable = false,
                seed = { level = 50, capacity = 1000 },
            })
            State.attach(tractor, seeder)
            State.vehicle({ id = "h1", name = "Claas Lexion", harvester = true })

            local cards = fleet.list()
            assert.same({ "t1", "h1" }, ids(cards))
            assert.same({
                id = "t1",
                name = "Fendt 942 Vario",
                kind = "tractor",
                workerActive = false,
                isCurrent = false,
                fuelPct = 50,
                damagePct = 25,
                fills = { { kind = "seed", name = "Seeds", pct = 5 } },
                tools = {},
            }, cards[1])
            assert.equals("harvester", cards[2].kind)
        end)

        it("leaves out other farms, hidden vehicles and vehicles with no unique id", function()
            State.vehicle({ id = "mine", name = "Mine" })
            State.vehicle({ id = "theirs", name = "Theirs", farmId = 2 })
            State.vehicle({ id = "hidden", name = "Hidden", showInOverview = false })
            State.vehicle({ name = "No id" })
            local denied = State.vehicle({ id = "denied", name = "Denied" })
            FakeEngine.mission.accessHandler.canPlayerAccess = function(_, vehicle)
                return vehicle ~= denied
            end
            assert.same({ "mine" }, ids(fleet.list()))
        end)

        it("adds equipment a contract lent the farm, but no pallets", function()
            State.vehicle({
                id = "lent",
                name = "Lent",
                propertyState = VehiclePropertyState.MISSION,
            })
            local pallet = State.vehicle({
                id = "pallet",
                name = "Pallet",
                propertyState = VehiclePropertyState.MISSION,
            })
            pallet.spec_pallet = {}
            assert.same({ "lent" }, ids(fleet.list()))
        end)

        it("marks the vehicle the player sits in and the ones a worker drives", function()
            local a = State.vehicle({ id = "a", name = "A" })
            local b = State.vehicle({ id = "b", name = "B" })
            FakeEngine.enter(a)
            b.aiActive = true
            local cards = byId(fleet.list())
            assert.is_true(cards.a.isCurrent)
            assert.is_false(cards.a.workerActive)
            assert.is_false(cards.b.isCurrent)
            assert.is_true(cards.b.workerActive)
        end)

        it("reads fuel from the motor's consumer, whatever it burns", function()
            State.vehicle({
                id = "e",
                name = "Electric",
                fuel = { level = 10, capacity = 100, fillType = FillType.ELECTRICCHARGE },
            })
            State.vehicle({ id = "n", name = "No motor" })
            local cards = byId(fleet.list())
            assert.equals(10, cards.e.fuelPct)
            assert.is_nil(cards.n.fuelPct)
            assert.is_nil(cards.n.damagePct)
        end)

        it("names seed, fertiliser, spray and grain tanks and nothing else", function()
            local tractor = State.vehicle({ id = "t", name = "Tractor" })
            local fertSeeder = State.vehicle({
                id = "fs",
                enterable = false,
                seed = { level = 0, capacity = 1000 },
                spray = { level = 400, capacity = 1000, fillType = FillType.FERTILIZER },
            })
            local sprayer = State.vehicle({
                id = "sp",
                enterable = false,
                spray = { level = 0, capacity = 3000, fillType = FillType.LIQUIDFERTILIZER },
            })
            local weeder = State.vehicle({
                id = "w",
                enterable = false,
                spray = { level = 250, capacity = 1000, fillType = FillType.HERBICIDE },
            })
            local lime = State.vehicle({
                id = "l",
                enterable = false,
                spray = { level = 10, capacity = 1000, fillType = FillType.LIME },
            })
            for _, implement in ipairs({ fertSeeder, sprayer, weeder, lime }) do
                State.attach(tractor, implement)
            end
            assert.same({
                { kind = "seed", name = "Seeds", pct = 0 },
                { kind = "fertiliser", name = "Fertilizer", pct = 40 },
                { kind = "fertiliser", name = "Liquid Fertilizer", pct = 0 },
                { kind = "spray", name = "Herbicide", pct = 25 },
            }, fleet.list()[1].fills)
        end)

        it("skips a tank with no capacity or a pass-through one", function()
            State.vehicle({ id = "f", name = "Forager", grain = { capacity = math.huge } })
            local tractor = State.vehicle({ id = "t", name = "Tractor" })
            State.attach(
                tractor,
                State.vehicle({ id = "s", enterable = false, seed = { capacity = 0 } })
            )
            State.vehicle({ id = "h", name = "Harvester", grain = { level = 920, capacity = 1000 } })
            local cards = byId(fleet.list())
            assert.same({}, cards.f.fills)
            assert.same({}, cards.t.fills)
            assert.same({ { kind = "grain", name = "Wheat", pct = 92 } }, cards.h.fills)
        end)

        it("takes tool kinds from the tool adapter when it is there", function()
            local tractor = State.vehicle({ id = "t", name = "Tractor" })
            Taca.ToolAdapter = {
                describe = function(_, vehicle)
                    assert.equals(tractor, vehicle)
                    return { tools = { { kind = "seeder" }, { kind = "plough" } } }
                end,
            }
            assert.same({ "seeder", "plough" }, fleet.list()[1].tools)
            Taca.ToolAdapter.describe = function()
                error("tool adapter broke")
            end
            assert.same({}, fleet.list()[1].tools)
        end)

        it("degrades instead of throwing when the game lacks a method or a system", function()
            local tractor = State.vehicle({ id = "t", name = "Tractor", fuel = { level = 1 } })
            State.attach(
                tractor,
                State.vehicle({ id = "s", enterable = false, seed = { level = 1 } })
            )
            tractor.getFillUnitFillLevelPercentage = nil
            tractor.getChildVehicles = nil
            local card = fleet.list()[1]
            assert.is_nil(card.fuelPct)
            assert.same({}, card.fills)

            FakeEngine.mission.vehicleSystem = nil
            assert.same({}, fleet.list())
            FakeEngine.uninstall()
            assert.same({}, fleet.list())
        end)

        it("feeds the attention and fleet models as they expect", function()
            local tractor = State.vehicle({
                id = "t",
                name = "Fendt 942 Vario",
                fuel = { level = 50, capacity = 1000 },
                damage = 0.9,
            })
            State.attach(
                tractor,
                State.vehicle({
                    id = "s",
                    enterable = false,
                    seed = { level = 20, capacity = 1000 },
                })
            )
            State.vehicle({
                id = "h",
                name = "Claas Lexion",
                grain = { level = 950, capacity = 1000 },
            })
            local cards = fleet.list()

            local attention = Taca.AttentionModel.new()
            attention:observeVehicles(cards, 0)
            local keys = {}
            for _, item in ipairs(attention:items()) do
                keys[#keys + 1] = item.key
            end
            table.sort(keys)
            assert.same({ "damage:t", "fill:t:seed", "fuel:t", "full:h" }, keys)

            local model = Taca.FleetModel.new()
            local picker = model:pickerCards(cards)
            assert.equals(2, #picker)
            assert.equals("t", model:cycle("h", 1, cards))
        end)
    end)

    describe("enter", function()
        it("puts the player in the vehicle through the game's own request", function()
            local tractor = State.vehicle({ id = "t", name = "Tractor" })
            assert.same({ true }, { fleet.enter("t") })
            assert.same({ tractor }, world.enterRequests)
            assert.equals(tractor, engine:controlledVehicle())
        end)

        it("lets the player ride along with a worker", function()
            local tractor = State.vehicle({ id = "t", name = "Tractor" })
            tractor.aiActive = true
            assert.is_true(fleet.enter("t"))
            assert.equals(tractor, engine:controlledVehicle())
        end)

        it("does nothing for the vehicle the player is already in", function()
            local tractor = State.vehicle({ id = "t", name = "Tractor" })
            FakeEngine.enter(tractor)
            assert.is_true(fleet.enter("t"))
            assert.same({}, world.enterRequests)
        end)

        it("refuses with a reason", function()
            State.vehicle({ id = "theirs", name = "Theirs", farmId = 2 })
            State.vehicle({ id = "plough", enterable = false })
            State.vehicle({ id = "sunk", name = "Sunk", broken = true })
            assert.same({ false, "not_found" }, { fleet.enter("nope") })
            assert.same({ false, "not_found" }, { fleet.enter("plough") })
            assert.same({ false, "not_owned" }, { fleet.enter("theirs") })
            assert.same({ false, "blocked" }, { fleet.enter("sunk") })
            assert.same({}, world.enterRequests)
        end)

        it("reports a game without the enter request as not supported", function()
            State.vehicle({ id = "t", name = "Tractor" })
            FakeEngine.player.requestToEnterVehicle = nil
            assert.same({ false, "not_supported" }, { fleet.enter("t") })
        end)
    end)

    describe("leave", function()
        it("leaves through the vehicle's own leave action", function()
            fleet.enter(State.vehicle({ id = "t", name = "Tractor" }).uniqueId)
            assert.same({ true }, { fleet.leave() })
            assert.is_nil(engine:controlledVehicle())
        end)

        it("refuses on foot, and where the game forbids leaving", function()
            assert.same({ false, "no_vehicle" }, { fleet.leave() })
            local tractor = State.vehicle({ id = "t", name = "Tractor" })
            fleet.enter("t")
            tractor.spec_enterable.isLeavingAllowed = false
            assert.same({ false, "blocked" }, { fleet.leave() })
            assert.equals(tractor, engine:controlledVehicle())
        end)

        it("reports a vehicle without the leave action as not supported", function()
            local tractor = State.vehicle({ id = "t", name = "Tractor" })
            fleet.enter("t")
            tractor.doLeaveVehicle = nil
            assert.same({ false, "not_supported" }, { fleet.leave() })
        end)
    end)
end)
