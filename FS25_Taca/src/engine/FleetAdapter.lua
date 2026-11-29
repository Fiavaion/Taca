-- Port group `fleet` (FLT-4, BRD-2): the farm's vehicles a player can sit in, with the fuel,
-- wear and tank levels the board warns about, and getting in and out of one.
-- Ledger: docs/engine/state.md section C; entering and leaving: state.md "Enter and leave a
-- vehicle". Read-only except for the player's own seat (D14).

local FleetAdapter = {}

-- Fuels a motor can burn, in the order looked for (state.md: Fuel level).
FleetAdapter.FUELS = { "DIESEL", "ELECTRICCHARGE", "METHANE" }

-- What a sprayer's fill type means on the board (state.md: Fill unit roles). Lime, manure and
-- digestate have no refill warning (AttentionModel), so they are not reported.
FleetAdapter.SPRAY_KINDS = {
    HERBICIDE = "spray",
    FERTILIZER = "fertiliser",
    LIQUIDFERTILIZER = "fertiliser",
}

local function percent(fraction)
    if type(fraction) ~= "number" then
        return nil
    end
    return Taca.Util.clamp(fraction * 100, 0, 100)
end

-- state.md: g_currentMission.vehicleSystem.vehicles (the game's overview gate, plus contract
-- equipment) and "Enter and leave a vehicle" (spec_enterable marks a vehicle with a seat).
-- Contract-equipment test adapted from vdTelemetry (MIT, (c) 2024-2026 VertexDezign / Benjamin
-- Leber), src/collect/FleetExporter.lua.
local function listed(engine, vehicle, farmId)
    if type(vehicle) ~= "table" or vehicle.spec_enterable == nil then
        return false
    end
    if engine:value(vehicle, "getOwnerFarmId") ~= farmId then
        return false
    end
    local inOverview = engine:value(vehicle, "getShowInVehiclesOverview") == true
    local mission = VehiclePropertyState ~= nil and VehiclePropertyState.MISSION or nil
    local contract = mission ~= nil
        and vehicle.propertyState == mission
        and vehicle.spec_pallet == nil
        and vehicle.spec_rideable == nil
    if not inOverview and not contract then
        return false
    end
    local handler = g_currentMission ~= nil and g_currentMission.accessHandler or nil
    return engine:value(handler, "canPlayerAccess", vehicle) == true
end

-- state.md: Fuel level; FillUnit API (the percentage is a fraction)
local function fuelPct(engine, vehicle)
    if vehicle.spec_motorized == nil or FillType == nil then
        return nil
    end
    for _, name in ipairs(FleetAdapter.FUELS) do
        local fillType = FillType[name]
        if fillType ~= nil then
            local index = engine:value(vehicle, "getConsumerFillUnitIndex", fillType)
            if index ~= nil then
                return percent(engine:value(vehicle, "getFillUnitFillLevelPercentage", index))
            end
        end
    end
    return nil
end

-- state.md: Damage and wear (fraction, range inferred)
local function damagePct(engine, vehicle)
    if vehicle.spec_wearable == nil then
        return nil
    end
    return percent(engine:value(vehicle, "getDamageAmount"))
end

-- state.md: FillUnit API. An empty tank reports UNKNOWN; the last type it held names it.
local function fillTypeOf(engine, owner, index)
    local unknown = FillType ~= nil and FillType.UNKNOWN or nil
    local fillType = engine:value(owner, "getFillUnitFillType", index)
    if fillType == nil or fillType == unknown then
        fillType = engine:value(owner, "getFillUnitLastValidFillType", index)
    end
    if fillType == unknown then
        return nil
    end
    return fillType
end

local function sprayKind(fillType)
    if fillType == nil or FillType == nil then
        return nil
    end
    for name, kind in pairs(FleetAdapter.SPRAY_KINDS) do
        if FillType[name] ~= nil and FillType[name] == fillType then
            return kind
        end
    end
    return nil
end

