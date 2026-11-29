-- Turns the raw readings the field adapter takes from the game into the neutral field snapshot
-- that FieldAdvice works on (BRD-4). The interpretation lives here so it is unit-tested; the
-- adapter only reads values (docs/engine/state.md, section B).
--
-- raw = {
--   id, name, areaHa,
--   ground = "CULTIVATED",   -- the FieldGroundType member the adapter matched, nil if none did
--   fruit = "WHEAT",         -- fruit type name, nil when nothing is planted
--   crop = "Wheat",          -- display title, nil when nothing is planted
--   growing, harvestable, preparable, cut, withered,   -- FruitTypeDesc predicates, booleans
--   witherIsHarvest,         -- the fruit's withered state is its harvest state (a cover crop)
--   regrows,                 -- the fruit grows back after cutting
--   limeLevel, plowLevel, sprayLevel, sprayMax, weedState,   -- numbers, nil when not read
--   infoReplaced,            -- another mod (Precision Farming) owns lime and spray info
-- }

local FieldClassifier = {}

-- FieldGroundType member -> the ground words FieldAdvice uses. A member missing here reads as
-- "other", which asks for cultivation: the safe answer, because cultivating is never wrong
-- before sowing.
FieldClassifier.GROUND = {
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

-- Crops that are mown, not combined, and grow back after each cut.
FieldClassifier.MOWN = {
    GRASS = true,
    MEADOW = true,
}

-- Growth states are ids, not a timeline, so the order of these tests matters and no number is
-- ever compared with "greater than" (state.md, "FruitTypeDesc growth predicates").
local function stageOf(raw, mown)
    if raw.fruit == nil then
        return "empty"
    end
    if raw.cut then
        if mown or raw.regrows then
            return "growing"
        end
        return "harvested"
    end
    if raw.withered then
        if raw.witherIsHarvest then
            -- A cover crop: it is meant to be worked into the ground, so nothing was lost.
            return "harvested"
        end
        return "withered"
    end
    if raw.growing then
        return "growing"
    end
    if raw.preparable or raw.harvestable then
        return "ready"
    end
    return "unknown"
end

local function isZero(value)
    return type(value) == "number" and value == 0
end

-- Returns the snapshot, or nil for ground that is not farmland.
function FieldClassifier.classify(raw)
    if raw.ground == "NONE" then
        return nil
    end
    local mown = raw.fruit ~= nil and FieldClassifier.MOWN[raw.fruit] == true
    local stage = stageOf(raw, mown)
    local owned = not raw.infoReplaced

    local ground = FieldClassifier.GROUND[raw.ground] or "other"
    if stage == "harvested" and ground ~= "grass" then
        -- Whatever the ground id says, a cut or spent crop is still standing on it.
        ground = "stubble"
    end

    local canFertilise = owned
        and stage == "growing"
        and type(raw.sprayLevel) == "number"
        and type(raw.sprayMax) == "number"
        and raw.sprayLevel < raw.sprayMax

    return {
        id = raw.id,
        name = raw.name,
        areaHa = raw.areaHa,
        crop = raw.crop,
        stage = stage,
        ground = ground,
        mown = mown,
        needsLime = owned and isZero(raw.limeLevel),
        needsPlough = isZero(raw.plowLevel),
        hasWeeds = type(raw.weedState) == "number" and raw.weedState > 0,
        canFertilise = canFertilise,
    }
end

Taca.FieldClassifier = FieldClassifier
