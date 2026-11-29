-- Fleet organisation (FLT-1..4, FLT-6): tags, favourites and crews, all chosen from fixed
-- pick-lists so the player never types. Everything is keyed by the vehicle's unique id, and
-- ids the game no longer reports are kept, because a vehicle can be absent for a while.

local FleetModel = {}
FleetModel.__index = FleetModel

FleetModel.ICONS = {
    "tag_tractor",
    "tag_harvester",
    "tag_trailer",
    "tag_seeder",
    "tag_sprayer",
    "tag_plough",
    "tag_loader",
    "tag_truck",
    "tag_mower",
    "tag_baler",
    "tag_car",
    "tag_star",
}
FleetModel.SHAPES = { "circle", "square", "triangle", "diamond", "star", "cross" }
-- The names are the keys of Theme.BADGE_COLOURS, which holds the contrast-checked values.
FleetModel.COLOURS = { "orange", "blue", "green", "pink", "yellow", "purple" }
FleetModel.NICK_FIRST = {
    "Big",
    "Little",
    "Red",
    "Blue",
    "Green",
    "Old",
    "New",
    "Fast",
    "Main",
    "Field",
    "Yard",
    "My",
}
FleetModel.NICK_SECOND = {
    "Tractor",
    "Harvester",
    "Trailer",
    "Seeder",
    "Sprayer",
    "Plough",
    "Loader",
    "Truck",
    "Mower",
    "Baler",
    "One",
    "Two",
    "Three",
    "Helper",
}
FleetModel.CREW_NAMES = {
    "Harvest crew",
    "Seeding crew",
    "Hay crew",
    "Yard crew",
    "Crew A",
    "Crew B",
}

local DEFAULT_ICON = "tag_tractor"
local NAME_WORDS = 2
local GROUP_FAVOURITE = 1
local GROUP_CREW = 2
local GROUP_REST = 3

local function isId(value)
    return type(value) == "string" and value ~= ""
end

local function isIndex(value, limit, minimum)
    return type(value) == "number"
        and value == math.floor(value)
        and value >= minimum
        and value <= limit
end

local function oneOf(list, value)
    return Taca.Util.indexOf(list, value) ~= nil
end

