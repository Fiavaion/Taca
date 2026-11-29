-- One suggested next step per field (BRD-4). The save's rules decide what may be suggested:
-- a rule that is off never produces its advice, so the player is never told to do something
-- the game does not ask of them (R§3.11).

local FieldAdvice = {}

-- Tool kinds that can do each step. The board uses this to pick a parked vehicle. A
-- `spreader` takes lime, a `sprayer` takes herbicide, and a `fertiliser` tool (manure, slurry)
-- can only fertilise.
FieldAdvice.TOOL_FOR = {
    harvest = { "header" },
    mow = { "mower" },
    plough = { "plough" },
    cultivate = { "cultivator" },
    lime = { "spreader" },
    sow = { "seeder" },
    fertilise = { "spreader", "sprayer", "fertiliser" },
    weed = { "sprayer" },
}

local function advice(snapshot, action, urgency, stringId)
    return {
        fieldId = snapshot.id,
        action = action,
        urgency = urgency,
        icon = "field_" .. action,
        stringId = stringId or ("field." .. action),
        args = { field = snapshot.name, crop = snapshot.crop },
    }
end

-- Steps for ground that has no crop on it, in the order a farmer does them.
local function prepareGround(snapshot, rules)
    if snapshot.needsLime and rules.lime then
        return advice(snapshot, "lime", 55)
    end
    if snapshot.needsPlough and rules.plough then
        return advice(snapshot, "plough", 50)
    end
    local ground = snapshot.ground
    if ground == "stubble" or ground == "grass" or ground == "other" then
        return advice(snapshot, "cultivate", 45)
    end
    return advice(snapshot, "sow", 45)
end

-- `rules` is { plough, lime, weeds } from the save. Always returns an advice; "wait" means
-- there is nothing to do yet.
function FieldAdvice.suggest(snapshot, rules)
    rules = rules or {}
    local stage = snapshot.stage

    if stage == "ready" then
        if snapshot.mown then
            -- Grass waits without loss, so it ranks below a crop that can wither.
            return advice(snapshot, "mow", 70)
        end
        return advice(snapshot, "harvest", 90)
    end
    if stage == "withered" then
        -- The crop is lost; the ground has to be reworked before anything else.
        return advice(snapshot, "cultivate", 50, "field.withered")
    end
    if stage == "growing" or stage == "sown" then
        if snapshot.hasWeeds and rules.weeds then
            return advice(snapshot, "weed", 60)
        end
        if snapshot.canFertilise then
            return advice(snapshot, "fertilise", 40)
        end
        return advice(snapshot, "wait", 0, "field.growing")
    end
    if stage == "harvested" or stage == "empty" then
        return prepareGround(snapshot, rules)
    end
    return advice(snapshot, "wait", 0)
end

local function idBefore(a, b)
    if type(a) == "number" and type(b) == "number" then
        return a < b
    end
    return tostring(a) < tostring(b)
end

-- Most urgent first; equal urgency falls back to field id so the order never depends on
-- how the list arrived (D11).
function FieldAdvice.sort(list)
    local out = Taca.Util.copy(list)
    table.sort(out, function(a, b)
        if a.urgency ~= b.urgency then
            return a.urgency > b.urgency
        end
        return idBefore(a.fieldId, b.fieldId)
    end)
    return out
end

-- The advice for every scanned field, most urgent first.
function FieldAdvice.fromScans(snapshots, rules)
    local list = {}
    for index = 1, #snapshots do
        list[index] = FieldAdvice.suggest(snapshots[index], rules)
    end
    return FieldAdvice.sort(list)
end

Taca.FieldAdvice = FieldAdvice
