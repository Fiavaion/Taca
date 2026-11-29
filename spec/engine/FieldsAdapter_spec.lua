local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local State = require("spec.support.engine.state")

describe("FieldsAdapter", function()
    local fields, world

    local function field(id, state, farmId)
        return world:addField({ id = id, farmId = farmId == nil and 1 or farmId, state = state })
    end

    before_each(function()
        Load.groups({ "core", "engine" })
        FakeEngine.install()
        world = State.install()
        fields = Taca.FieldsAdapter.new(Taca.Engine.new()).fields
    end)

    after_each(FakeEngine.uninstall)

    describe("list", function()
        it("lists the farm's own fields by number, judged by the farmland owner", function()
            world:addField({ id = 12, farmId = 1, areaHa = 4.2, x = 50, z = 60 })
            field(3)
            field(7)
            field(5, nil, 0)
            field(9, nil, 2)
            local list = fields.list()
            assert.same({ 3, 7, 12 }, {
                list[1].id,
                list[2].id,
                list[3].id,
            })
            assert.same({ id = 12, name = "12", areaHa = 4.2, x = 50, z = 60 }, list[3])
        end)

        it("degrades instead of throwing when the game lacks a method or a manager", function()
            local broken = field(1)
            field(2)
            broken.getId = nil
            assert.equals(1, #fields.list())
            _G.g_farmlandManager = nil
            assert.same({}, fields.list())
            _G.g_fieldManager = nil
            assert.same({}, fields.list())
        end)
    end)

    describe("scan", function()
        local rules = { plough = true, lime = true, weeds = true }

        local function suggest(id, state, ruleSet)
            field(id, state)
            local snapshot = fields.scan(id)
            return Taca.FieldAdvice.suggest(snapshot, ruleSet or rules).action, snapshot
        end

        it("suggests harvest for a crop ready to harvest", function()
            local action, snapshot = suggest(1, {
                fruitTypeIndex = 1,
                growthState = 6,
                groundType = FieldGroundType.SOWN,
                limeLevel = 1,
                plowLevel = 1,
            })
            assert.equals("harvest", action)
            assert.equals("Wheat", snapshot.crop)
            assert.equals("ready", snapshot.stage)
            assert.equals("1", snapshot.name)
        end)

        it("suggests cultivating a harvested field", function()
            local action, snapshot = suggest(2, {
                fruitTypeIndex = 1,
                growthState = 8,
                groundType = FieldGroundType.HARVEST_READY,
                limeLevel = 1,
                plowLevel = 1,
            })
            assert.equals("cultivate", action)
            assert.equals("harvested", snapshot.stage)
            assert.equals("stubble", snapshot.ground)
        end)

        it("suggests lime only when the save asks for it", function()
            local state = {
                groundType = FieldGroundType.CULTIVATED,
                limeLevel = 0,
                plowLevel = 1,
            }
            assert.equals("lime", suggest(3, state))
            assert.equals("sow", suggest(4, state, { plough = true, lime = false, weeds = true }))
        end)

        it("waits on a growing crop and fertilises one that can take it", function()
            local growing =
                { fruitTypeIndex = 1, growthState = 3, groundType = FieldGroundType.SOWN }
            growing.sprayLevel = 2
            assert.equals("wait", suggest(5, growing))
            growing.sprayLevel = 1
            assert.equals("fertilise", suggest(6, growing))
        end)

        it("uses the crop's own predicates, never an order of growth states", function()
            local sown = FieldGroundType.SOWN
            local _, potato = suggest(7, { fruitTypeIndex = 4, growthState = 9, groundType = sown })
            assert.equals("ready", potato.stage)
            local _, radish = suggest(8, { fruitTypeIndex = 3, growthState = 2, groundType = sown })
            assert.equals("harvested", radish.stage)
            local grassGround = FieldGroundType.GRASS
            local action, grass =
                suggest(9, { fruitTypeIndex = 2, growthState = 3, groundType = grassGround })
            assert.equals("mow", action)
            assert.is_true(grass.mown)
            local _, mown =
                suggest(10, { fruitTypeIndex = 2, growthState = 1, groundType = grassGround })
            assert.equals("growing", mown.stage)
        end)

        it("names the ground by the member the field state holds", function()
            local expected = {
                PLOWED = "ploughed",
                CULTIVATED = "cultivated",
                STUBBLE_TILLAGE = "cultivated",
                SEEDBED = "cultivated",
                ROLLED_SEEDBED = "cultivated",
                SOWN = "sown",
                PLANTED = "sown",
                ROLLER_LINES = "sown",
                GRASS = "grass",
                GRASS_CUT = "grass",
                HARVEST_READY = "stubble",
            }
            local id = 20
            for name, ground in pairs(expected) do
                id = id + 1
                field(id, { groundType = FieldGroundType[name] })
                assert.equals(ground, fields.scan(id).ground, name)
            end
        end)

        it("gives nothing for ground that is not farmland or a field that is not there", function()
            field(1, { groundType = FieldGroundType.NONE })
            assert.is_nil(fields.scan(1))
            assert.is_nil(fields.scan(404))
        end)

        it("leaves lime and spray to Precision Farming when it is loaded", function()
            g_modIsLoaded.FS25_precisionFarming = true
            field(1, { groundType = FieldGroundType.CULTIVATED, limeLevel = 0 })
            field(2, {
                fruitTypeIndex = 1,
                growthState = 3,
                groundType = FieldGroundType.SOWN,
                sprayLevel = 0,
            })
            assert.is_false(fields.scan(1).needsLime)
            assert.is_false(fields.scan(2).canFertilise)
        end)

        it("reads one sample point per call", function()
            field(1, { groundType = FieldGroundType.SOWN })
            fields.scan(1)
            assert.equals(1, world.samples)
        end)

        it("degrades instead of throwing when the game lacks a method", function()
            field(1, { fruitTypeIndex = 1, growthState = 3, groundType = FieldGroundType.SOWN })
            world.fruits[1].getIsGrowing = nil
            assert.equals("unknown", fields.scan(1).stage)
            g_fieldManager.getFieldById = nil
            assert.is_nil(fields.scan(1))
            _G.FieldState = nil
            assert.is_nil(fields.scan(1))
        end)
    end)

    describe("rules", function()
        it("reads the save's plough, lime and weed flags", function()
            local info = FakeEngine.mission.missionInfo
            info.plowingRequiredEnabled = true
            info.limeRequired = false
            info.weedsEnabled = true
            assert.same({ plough = true, lime = false, weeds = true }, fields.rules())
            FakeEngine.mission.missionInfo = nil
            assert.same({ plough = false, lime = false, weeds = false }, fields.rules())
        end)
    end)

    it("cannot show a field on the map yet", function()
        field(1)
        assert.is_false(fields.canShowOnMap())
        assert.same({ false, "not_supported" }, { fields.showOnMap(1) })
    end)
end)
