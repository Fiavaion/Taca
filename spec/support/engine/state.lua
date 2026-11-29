-- Stand-ins for the state area of the game (docs/engine/state.md): AI system, jobs and their
-- messages, fields and farmlands, field state, fruit types, fill units, vehicles with seats,
-- and animal pens. Each implements what its ledger entry says, with the ledger's argument
-- order and quirks, so an adapter that calls the game differently fails a spec:
--   * a stopped job stays in getActiveJobs until `world:tick()` (AISystem:removeJob lag);
--   * message classes are told apart only by their registry record (no common base class);
--   * g_fieldManager has `fields` but no getFields(); a field has getId() but no fieldId;
--   * a field's cached fieldState.ownerFarmId holds a wrong farm (15);
--   * FieldGroundType members are not their density values (getValueByType differs);
--   * a fill unit's percentage is a fraction, and an empty unit's fill type is UNKNOWN;
--   * constructors are plain functions (X.new(customMt)), never called with a colon.
--
--   local fake = FakeEngine.install()
--   local world = State.install(fake)

local FakeEngine = require("spec.support.fake_engine")

local State = {}

-- Registry name and class global of every AI message the game registers (state.md:
-- "AIMessage classes (full list) and registry names").
State.MESSAGES = {
    { "ERROR_BLOCKED_BY_OBJECT", "AIMessageErrorBlockedByObject" },
    { "ERROR_COULD_NOT_PREPARE", "AIMessageErrorCouldNotPrepare" },
    { "ERROR_FIELD_NOT_OWNED", "AIMessageErrorFieldNotOwned" },
    { "ERROR_FIELD_NOT_READY", "AIMessageErrorFieldNotReady" },
    { "ERROR_GRAINTANK_IS_FULL", "AIMessageErrorGraintankIsFull" },
    { "ERROR_IMPLEMENT_WRONG_WAY", "AIMessageErrorImplementWrongWay" },
    { "ERROR_LOADING_STATION_DELETED", "AIMessageErrorLoadingStationDeleted" },
    { "ERROR_NO_FIELD_FOUND", "AIMessageErrorNoFieldFound" },
    { "ERROR_NO_PALLETS_LOADED", "AIMessageErrorNoPalletsLoaded" },
    { "ERROR_NO_VALID_FILLTYPE_LOADED", "AIMessageErrorNoValidFillTypeLoaded" },
    { "ERROR_NO_VINE_FOUND", "AIMessageErrorNoVineFound" },
    { "ERROR_NOT_REACHABLE", "AIMessageErrorNotReachable" },
    { "ERROR_OUT_OF_FILL", "AIMessageErrorOutOfFill" },
    { "ERROR_OUT_OF_FUEL", "AIMessageErrorOutOfFuel" },
    { "ERROR_OUT_OF_MONEY", "AIMessageErrorOutOfMoney" },
    { "ERROR_PALLETS_FULL", "AIMessageErrorPalletsFull" },
    { "ERROR_THRESHING_NOT_ALLOWED", "AIMessageErrorThreshingNotAllowed" },
    { "ERROR_UNKNOWN", "AIMessageErrorUnknown" },
    { "ERROR_UNLOADING_STATION_DELETED", "AIMessageErrorUnloadingStationDeleted" },
    { "ERROR_UNLOADINGSTATION_FULL", "AIMessageErrorUnloadingStationFull" },
    { "ERROR_WRONG_SEASON", "AIMessageErrorWrongSeason" },
    { "ERROR_VEHICLE_BROKEN", "AIMessageErrorVehicleBroken" },
    { "ERROR_VEHICLE_DELETED", "AIMessageErrorVehicleDeleted" },
    { "ERROR_VINEYARD_NOT_SUPPORTED", "AIMessageErrorVineyardNotSupported" },
    { "SUCCESS_FINISHED_JOB", "AIMessageSuccessFinishedJob" },
    { "SUCCESS_SILO_EMPTY", "AIMessageSuccessSiloEmpty" },
    { "SUCCESS_STOPPED_BY_USER", "AIMessageSuccessStoppedByUser" },
}

State.FILL = {
    UNKNOWN = 0,
    DIESEL = 1,
    ELECTRICCHARGE = 2,
    METHANE = 3,
    DEF = 4,
    SEEDS = 5,
    FERTILIZER = 6,
    LIQUIDFERTILIZER = 7,
    HERBICIDE = 8,
    LIME = 9,
    WHEAT = 10,
    WATER = 11,
}

