-- The three columns of the Farm Board (BRD-1..5). Turns the other models' sorted lists into
-- cards: an icon, a string id, and one big button. It never reorders what it is given (D11).
-- A column shows at most PAGE_SIZE cards; a view with room for fewer (a large UI scale) asks
-- for a smaller `pageSize` and the rest are reached with "More".

local BoardModel = {}

BoardModel.PAGE_SIZE = 5

local URGENT_FROM = 70

local COLUMNS = {
    { id = "attention", titleId = "board.attention", emptyId = "board.attention.empty" },
    { id = "jobs", titleId = "board.jobs", emptyId = "board.jobs.empty" },
    { id = "next", titleId = "board.next", emptyId = "board.next.empty" },
}

local ACTION_LABELS = {
    ["fleet.enter"] = "board.goto",
    ["board.dismiss"] = "cmd.board.dismiss",
}

local function button(stringId, command, args)
    return { stringId = stringId, command = command, args = args }
end

local function attentionCard(item)
    local command = item.action.command
    return {
        key = item.key,
        icon = item.icon,
        stringId = item.stringId,
        args = Taca.Util.deepCopy(item.args),
        urgent = item.urgency >= URGENT_FROM,
        primary = button(
            ACTION_LABELS[command] or ("cmd." .. command),
            command,
            Taca.Util.deepCopy(item.action.args)
        ),
    }
end

local function jobCard(job)
    return {
        key = "job:" .. tostring(job.jobId),
        icon = job.icon,
        stringId = job.stringId,
        args = Taca.Util.deepCopy(job.args),
        urgent = false,
        primary = button("board.goto", "fleet.enter", { id = job.vehicleId }),
        secondary = button("cmd.worker.stop", "worker.stop", { jobId = job.jobId }),
    }
end

local function hasAny(owned, wanted)
    for index = 1, #wanted do
        if Taca.Util.indexOf(owned, wanted[index]) ~= nil then
            return true
        end
    end
    return false
end

local function canDo(vehicle, action)
    if vehicle.workerActive then
        return false
    end
    if action == "harvest" and vehicle.kind == "harvester" then
        return true
    end
    local wanted = Taca.FieldAdvice.TOOL_FOR[action]
    return wanted ~= nil and hasAny(vehicle.tools or {}, wanted)
end

-- Favourites first, then by name, then id, so the pick never depends on list order.
local function preferred(a, b, favourites)
    local favA, favB = favourites[a.id] == true, favourites[b.id] == true
    if favA ~= favB then
        return favA
    end
    if a.name ~= b.name then
        return a.name < b.name
    end
    return tostring(a.id) < tostring(b.id)
end

local function suitableVehicle(vehicles, favourites, action)
    local best = nil
    for index = 1, #vehicles do
        local vehicle = vehicles[index]
        if canDo(vehicle, action) and (best == nil or preferred(vehicle, best, favourites)) then
            best = vehicle
        end
    end
    return best
end

-- A card with no suitable parked vehicle offers the field on the map when the game can show
-- it, and otherwise has no button: it still says what the field needs.
local function nextCard(advice, vehicles, favourites, canShowField)
    local args = Taca.Util.copy(advice.args)
    local card = {
        key = "field:" .. tostring(advice.fieldId),
        icon = advice.icon,
        stringId = advice.stringId,
        args = args,
        urgent = false,
    }
    local vehicle = suitableVehicle(vehicles, favourites, advice.action)
    if vehicle ~= nil then
        args.vehicle = Taca.Util.shortName(vehicle.name, 2)
        card.primary = button("board.goto", "fleet.enter", { id = vehicle.id })
    elseif canShowField then
        card.primary = button("cmd.field.show", "field.show", { fieldId = advice.fieldId })
    end
    return card
end

local function pageOf(requested, pageCount)
    local page = type(requested) == "number" and math.floor(requested) or 1
    return Taca.Util.clamp(page, 1, pageCount)
end

local function pageSizeOf(requested)
    if type(requested) ~= "number" then
        return BoardModel.PAGE_SIZE
    end
    return Taca.Util.clamp(math.floor(requested), 1, BoardModel.PAGE_SIZE)
end

local function column(definition, cards, requestedPage, pageSize)
    local pageCount = math.max(1, math.ceil(#cards / pageSize))
    local page = pageOf(requestedPage, pageCount)
    local shown = {}
    local first = (page - 1) * pageSize
    for index = 1, pageSize do
        shown[index] = cards[first + index]
    end
    return {
        id = definition.id,
        titleId = definition.titleId,
        emptyId = definition.emptyId,
        cards = shown,
        page = page,
        pageCount = pageCount,
        hasMore = pageCount > 1,
    }
end

-- The advice that makes a "Next up" card: everything but "wait".
local function actionable(list)
    local out = {}
    for _, advice in ipairs(list or {}) do
        if advice.action ~= "wait" then
            out[#out + 1] = advice
        end
    end
    return out
end

function BoardModel.build(input)
    local pages = input.pages or {}
    local favourites = input.favourites or {}
    local vehicles = input.vehicles or {}
    local pageSize = pageSizeOf(input.pageSize)

    local attention = {}
    for index, item in ipairs(input.attention or {}) do
        attention[index] = attentionCard(item)
    end

    local jobs = {}
    for index, job in ipairs(input.jobs or {}) do
        jobs[index] = jobCard(job)
    end

    local upcoming = {}
    for index, advice in ipairs(actionable(input.advice)) do
        upcoming[index] = nextCard(advice, vehicles, favourites, input.canShowField == true)
    end

    return {
        columns = {
            column(COLUMNS[1], attention, pages.attention, pageSize),
            column(COLUMNS[2], jobs, pages.jobs, pageSize),
            column(COLUMNS[3], upcoming, pages.next, pageSize),
        },
    }
end

-- How many cards each column holds over all its pages, as spoken when the board opens
-- (SPK-1). Takes the same `attention`, `jobs` and `advice` as `build`.
function BoardModel.counts(input)
    return {
        attention = #(input.attention or {}),
        working = #(input.jobs or {}),
        next = #actionable(input.advice),
    }
end

-- The page "More" moves to: the next one, or back to the first after the last. Returns the
-- number only; the caller keeps the page state and rebuilds the board.
function BoardModel.nextPage(board, columnId)
    for _, col in ipairs(board.columns) do
        if col.id == columnId then
            if col.page >= col.pageCount then
                return 1
            end
            return col.page + 1
        end
    end
    return nil
end

Taca.BoardModel = BoardModel
