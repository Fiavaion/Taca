local Helper = require("spec.commands.helper")

-- G3: the mouse alone reaches every command. A command is on the Action Wheel, on the "All
-- actions" screen, or on one of the routes named here. A new command with none of the three
-- fails this spec.
local OTHER_ROUTE = {
    ["smart.click"] = "the left button",
    ["mode.look"] = "the right button",
    ["mode.toolaxes"] = "the left button in tool mode",
    ["game.wheel"] = "the middle button",
    ["vehicle.speed.up"] = "the mouse wheel",
    ["vehicle.speed.down"] = "the mouse wheel",
    ["walk.faster"] = "the mouse wheel on foot",
    ["walk.slower"] = "the mouse wheel on foot",
    ["overlay.close"] = "the Close button of every screen, and the right button",
    ["fleet.enter"] = "a vehicle tile in the picker and Go there on a Farm Board card",
    ["worker.stop"] = "the Stop button on a Working now card",
    ["board.dismiss"] = "the Hide button on a Needs attention card",
    ["field.show"] = "the button on a Next up card, in a game that can show the field",
    ["speech.read"] = "its own button, since the pointer must stay on what is read",
    -- Not for the mouse:
    ["walk.stop"] = "the Stop key; the Walk slice and the mouse wheel stop the player too",
    ["vehicle.speed.set"] = "takes a speed: used by the work sequences and by voice",
    ["worker.send"] = "has no button until spike S8 passes (BRD-10)",
    ["voice.heard"] = "sent by the companion program: its answer to one voice recording",
}

describe("mouse reach (G3)", function()
    local h, onWheel, onScreen

    before_each(function()
        h = Helper.new()
        onWheel, onScreen = {}, {}
        for _, id in ipairs(Taca.WheelConfig.commandIds()) do
            onWheel[id] = true
        end
        for _, id in ipairs(Taca.ActionsConfig.commandIds()) do
            onScreen[id] = true
        end
    end)

    it("gives every command a slice, a place on the All actions screen or a named route", function()
        local missing = {}
        for _, def in ipairs(h.reg:list()) do
            if not (onWheel[def.id] or onScreen[def.id] or OTHER_ROUTE[def.id]) then
                missing[#missing + 1] = def.id
            end
        end
        assert.same({}, missing)
    end)

    it("lists on the All actions screen only commands that exist", function()
        for id in pairs(onScreen) do
            assert.is_not_nil(h.reg:get(id), id)
        end
    end)

    it("puts the All actions screen on the wheel in a vehicle and on foot", function()
        for _, context in ipairs({ "vehicle", "foot" }) do
            local found = false
            for _, ring in ipairs(Taca.WheelConfig.RINGS[context]) do
                for _, slice in ipairs(ring) do
                    found = found or slice.id == "game.actions"
                end
            end
            assert.is_true(found, context)
        end
    end)

    it("names another route only for a command that needs one", function()
        for id in pairs(OTHER_ROUTE) do
            assert.is_not_nil(h.reg:get(id), id .. " is not a command")
            assert.is_nil(onWheel[id], id .. " has a slice")
            assert.is_nil(onScreen[id], id .. " is on the screen")
        end
    end)
end)