local FILL_TITLES = {
    [5] = "Seeds",
    [6] = "Fertilizer",
    [7] = "Liquid Fertilizer",
    [8] = "Herbicide",
    [9] = "Lime",
    [10] = "Wheat",
    [11] = "Water",
}

-- Ground type members; the density values differ on purpose (state.md: FieldGroundType).
State.GROUND = {
    NONE = 0,
    PLOWED = 1,
    CULTIVATED = 2,
    SOWN = 3,
    GRASS = 4,
    ROLLED_SEEDBED = 5,
    STUBBLE_TILLAGE = 6,
    SEEDBED = 7,
    GRASS_CUT = 8,
    ROLLER_LINES = 9,
    PLANTED = 10,
    HARVEST_READY = 11,
}

-- A game-style class: `X.new(customMt)` builds an instance; the class is found again only
-- through the instance's metatable, as ClassUtil.getClassObjectByObject does.
local function makeClass()
    local cls = {}
    local mt = { __index = cls }
    function cls.new(customMt)
        return setmetatable({}, customMt or mt)
    end
    return cls
end

local function classOf(object)
    local mt = getmetatable(object)
    if type(mt) == "table" and type(mt.__index) == "table" then
        return mt.__index
    end
    return nil
end

-- state.md: FruitTypeDesc growth predicates, with the bodies on disk (LSI/fruits).
local function fruit(def)
    local desc = {
        index = def.index,
        name = def.name,
        fillType = { title = def.title },
        minHarvestingGrowthState = def.minHarvest,
        maxHarvestingGrowthState = def.maxHarvest or def.minHarvest,
        minPreparingGrowthState = def.minPreparing or -1,
        maxPreparingGrowthState = def.maxPreparing or -1,
        witheredState = def.withered,
        cutStates = {},
        harvestTransitions = {},
        regrows = def.regrows == true,
    }
    for state = desc.minHarvestingGrowthState, desc.maxHarvestingGrowthState do
        desc.harvestTransitions[state] = true
    end
    if def.cut ~= nil then
        desc.cutStates[def.cut] = true
    end
    function desc:getIsGrowing(growthState)
        local maxGrowing = self.minHarvestingGrowthState - 1
        if self.minPreparingGrowthState >= 0 then
            maxGrowing = math.min(maxGrowing, self.minPreparingGrowthState - 1)
        end
        return growthState > 0 and growthState <= maxGrowing
    end
    function desc:getIsHarvestable(growthState)
        return self.harvestTransitions[growthState] ~= nil
    end
    function desc:getIsPreparable(growthState)
        return growthState >= self.minPreparingGrowthState
            and growthState <= self.maxPreparingGrowthState
    end
    function desc:getIsCut(growthState)
        return self.cutStates[growthState] ~= nil
    end
    function desc:getIsWithered(growthState)
        return self.witheredState ~= nil and growthState == self.witheredState
    end
    return desc
end

-- A few crops with the quirks the ledger names: grass regrows and never withers; oilseed
-- radish withers at its harvest state; potato's harvest state sits above its withered state.
State.FRUITS = {
    { index = 1, name = "WHEAT", title = "Wheat", minHarvest = 6, withered = 7, cut = 8 },
    {
        index = 2,
        name = "GRASS",
        title = "Grass",
        minHarvest = 3,
        maxHarvest = 4,
        cut = 1,
        regrows = true,
    },
    { index = 3, name = "OILSEEDRADISH", title = "Oilseed Radish", minHarvest = 2, withered = 2 },
    { index = 4, name = "POTATO", title = "Potato", minHarvest = 9, withered = 7, cut = 10 },
}

local World = {}
World.__index = World

local function key(x, z)
    return tostring(x) .. ":" .. tostring(z)
end

-- ---------------------------------------------------------------- AI

