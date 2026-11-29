local Load = require("spec.support.load")

describe("ActionsConfig", function()
    local C

    before_each(function()
        Load.core()
        C = Taca.ActionsConfig
    end)

    it("passes its own validation", function()
        local ok, problems = C.validate()
        assert.same({}, problems)
        assert.is_true(ok)
    end)

    it("has a label of at most 3 words and a speak string for every id", function()
        for _, id in ipairs(C.commandIds()) do
            local label = Taca.Strings.label("cmd." .. id)
            local _, spaces = label:gsub(" ", "")
            assert.is_true(spaces <= 2, id .. ": " .. label)
            assert.is_true(#Taca.Strings.speak("cmd." .. id) > 0, id)
        end
    end)

    it("gives a copy, so a caller can never disturb the fixed order", function()
        local ids = C.commandIds()
        ids[1] = "changed"
        assert.equals("fleet.leave", C.commandIds()[1])
    end)

    it("names a command listed twice", function()
        C.LIST[#C.LIST + 1] = "game.pause"
        local ok, problems = C.validate()
        assert.is_false(ok)
        assert.same({ "game.pause is listed twice" }, problems)
    end)

    it("names a command with no string", function()
        C.LIST[#C.LIST + 1] = "no.such"
        local ok, problems = C.validate()
        assert.is_false(ok)
        assert.same({ "no string cmd.no.such" }, problems)
    end)
end)
