-- The card shown on load: where the player left off (FLT-5). Short on purpose, at most
-- seven lines, so a slow reader is not faced with a wall of text (D12).

local ResumeModel = {}

local MAX_ACTIVITIES = 3
local MAX_ATTENTION = 3
local DEFAULT_ICON = "tag_tractor"
local ACTIVITY_ICONS = {
    enter = "enter",
    work = "work",
    worker = "worker",
    attach = "attach",
    save = "save",
}

-- Returns nil when there is nothing worth showing, as on a brand-new save.
function ResumeModel.build(input)
    if type(input) ~= "table" then
        return nil
    end
    local card = type(input.lastVehicle) == "table" and input.lastVehicle or nil
    local name = input.lastVehicleName
    if type(name) ~= "string" and card ~= nil and type(card.name) == "string" then
        name = card.name
    end
    if type(name) ~= "string" then
        name = nil
    end
    local activities = type(input.activities) == "table" and input.activities or {}
    local attention = type(input.attention) == "table" and input.attention or {}
    if card == nil and name == nil and #activities == 0 and #attention == 0 then
        return nil
    end

    local lines = {}
    if name ~= nil then
        lines[1] = {
            icon = card and card.icon or DEFAULT_ICON,
            stringId = "resume.vehicle",
            args = { vehicle = name },
        }
    else
        lines[1] = { icon = DEFAULT_ICON, stringId = "resume.novehicle", args = {} }
    end

    for index = 1, math.min(#activities, MAX_ACTIVITIES) do
        local entry = activities[index]
        lines[#lines + 1] = {
            icon = ACTIVITY_ICONS[entry.kind] or "info",
            stringId = entry.stringId,
            args = entry.args or {},
        }
    end

    for index = 1, math.min(#attention, MAX_ATTENTION) do
        local item = attention[index]
        lines[#lines + 1] = {
            icon = item.icon or "attention",
            stringId = item.stringId,
            args = item.args or {},
        }
    end

    local primary = nil
    if card ~= nil and type(card.id) == "string" and card.id ~= "" then
        primary = { stringId = "resume.go", command = "fleet.enter", args = { id = card.id } }
    end

    return {
        titleId = "resume.title",
        lines = lines,
        primary = primary,
        secondary = { stringId = "ui.close", command = "overlay.close" },
    }
end

Taca.ResumeModel = ResumeModel
