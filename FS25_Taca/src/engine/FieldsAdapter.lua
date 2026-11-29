-- Port group `fields` (BRD-4, spike S7): the farm's own fields, one cheap reading of a field's
-- soil and crop for Taca.FieldClassifier, and the save's rules for what may be suggested.
-- Ledger: docs/engine/state.md section B. Read-only.

local FieldsAdapter = {}

-- Every FieldGroundType member seen on disk (state.md: FieldGroundType). A field state holds
-- the member itself, so the reading names the member it equals.
FieldsAdapter.GROUND_TYPES = {
    "NONE",
    "PLOWED",
    "CULTIVATED",
    "SOWN",
    "GRASS",
    "ROLLED_SEEDBED",
    "STUBBLE_TILLAGE",
    "SEEDBED",
    "GRASS_CUT",
    "ROLLER_LINES",
    "PLANTED",
    "HARVEST_READY",
}

-- shell-ui.md: Detecting other mods; state.md: Mission rule flags (Precision Farming replaces
-- the lime and spray information).
FieldsAdapter.PRECISION_FARMING = "FS25_precisionFarming"

local function missionInfo()
    local mission = g_currentMission
    if mission == nil or type(mission.missionInfo) ~= "table" then
        return {}
    end
    return mission.missionInfo
end

-- state.md: Field ownership: farmland owner (never fieldState.ownerFarmId)
local function owned(engine, field, farmId)
    local farmland = field.farmland
    if type(farmland) ~= "table" or farmland.id == nil then
        return false
    end
    return engine:value(g_farmlandManager, "getFarmlandOwner", farmland.id) == farmId
end

local function groundName(groundType)
    for _, name in ipairs(FieldsAdapter.GROUND_TYPES) do
        local member = FieldGroundType[name]
        if member ~= nil and member == groundType then
            return name
        end
    end
    return nil
end

-- state.md: g_fruitTypeManager lookups; FruitTypeDesc growth predicates (never a ">" on
-- growth states: the predicates decide)
local function readCrop(engine, state, raw)
    if FruitType == nil then
        return
    end
    local index = state.fruitTypeIndex
    if index == nil or index == FruitType.UNKNOWN then
        return
    end
    local desc = engine:value(g_fruitTypeManager, "getFruitTypeByIndex", index)
    if type(desc) ~= "table" or type(desc.name) ~= "string" then
        return
    end
    local growth = state.growthState
    raw.fruit = desc.name
    if type(desc.fillType) == "table" and type(desc.fillType.title) == "string" then
        raw.crop = desc.fillType.title
    end
    raw.growing = engine:value(desc, "getIsGrowing", growth) == true
    raw.harvestable = engine:value(desc, "getIsHarvestable", growth) == true
    raw.preparable = engine:value(desc, "getIsPreparable", growth) == true
    raw.cut = engine:value(desc, "getIsCut", growth) == true
    raw.withered = engine:value(desc, "getIsWithered", growth) == true
    raw.witherIsHarvest = desc.witheredState ~= nil
        and desc.witheredState == desc.minHarvestingGrowthState
    raw.regrows = desc.regrows == true
end

-- state.md: FieldState maximum values for percent
local function sprayMax(engine)
    local mission = g_currentMission
    if mission == nil or FieldDensityMap == nil then
        return nil
    end
    return engine:value(mission.fieldGroundSystem, "getMaxValue", FieldDensityMap.SPRAY_LEVEL)
end

-- state.md: Detecting other mods (shell-ui.md)
local function precisionFarming()
    return type(g_modIsLoaded) == "table" and g_modIsLoaded[FieldsAdapter.PRECISION_FARMING] == true
end

function FieldsAdapter.new(engine)
    local fields = {}

    -- state.md: g_fieldManager.fields (getFields() is not on disk); Field:getId; Field fields
    function fields.list()
        local out = {}
        local farmId = engine:farmId()
        local manager = g_fieldManager
        if farmId == nil or manager == nil or type(manager.fields) ~= "table" then
            return out
        end
        for _, field in ipairs(manager.fields) do
            if type(field) == "table" then
                local id = engine:value(field, "getId")
                if id ~= nil and owned(engine, field, farmId) then
                    out[#out + 1] = {
                        id = id,
                        name = tostring(id),
                        areaHa = field.areaHa,
                        x = field.posX,
                        z = field.posZ,
                    }
                end
            end
        end
        table.sort(out, function(a, b)
            if type(a.id) == "number" and type(b.id) == "number" then
                return a.id < b.id
            end
            return tostring(a.id) < tostring(b.id)
        end)
        return out
    end

    -- One sample at the field's label point, which lies inside the field (state.md: Field
    -- fields; FieldState:update on a fresh FieldState.new(), the game's own pattern).
    function fields.scan(fieldId)
        if FieldState == nil or FieldGroundType == nil then
            return nil
        end
        local field = engine:value(g_fieldManager, "getFieldById", fieldId)
        if type(field) ~= "table" then
            return nil
        end
        local created, state = Taca.Safe.call("fields.state", FieldState.new)
        if not created or type(state) ~= "table" then
            return nil
        end
        if not engine:call(state, "update", field.posX, field.posZ) then
            return nil
        end
        local raw = {
            id = fieldId,
            name = tostring(fieldId),
            areaHa = field.areaHa,
            ground = groundName(state.groundType),
            limeLevel = state.limeLevel,
            plowLevel = state.plowLevel,
            sprayLevel = state.sprayLevel,
            sprayMax = sprayMax(engine),
            weedState = state.weedState,
            infoReplaced = precisionFarming(),
        }
        readCrop(engine, state, raw)
        return Taca.FieldClassifier.classify(raw)
    end

    -- state.md: Mission rule flags that gate "needs" suggestions
    function fields.rules()
        local info = missionInfo()
        return {
            plough = info.plowingRequiredEnabled == true,
            lime = info.limeRequired == true,
            weeds = info.weedsEnabled == true,
        }
    end

    -- state.md: Field map position and teleport. No verified call opens the map at a field.
    -- `canShowOnMap` keeps the button off the Farm Board until one is found.
    function fields.canShowOnMap()
        return false
    end

    function fields.showOnMap()
        return false, "not_supported"
    end

    return { fields = fields }, nil
end

Taca.FieldsAdapter = FieldsAdapter