-- Returns a clean tag table, or nil and a reason. Absent fields stay absent; present ones
-- must come from the pick-lists. A nickname needs its second word (FLT-1).
local function cleanTag(tag)
    if type(tag) ~= "table" then
        return nil, "not_found"
    end
    local clean = {}
    if tag.icon ~= nil then
        if not oneOf(FleetModel.ICONS, tag.icon) then
            return nil, "not_found"
        end
        clean.icon = tag.icon
    end
    if tag.shape ~= nil then
        if not oneOf(FleetModel.SHAPES, tag.shape) then
            return nil, "not_found"
        end
        clean.shape = tag.shape
    end
    if tag.colour ~= nil then
        if not oneOf(FleetModel.COLOURS, tag.colour) then
            return nil, "not_found"
        end
        clean.colour = tag.colour
    end
    local first = tag.nickFirst == nil and 0 or tag.nickFirst
    local second = tag.nickSecond == nil and 0 or tag.nickSecond
    if
        not isIndex(first, #FleetModel.NICK_FIRST, 0)
        or not isIndex(second, #FleetModel.NICK_SECOND, 0)
    then
        return nil, "not_found"
    end
    if second > 0 then
        clean.nickFirst = first
        clean.nickSecond = second
    elseif first > 0 then
        return nil, "not_found"
    end
    return clean
end

local function hasFields(tag)
    return next(tag) ~= nil
end

function FleetModel.new()
    local self = setmetatable({}, FleetModel)
    self.tags = {}
    self.favs = {}
    self.crewList = {}
    self.nextCrewId = 1
    return self
end

-- FLT-1: replaces the vehicle's whole tag. A tag with no fields removes it.
function FleetModel:setTag(id, tag)
    if not isId(id) then
        return false, "not_found"
    end
    local clean, reason = cleanTag(tag)
    if clean == nil then
        return false, reason
    end
    if hasFields(clean) then
        self.tags[id] = clean
    else
        self.tags[id] = nil
    end
    return true
end

function FleetModel:clearTag(id)
    self.tags[id] = nil
end

function FleetModel:tag(id)
    local stored = self.tags[id]
    if stored == nil then
        return nil
    end
    return Taca.Util.copy(stored)
end

-- The nickname when there is one, else the first words of the game's name so a card stays
-- short (BRD-5).
function FleetModel:displayName(card)
    local stored = type(card) == "table" and self.tags[card.id] or nil
    if stored ~= nil and stored.nickSecond ~= nil then
        local second = Taca.Strings.label("nick.second." .. stored.nickSecond)
        if stored.nickFirst == 0 then
            return second
        end
        -- The order of the two words belongs to the language ("Big Tractor", "Tarracóir Mór").
        return Taca.Strings.label("nick.order", {
            first = Taca.Strings.label("nick.first." .. stored.nickFirst),
            second = second,
        })
    end
    local name = type(card) == "table" and card.name or nil
    return Taca.Util.shortName(type(name) == "string" and name or "", NAME_WORDS)
end

-- FLT-2
function FleetModel:setFavourite(id, value)
    if not isId(id) then
        return false
    end
    self.favs[id] = value and true or nil
    return true
end

function FleetModel:toggleFavourite(id)
    local now = not self:isFavourite(id)
    self:setFavourite(id, now)
    return self:isFavourite(id)
end

function FleetModel:isFavourite(id)
    return self.favs[id] == true
end

function FleetModel:favourites()
    return Taca.Util.copy(self.favs)
end

-- FLT-3
local function findCrew(self, crewId)
    for index = 1, #self.crewList do
        if self.crewList[index].id == crewId then
            return self.crewList[index], index
        end
    end
    return nil
end

local function crewIndexOf(self, vehicleId)
    for index = 1, #self.crewList do
        if Taca.Util.indexOf(self.crewList[index].members, vehicleId) ~= nil then
            return index
        end
    end
    return nil
end

function FleetModel:createCrew(nameIndex)
    if not isIndex(nameIndex, #FleetModel.CREW_NAMES, 1) then
        return nil, "not_found"
    end
    local id = self.nextCrewId
    self.nextCrewId = id + 1
    self.crewList[#self.crewList + 1] = { id = id, nameIndex = nameIndex, members = {} }
    return id
end

-- Organisational data only: no vehicle, worker or job in the game is touched.
function FleetModel:deleteCrew(crewId)
    local _, index = findCrew(self, crewId)
    if index == nil then
        return false, "not_found"
    end
    table.remove(self.crewList, index)
    return true
end

-- A vehicle is in at most one crew, so adding moves it.
function FleetModel:addToCrew(crewId, vehicleId)
    local crew = findCrew(self, crewId)
    if crew == nil or not isId(vehicleId) then
        return false, "not_found"
    end
    self:removeFromCrew(vehicleId)
    crew.members[#crew.members + 1] = vehicleId
    return true
end

function FleetModel:removeFromCrew(vehicleId)
    local index = crewIndexOf(self, vehicleId)
    if index == nil then
        return false, "not_found"
    end
    local members = self.crewList[index].members
    table.remove(members, Taca.Util.indexOf(members, vehicleId))
    return true
end

local function copyCrew(crew)
    return { id = crew.id, nameIndex = crew.nameIndex, members = Taca.Util.copy(crew.members) }
end

function FleetModel:crewOf(vehicleId)
    local index = crewIndexOf(self, vehicleId)
    if index == nil then
        return nil
    end
    return copyCrew(self.crewList[index])
end

function FleetModel:crews()
    local out = {}
    for index = 1, #self.crewList do
        out[index] = copyCrew(self.crewList[index])
    end
    table.sort(out, function(a, b)
        return a.id < b.id
    end)
    return out
end

-- FLT-2, FLT-4: favourites, then crew members by crew, then the rest. Inside a group the
-- order is the display name (case-insensitive), then the id, so it never shuffles.
function FleetModel:order(cards)
    local rows = {}
    for index = 1, #cards do
        local card = cards[index]
        if type(card) == "table" and isId(card.id) then
            local crewIndex = crewIndexOf(self, card.id)
            local group = GROUP_REST
            local crewId = 0
            if self:isFavourite(card.id) then
                group = GROUP_FAVOURITE
            elseif crewIndex ~= nil then
                group = GROUP_CREW
                crewId = self.crewList[crewIndex].id
            end
            rows[#rows + 1] = {
                card = card,
                group = group,
                crewId = crewId,
                name = string.lower(self:displayName(card)),
            }
        end
    end
    table.sort(rows, function(a, b)
        if a.group ~= b.group then
            return a.group < b.group
        end
        if a.crewId ~= b.crewId then
            return a.crewId < b.crewId
        end
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.card.id < b.card.id
    end)
    local out = {}
    for index = 1, #rows do
        out[index] = rows[index].card
    end
    return out
end

-- FLT-2: the next or previous vehicle in picker order, wrapping. Vehicles with a worker
-- driving are skipped, unless every other vehicle has one too.
function FleetModel:cycle(currentId, direction, cards)
    local ordered = self:order(cards)
    local count = #ordered
    local step = (type(direction) == "number" and direction < 0) and -1 or 1
    local position = nil
    local anyFree = false
    for index = 1, count do
        local card = ordered[index]
        if card.id == currentId then
            position = index
        elseif not card.workerActive then
            anyFree = true
        end
    end
    local start = position or (step == 1 and 0 or count + 1)
    for offset = 1, count do
        local card = ordered[(start - 1 + step * offset) % count + 1]
        if card.id ~= currentId and (not anyFree or not card.workerActive) then
            return card.id
        end
    end
    return nil
end

-- FLT-3: "go to next in crew".
function FleetModel:nextInCrew(currentId, cards)
    local crew = self:crewOf(currentId)
    if crew == nil then
        return nil
    end
    local present = {}
    for index = 1, #cards do
        if type(cards[index]) == "table" then
            present[cards[index].id] = true
        end
    end
    local members = crew.members
    local position = Taca.Util.indexOf(members, currentId)
    for offset = 1, #members - 1 do
        local id = members[(position - 1 + offset) % #members + 1]
        if present[id] then
            return id
        end
    end
    return nil
end

-- FLT-4: what the picker grid draws for each vehicle.
function FleetModel:pickerCards(cards)
    local ordered = self:order(cards)
    local out = {}
    for index = 1, #ordered do
        local card = ordered[index]
        local stored = self.tags[card.id] or {}
        local crew = self:crewOf(card.id)
        out[index] = {
            id = card.id,
            name = self:displayName(card),
            icon = stored.icon or DEFAULT_ICON,
            shape = stored.shape,
            colour = stored.colour,
            favourite = self:isFavourite(card.id),
            crewNameId = crew and ("crew.name." .. crew.nameIndex) or nil,
            workerActive = card.workerActive,
            isCurrent = card.isCurrent,
            fuelPct = card.fuelPct,
            fills = card.fills,
        }
    end
    return out
end

-- FLT-6: plain lists in a fixed order, so the saved file is the same every time.
function FleetModel:serialize()
    local tags = {}
    for _, id in ipairs(Taca.Util.sortedKeys(self.tags)) do
        local entry = Taca.Util.copy(self.tags[id])
        entry.id = id
        tags[#tags + 1] = entry
    end
    local favourites = Taca.Util.sortedKeys(self.favs)
    return { tags = tags, favourites = favourites, crews = self:crews() }
end

local function asList(value)
    if type(value) == "table" then
        return value
    end
    return {}
end

-- Bad entries are dropped, never fatal; one warning says how many.
function FleetModel:restore(data)
    self.tags = {}
    self.favs = {}
    self.crewList = {}
    self.nextCrewId = 1
    data = type(data) == "table" and data or {}
    local dropped = 0

    for _, entry in ipairs(asList(data.tags)) do
        local clean = type(entry) == "table" and isId(entry.id) and cleanTag(entry) or nil
        if clean ~= nil and hasFields(clean) then
            self.tags[entry.id] = clean
        else
            dropped = dropped + 1
        end
    end

    for _, id in ipairs(asList(data.favourites)) do
        if isId(id) then
            self.favs[id] = true
        else
            dropped = dropped + 1
        end
    end

    for _, entry in ipairs(asList(data.crews)) do
        local valid = type(entry) == "table"
            and isIndex(entry.id, math.huge, 1)
            and isIndex(entry.nameIndex, #FleetModel.CREW_NAMES, 1)
            and findCrew(self, entry.id) == nil
        if valid then
            local crew = { id = entry.id, nameIndex = entry.nameIndex, members = {} }
            self.crewList[#self.crewList + 1] = crew
            if entry.id >= self.nextCrewId then
                self.nextCrewId = entry.id + 1
            end
            for _, vehicleId in ipairs(asList(entry.members)) do
                if isId(vehicleId) and crewIndexOf(self, vehicleId) == nil then
                    crew.members[#crew.members + 1] = vehicleId
                else
                    dropped = dropped + 1
                end
            end
        else
            dropped = dropped + 1
        end
    end

    if dropped > 0 then
        Taca.Log.warn("FleetModel: dropped %d invalid saved entries", dropped)
    end
end

Taca.FleetModel = FleetModel