-- state.md: FillUnit API; Fill unit roles (g_fillTypeManager:getFillTypeByIndex(...).title).
-- A capacity of 0 or math.huge (a forage harvester's pass-through tank) has no level to show.
local function addFill(engine, fills, owner, index, kind, fillType)
    if kind == nil then
        return
    end
    local capacity = engine:value(owner, "getFillUnitCapacity", index)
    if type(capacity) ~= "number" or capacity <= 0 or capacity == math.huge then
        return
    end
    local name = nil
    if fillType ~= nil then
        local desc = engine:value(g_fillTypeManager, "getFillTypeByIndex", fillType)
        if type(desc) == "table" and type(desc.title) == "string" then
            name = desc.title
        end
    end
    fills[#fills + 1] = {
        kind = kind,
        name = name,
        pct = percent(engine:value(owner, "getFillUnitFillLevelPercentage", index)),
    }
end

-- state.md: Fill unit roles. Only the tanks the board warns about: seed, spray, fertiliser
-- and the grain tank. A fertilising seeder has both a seed and a fertiliser unit.
local function unitFills(engine, owner, fills)
    if owner.spec_fillUnit == nil then
        return
    end
    local seedIndex = nil
    if owner.spec_sowingMachine ~= nil then
        seedIndex = engine:value(owner, "getSowingMachineFillUnitIndex")
        if seedIndex ~= nil then
            addFill(engine, fills, owner, seedIndex, "seed", fillTypeOf(engine, owner, seedIndex))
        end
    end
    if owner.spec_sprayer ~= nil then
        local index = engine:value(owner, "getSprayerFillUnitIndex")
        if index ~= nil and index ~= seedIndex then
            local fillType = fillTypeOf(engine, owner, index)
            addFill(engine, fills, owner, index, sprayKind(fillType), fillType)
        end
    end
    if type(owner.spec_combine) == "table" and owner.spec_combine.fillUnitIndex ~= nil then
        local index = owner.spec_combine.fillUnitIndex
        addFill(engine, fills, owner, index, "grain", fillTypeOf(engine, owner, index))
    end
end

-- state.md: Attached implements (getChildVehicles is the whole train, the vehicle first)
local function trainFills(engine, vehicle)
    local train = engine:value(vehicle, "getChildVehicles")
    if type(train) ~= "table" then
        train = { vehicle }
    end
    local fills = {}
    for _, member in ipairs(train) do
        if type(member) == "table" then
            unitFills(engine, member, fills)
        end
    end
    return fills
end

-- Tool kinds come from the tool adapter, which owns implement internals (ARCHITECTURE §16).
local function toolKinds(engine, vehicle)
    local kinds = {}
    local adapter = Taca.ToolAdapter
    if adapter == nil or type(adapter.describe) ~= "function" then
        return kinds
    end
    local ok, described = Taca.Safe.call("fleet.describe", adapter.describe, engine, vehicle)
    if ok and type(described) == "table" and type(described.tools) == "table" then
        for _, tool in ipairs(described.tools) do
            if type(tool) == "table" and tool.kind ~= nil then
                kinds[#kinds + 1] = tool.kind
            end
        end
    end
    return kinds
end

-- state.md: vehicle:getIsAIActive; Fill unit roles (spec_combine marks a harvester)
local function card(engine, vehicle, id, current)
    return {
        id = id,
        name = engine:vehicleName(vehicle),
        kind = vehicle.spec_combine ~= nil and "harvester" or "tractor",
        workerActive = engine:value(vehicle, "getIsAIActive") == true,
        isCurrent = vehicle == current,
        fuelPct = fuelPct(engine, vehicle),
        damagePct = damagePct(engine, vehicle),
        fills = trainFills(engine, vehicle),
        tools = toolKinds(engine, vehicle),
    }
end

function FleetAdapter.new(engine)
    local fleet = {}

    -- state.md: g_currentMission.vehicleSystem.vehicles, in the game's own order
    function fleet.list()
        local cards = {}
        local farmId = engine:farmId()
        local mission = g_currentMission
        local system = mission ~= nil and mission.vehicleSystem or nil
        if farmId == nil or system == nil or type(system.vehicles) ~= "table" then
            return cards
        end
        local current = engine:controlledVehicle()
        for _, vehicle in ipairs(system.vehicles) do
            if listed(engine, vehicle, farmId) then
                -- Without a unique id a vehicle cannot be organised, so it is not listed.
                local id = engine:vehicleId(vehicle)
                if id ~= nil then
                    local ok, entry =
                        Taca.Safe.call("fleet.card", card, engine, vehicle, id, current)
                    if ok then
                        cards[#cards + 1] = entry
                    end
                end
            end
        end
        return cards
    end

    -- state.md: Enter and leave a vehicle. A worker driving it is no refusal: the player may
    -- ride along; only the game's own test (broken, someone in it, no access) refuses.
    function fleet.enter(vehicleId)
        local vehicle = engine:vehicleById(vehicleId)
        if type(vehicle) ~= "table" or vehicle.spec_enterable == nil then
            return false, "not_found"
        end
        local farmId = engine:farmId()
        if farmId == nil or not listed(engine, vehicle, farmId) then
            return false, "not_owned"
        end
        if vehicle == engine:controlledVehicle() then
            return true
        end
        if engine:value(vehicle, "getIsEnterable") ~= true then
            return false, "blocked"
        end
        local ok, reason = engine:call(g_localPlayer, "requestToEnterVehicle", vehicle)
        if not ok then
            return false, reason
        end
        return true
    end

    -- state.md: Enter and leave a vehicle (doLeaveVehicle is the game's own leave action)
    function fleet.leave()
        local vehicle = engine:controlledVehicle()
        if vehicle == nil then
            return false, "no_vehicle"
        end
        if engine:value(vehicle, "getIsLeavingAllowed") == false then
            return false, "blocked"
        end
        local ok, reason = engine:call(vehicle, "doLeaveVehicle")
        if not ok then
            return false, reason
        end
        return true
    end

    return { fleet = fleet }, nil
end

Taca.FleetAdapter = FleetAdapter
