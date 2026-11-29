-- Port group `animals` (BRD-2): the farm's animal pens with their food and water levels, the
-- same numbers the game's own pen info box shows. Ledger: docs/engine/state.md section D.
-- Read-only.

local AnimalsAdapter = {}

local function percent(level, capacity)
    if type(level) ~= "number" or type(capacity) ~= "number" or capacity <= 0 then
        return nil
    end
    return Taca.Util.clamp(level / capacity * 100, 0, 100)
end

-- state.md: Food and water state fields (getTotalFood over getFoodCapacity: animals eat
-- whatever food is in the trough, so the sum is what runs out)
local function foodPct(engine, pen)
    if pen.spec_husbandryFood == nil then
        return nil
    end
    return percent(engine:value(pen, "getTotalFood"), engine:value(pen, "getFoodCapacity"))
end

-- state.md: Husbandry counts and condition (the water line of getConditionInfos: none when
-- the pen has an automatic water supply)
local function waterPct(engine, pen)
    local water = pen.spec_husbandryWater
    if type(water) ~= "table" or water.automaticWaterSupply or water.fillType == nil then
        return nil
    end
    return percent(
        engine:value(pen, "getHusbandryFillLevel", water.fillType),
        engine:value(pen, "getHusbandryCapacity", water.fillType)
    )
end

local function card(engine, pen, id)
    local name = engine:value(pen, "getName")
    return {
        id = id,
        name = name ~= nil and tostring(name) or "",
        foodPct = foodPct(engine, pen),
        waterPct = waterPct(engine, pen),
        count = engine:value(pen, "getNumOfAnimals"),
    }
end

function AnimalsAdapter.new(engine)
    local animals = {}

    -- state.md: Husbandry placeables list; Placeable:getUniqueId (the pen's saved id: two pens
    -- can share a display name)
    function animals.list()
        local out = {}
        local farmId = engine:farmId()
        local mission = g_currentMission
        local system = mission ~= nil and mission.placeableSystem or nil
        if farmId == nil or system == nil or type(system.placeables) ~= "table" then
            return out
        end
        for _, pen in ipairs(system.placeables) do
            if
                type(pen) == "table"
                and pen.spec_husbandryAnimals ~= nil
                and pen.ownerFarmId == farmId
            then
                local id = engine:value(pen, "getUniqueId")
                if id ~= nil then
                    local ok, entry =
                        Taca.Safe.call("animals.card", card, engine, pen, tostring(id))
                    if ok then
                        out[#out + 1] = entry
                    end
                end
            end
        end
        return out
    end

    return { animals = animals }, nil
end

Taca.AnimalsAdapter = AnimalsAdapter