-- state.md: Job object fields, job.vehicleParameter:getVehicle, AIJob:getTitle/getHelperName,
-- AIJob:getTarget (FieldWork and GoTo only).
function World:startJob(def)
    self.nextJobId = self.nextJobId + 1
    local job = {
        jobId = self.nextJobId,
        startedFarmId = def.farmId or FakeEngine.farmId,
        isRunning = true,
        jobTypeIndex = AIJobType[def.type or "FIELDWORK"],
        helperIndex = 1,
        vehicleParameter = { vehicle = def.vehicle },
    }
    function job.vehicleParameter:getVehicle()
        return self.vehicle
    end
    function job:getHelperName()
        assert(self.helperIndex ~= nil, "getHelperName: job not started")
        return "Worker " .. tostring(self.helperIndex)
    end
    function job:stop(_)
        self.isRunning = false
    end
    if job.jobTypeIndex == AIJobType.FIELDWORK or job.jobTypeIndex == AIJobType.GOTO then
        job.target = def.target
        function job:getTarget()
            if self.target == nil then
                return nil, nil, nil
            end
            return self.target.x, self.target.z, 0
        end
    end
    if def.vehicle ~= nil then
        def.vehicle.aiActive = true
    end
    local system = self.aiSystem
    system.activeJobs[#system.activeJobs + 1] = job
    FakeEngine.messages:publish(MessageType.AI_JOB_STARTED, job, job.startedFarmId)
    return job
end

-- The game stops a job with one of its message classes (state.md: "Where the game raises
-- each stop reason"), e.g. world:failJob(job, "AIMessageErrorOutOfFill").
function World:failJob(job, className)
    local message = nil
    if className ~= nil then
        message = _G[className].new()
    end
    self.aiSystem:stopJob(job, message)
end

-- One AISystem:update: jobs queued by removeJob leave the active list.
function World:tick()
    local system = self.aiSystem
    local kept = {}
    for _, job in ipairs(system.activeJobs) do
        if system.jobsToRemove[job] then
            FakeEngine.messages:publish(MessageType.AI_JOB_REMOVED, job.jobId)
        else
            kept[#kept + 1] = job
        end
    end
    system.activeJobs = kept
    system.jobsToRemove = {}
end

local function installAi(world)
    local types = MessageType
    types.AI_JOB_STARTED = "AI_JOB_STARTED"
    types.AI_JOB_STOPPED = "AI_JOB_STOPPED"
    types.AI_JOB_REMOVED = "AI_JOB_REMOVED"

    FakeEngine.define(
        "AIJobType",
        { GOTO = 1, FIELDWORK = 2, CONVEYOR = 3, DELIVER = 4, LOAD_AND_DELIVER = 5 }
    )

    -- state.md: AISystem:getActiveJobs, getJobById, stopJob (publishes AI_JOB_STOPPED with
    -- job and message; the job leaves the list one update later).
    local system = { isServer = true, activeJobs = {}, jobsToRemove = {}, stopped = {} }
    function system:getActiveJobs()
        return self.activeJobs
    end
    function system:getJobById(jobId)
        for _, job in ipairs(self.activeJobs) do
            if job.jobId == jobId then
                return job
            end
        end
        return nil
    end
    function system:stopJob(job, aiMessage)
        assert(type(job) == "table" and job.jobId ~= nil, "stopJob: not a job")
        self.stopped[#self.stopped + 1] = { job = job, message = aiMessage }
        job:stop(aiMessage)
        self.jobsToRemove[job] = true
        local vehicle = job.vehicleParameter:getVehicle()
        if vehicle ~= nil then
            vehicle.aiActive = false
        end
        FakeEngine.messages:publish(MessageType.AI_JOB_STOPPED, job, aiMessage)
    end
    world.aiSystem = system
    FakeEngine.mission.aiSystem = system

    -- state.md: Identify the class of an aiMessage (registry route), AIMessageManager:66-157.
    local manager = { messages = {}, classObjectToIndex = {} }
    for index, entry in ipairs(State.MESSAGES) do
        local cls = FakeEngine.define(entry[2], makeClass())
        manager.messages[index] = { name = entry[1], classObject = cls }
        manager.classObjectToIndex[cls] = index
    end
    function manager:getMessageIndex(messageObject)
        local cls = classOf(messageObject)
        if cls == nil then
            return nil
        end
        return self.classObjectToIndex[cls]
    end
    FakeEngine.mission.aiMessageManager = manager
    world.aiMessageManager = manager
end

-- ---------------------------------------------------------------- fields

-- A field of `def.farmId` (nil = nobody) at (x, z), with what a FieldState:update there reads.
-- Its farmland id differs from its field number, as on real maps.
function World:addField(def)
    local farmland = { id = def.id + 100, farmId = def.farmId or 0 }
    local field = {
        number = def.id,
        posX = def.x or def.id * 100,
        posZ = def.z or def.id * 100,
        areaHa = def.areaHa or 2.5,
        farmland = farmland,
        fieldState = { ownerFarmId = 15 },
    }
    function field:getId()
        return self.number
    end
    farmland.field = field
    self.farmlands[farmland.id] = farmland
    local list = self.fieldManager.fields
    list[#list + 1] = field
    self.ground[key(field.posX, field.posZ)] = def.state or {}
    return field
end

local function installFields(world)
    FakeEngine.define("FruitType", { UNKNOWN = 0 })
    FakeEngine.define("FieldGroundType", {})
    for name, value in pairs(State.GROUND) do
        FieldGroundType[name] = value
    end
    function FieldGroundType.getValueByType(groundType)
        return groundType + 100
    end
    FakeEngine.define("FieldDensityMap", { SPRAY_LEVEL = "SPRAY_LEVEL", LIME_LEVEL = "LIME_LEVEL" })
    FakeEngine.mission.fieldGroundSystem = {
        getMaxValue = function(_, densityMap)
            assert(densityMap ~= nil, "getMaxValue: no density map")
            return densityMap == "SPRAY_LEVEL" and 2 or 3
        end,
    }

    local descs = {}
    for _, def in ipairs(State.FRUITS) do
        descs[def.index] = fruit(def)
    end
    world.fruits = descs
    FakeEngine.define("g_fruitTypeManager", {
        getFruitTypeByIndex = function(_, index)
            return descs[index]
        end,
    })

    -- state.md: FieldState fields, FieldState:update(x, z) on a fresh FieldState.new()
    local stateMt = {}
    stateMt.__index = stateMt
    function stateMt:update(x, z)
        assert(getmetatable(self) == stateMt, "update: not called on a field state")
        assert(type(x) == "number" and type(z) == "number", "update: needs world x and z")
        world.samples = world.samples + 1
        local values = world.ground[key(x, z)] or {}
        for name, value in pairs(values) do
            self[name] = value
        end
    end
    FakeEngine.define("FieldState", {
        new = function(customMt)
            assert(customMt == nil, "FieldState.new: called with a colon")
            return setmetatable({
                isValid = false,
                fruitTypeIndex = FruitType.UNKNOWN,
                growthState = 0,
                groundType = FieldGroundType.NONE,
                sprayLevel = 0,
                limeLevel = 0,
                plowLevel = 0,
                weedState = 0,
                ownerFarmId = 0,
            }, stateMt)
        end,
    })

    -- state.md: g_fieldManager.fields (no getFields), getFieldById
    local fieldManager = { fields = {} }
    function fieldManager:getFieldById(fieldId)
        for _, field in ipairs(self.fields) do
            if field.number == fieldId then
                return field
            end
        end
        return nil
    end
    world.fieldManager = FakeEngine.define("g_fieldManager", fieldManager)

    -- state.md: Field ownership (getFarmlandOwner, 0 = nobody), Farmland lookups by position
    local farmlandManager = {}
    function farmlandManager:getFarmlandOwner(farmlandId)
        local farmland = world.farmlands[farmlandId]
        return farmland ~= nil and farmland.farmId or 0
    end
    function farmlandManager:getFarmlandAtWorldPosition(x, z)
        assert(type(x) == "number" and type(z) == "number", "needs world x and z")
        for _, farmland in pairs(world.farmlands) do
            local field = farmland.field
            if math.abs(field.posX - x) < 40 and math.abs(field.posZ - z) < 40 then
                return farmland
            end
        end
        return nil
    end
    FakeEngine.define("g_farmlandManager", farmlandManager)
    FakeEngine.define("g_modIsLoaded", {})
end

-- ---------------------------------------------------------------- vehicles

local function addUnit(vehicle, def)
    local units = vehicle.spec_fillUnit.fillUnits
    units[#units + 1] = {
        capacity = def.capacity or 1000,
        fillLevel = def.level or 0,
        fillType = def.fillType or FillType.UNKNOWN,
    }
    return #units
end

-- state.md: FillUnit API (percentage is a fraction; level 0 reads as UNKNOWN fill type)
local function fillUnitApi(vehicle)
    vehicle.spec_fillUnit = { fillUnits = {} }
    function vehicle:getFillUnitCapacity(index)
        local unit = self.spec_fillUnit.fillUnits[index]
        return unit and unit.capacity or nil
    end
    function vehicle:getFillUnitFillLevelPercentage(index)
        local unit = self.spec_fillUnit.fillUnits[index]
        if unit == nil or unit.capacity == 0 then
            return 0
        end
        return unit.fillLevel / unit.capacity
    end
    function vehicle:getFillUnitFillType(index)
        local unit = self.spec_fillUnit.fillUnits[index]
        if unit == nil or unit.fillLevel <= 0 then
            return FillType.UNKNOWN
        end
        return unit.fillType
    end
    function vehicle:getFillUnitLastValidFillType(index)
        local unit = self.spec_fillUnit.fillUnits[index]
        return unit and unit.fillType or FillType.UNKNOWN
    end
end

-- A vehicle or implement. def: { id, name, farmId, enterable (default true), propertyState,
-- showInOverview, broken, fuel = {level, capacity, fillType}, damage, seed, spray, grain,
-- harvester }. Fill defs are { level, capacity, fillType }.
function State.vehicle(def)
    def = def or {}
    local vehicle = FakeEngine.vehicle(def)
    vehicle.propertyState = def.propertyState or VehiclePropertyState.OWNED
    vehicle.showInVehicleOverview = def.showInOverview ~= false
    vehicle.aiActive = false
    vehicle.childVehicles = { vehicle }

    -- state.md: vehicle list (getShowInVehiclesOverview body)
    function vehicle:getShowInVehiclesOverview()
        return self.showInVehicleOverview
            and (
                self.propertyState == VehiclePropertyState.OWNED
                or self.propertyState == VehiclePropertyState.LEASED
            )
    end
    function vehicle:getIsAIActive()
        return self.aiActive
    end
    function vehicle:getChildVehicles()
        return self.childVehicles
    end

    -- state.md: Enter and leave a vehicle (Enterable bodies)
    if def.enterable ~= false then
        vehicle.spec_enterable = {
            isEntered = false,
            isControlled = false,
            isBroken = def.broken == true,
            isLeavingAllowed = true,
        }
        function vehicle:getIsEnterable()
            local spec = self.spec_enterable
            return not spec.isBroken
                and not spec.isControlled
                and FakeEngine.mission.accessHandler:canPlayerAccess(self)
        end
        function vehicle:getIsLeavingAllowed()
            return self.spec_enterable.isLeavingAllowed
        end
        function vehicle:doLeaveVehicle()
            local spec = self.spec_enterable
            if not spec.isEntered or not spec.isLeavingAllowed then
                return
            end
            g_localPlayer:leaveVehicle()
        end
    end

    fillUnitApi(vehicle)
    if def.fuel ~= nil then
        local fillType = def.fuel.fillType or FillType.DIESEL
        local index = addUnit(vehicle, {
            level = def.fuel.level,
            capacity = def.fuel.capacity,
            fillType = fillType,
        })
        vehicle.spec_motorized =
            { consumersByFillType = { [fillType] = { fillUnitIndex = index } } }
        function vehicle:getConsumerFillUnitIndex(fillTypeIndex)
            local consumer = self.spec_motorized.consumersByFillType[fillTypeIndex]
            return consumer and consumer.fillUnitIndex or nil
        end
    end
    if def.damage ~= nil then
        vehicle.spec_wearable = { damage = def.damage }
        function vehicle:getDamageAmount()
            return self.spec_wearable.damage
        end
    end
    if def.seed ~= nil then
        local seed = def.seed
        local index = addUnit(vehicle, {
            level = seed.level,
            capacity = seed.capacity,
            fillType = seed.fillType or FillType.SEEDS,
        })
        vehicle.spec_sowingMachine = { fillUnitIndex = index }
        function vehicle:getSowingMachineFillUnitIndex()
            return self.spec_sowingMachine.fillUnitIndex
        end
    end
    if def.spray ~= nil then
        local index = addUnit(vehicle, def.spray)
        vehicle.spec_sprayer = { fillUnitIndex = index }
        function vehicle:getSprayerFillUnitIndex()
            return self.spec_sprayer.fillUnitIndex
        end
    end
    if def.grain ~= nil or def.harvester then
        local grain = def.grain or {}
        local index = addUnit(vehicle, {
            level = grain.level,
            capacity = grain.capacity,
            fillType = grain.fillType or FillType.WHEAT,
        })
        vehicle.spec_combine = { fillUnitIndex = index }
    end
    return vehicle
end

-- Attach an implement to a vehicle's train (state.md: Attached implements).
function State.attach(vehicle, implement)
    vehicle.childVehicles[#vehicle.childVehicles + 1] = implement
    implement.rootVehicle = vehicle
end

local function installVehicles(world)
    local fillType = FakeEngine.define("FillType", {})
    for name, value in pairs(State.FILL) do
        fillType[name] = value
    end
    FakeEngine.define("g_fillTypeManager", {
        getFillTypeByIndex = function(_, index)
            local title = FILL_TITLES[index]
            if title == nil then
                return nil
            end
            return { index = index, title = title }
        end,
    })
    FakeEngine.define("VehiclePropertyState", { NONE = 1, OWNED = 2, LEASED = 3, MISSION = 4 })

    -- state.md: Enter and leave a vehicle (g_localPlayer:requestToEnterVehicle, leaveVehicle)
    local player = FakeEngine.player
    world.enterRequests = {}
    function player:requestToEnterVehicle(vehicle)
        assert(type(vehicle) == "table" and vehicle.spec_enterable ~= nil, "not enterable")
        world.enterRequests[#world.enterRequests + 1] = vehicle
        if FakeEngine.current ~= nil then
            FakeEngine.current.spec_enterable.isEntered = false
        end
        vehicle.spec_enterable.isEntered = true
        FakeEngine.enter(vehicle)
    end
    function player:leaveVehicle()
        if FakeEngine.current ~= nil then
            FakeEngine.current.spec_enterable.isEntered = false
        end
        FakeEngine.enter(nil)
    end
end

-- ---------------------------------------------------------------- animals

-- An animal pen. def: { id, name, farmId, animals, food = {level, capacity},
-- water = {level, capacity} or "auto" }.
function World:addPen(def)
    local pen = {
        uniqueId = def.id,
        name = def.name or "Cow Barn",
        ownerFarmId = def.farmId or FakeEngine.farmId,
        animals = def.animals or 10,
        spec_husbandryAnimals = {},
    }
    function pen:getUniqueId()
        return self.uniqueId
    end
    function pen:getName()
        return self.name
    end
    function pen:getNumOfAnimals()
        return self.animals
    end
    if def.food ~= nil then
        pen.spec_husbandryFood =
            { fillLevels = { [1] = def.food.level }, capacity = def.food.capacity }
        function pen:getTotalFood()
            local total = 0
            for _, level in pairs(self.spec_husbandryFood.fillLevels) do
                total = total + level
            end
            return total
        end
        function pen:getFoodCapacity()
            return self.spec_husbandryFood.capacity
        end
    end
    if def.water ~= nil then
        local auto = def.water == "auto"
        pen.spec_husbandryWater = { automaticWaterSupply = auto, fillType = FillType.WATER }
        pen.waterLevel = auto and 0 or def.water.level
        pen.waterCapacity = auto and 0 or def.water.capacity
        function pen:getHusbandryFillLevel(fillTypeIndex)
            assert(fillTypeIndex == FillType.WATER, "getHusbandryFillLevel: wrong fill type")
            return self.waterLevel
        end
        function pen:getHusbandryCapacity(fillTypeIndex)
            assert(fillTypeIndex == FillType.WATER, "getHusbandryCapacity: wrong fill type")
            return self.waterCapacity
        end
    end
    local list = self.placeableSystem.placeables
    list[#list + 1] = pen
    return pen
end

-- Install every stand-in of the state area on top of FakeEngine.install().
function State.install()
    local world = setmetatable({
        nextJobId = 0,
        farmlands = {},
        ground = {},
        samples = 0,
    }, World)
    installVehicles(world)
    installAi(world)
    installFields(world)
    world.placeableSystem = { placeables = {} }
    FakeEngine.mission.placeableSystem = world.placeableSystem
    return world
end

State.World = World

return State
