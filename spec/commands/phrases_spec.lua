-- The voice vocabulary (SPK-4): what can be said, and for which commands. It is English
-- whatever language the screens are in.

local Helper = require("spec.commands.helper")

-- Commands that need an argument, or belong to the voice machinery itself, or exist only
-- while one screen is open with nothing to say for them.
local NOT_FOR_VOICE = {
    "vehicle.speed.set",
    "fleet.enter",
    "worker.stop",
    "worker.send",
    "field.show",
    "board.dismiss",
    "wheel.more",
    "voice.listen",
    "voice.heard",
}

describe("voice phrases (SPK-4)", function()
    local h, phrases

    before_each(function()
        h = Helper.new()
        phrases = Taca.Phrases.LIST
    end)

    after_each(function()
        Taca.Strings.setLanguage("en")
    end)

    it("covers every command but the ones that need an argument", function()
        local skip = {}
        for _, id in ipairs(NOT_FOR_VOICE) do
            skip[id] = true
        end
        local missing, extra = {}, {}
        for _, def in ipairs(h.reg:list()) do
            if not skip[def.id] and phrases[def.id] == nil then
                missing[#missing + 1] = def.id
            end
        end
        for id in pairs(phrases) do
            if skip[id] or h.reg:get(id) == nil then
                extra[#extra + 1] = id
            end
        end
        table.sort(missing)
        table.sort(extra)
        assert.same({}, missing)
        assert.same({}, extra)
    end)

    it("starts each command with the English words on its button", function()
        for id, list in pairs(phrases) do
            local label = Taca.Strings.label(h.reg:get(id).string)
            assert.equals(string.lower(label), list[1], id)
        end
    end)

    it("gives no phrase to two commands", function()
        local owner = {}
        for id, list in pairs(phrases) do
            for _, phrase in ipairs(list) do
                assert.is_nil(
                    owner[phrase],
                    phrase .. ": " .. id .. " and " .. tostring(owner[phrase])
                )
                owner[phrase] = id
            end
        end
    end)

    it("writes phrases as lower-case words with single spaces", function()
        for id, list in pairs(phrases) do
            assert.is_true(#list >= 1, id)
            for _, phrase in ipairs(list) do
                assert.is_nil(phrase:find("[^a-z ]"), phrase)
                assert.is_nil(phrase:find("  ", 1, true), phrase)
                assert.equals(phrase, phrase:match("^%s*(.-)%s*$"), phrase)
            end
        end
    end)

    it("answers the same in every screen language", function()
        assert.equals("en", Taca.Phrases.LANGUAGE)
        local english = Taca.Phrases.of("vehicle.stop")
        assert.same(phrases["vehicle.stop"], english)
        Taca.Strings.setLanguage("ga")
        assert.same(english, Taca.Phrases.of("vehicle.stop"))
    end)

    it("has none for a command that takes an argument or does not exist", function()
        assert.same({}, Taca.Phrases.of("fleet.enter"))
        assert.same({}, Taca.Phrases.of("no.such.command"))
    end)

    it("has at least the twenty commands the M6 checklist tries", function()
        local count = 0
        for _ in pairs(phrases) do
            count = count + 1
        end
        assert.is_true(count >= 20)
    end)
end)
