-- CFG-5: the Irish table says everything the English one says. A missing id would fall back
-- to English in the middle of an Irish screen; a missing placeholder would drop a name or a
-- number from a sentence.

local Load = require("spec.support.load")

describe("Irish strings (CFG-5)", function()
    local en, ga

    before_each(function()
        Load.core()
        en = Taca.Strings.TABLES.en
        ga = Taca.Strings.TABLES.ga
    end)

    local function placeholders(text)
        local found = {}
        for key in text:gmatch("{(%w+)}") do
            found[#found + 1] = key
        end
        table.sort(found)
        return found
    end

    it("has every id the English table has, and no other", function()
        local missing, extra = {}, {}
        for id in pairs(en) do
            if ga[id] == nil then
                missing[#missing + 1] = id
            end
        end
        for id in pairs(ga) do
            if en[id] == nil then
                extra[#extra + 1] = id
            end
        end
        table.sort(missing)
        table.sort(extra)
        assert.same({}, missing)
        assert.same({}, extra)
    end)

    it("gives every entry a non-empty label and speak text (D12)", function()
        for id, entry in pairs(ga) do
            assert.is_string(entry.label, id)
            assert.is_string(entry.speak, id)
            assert.is_true(#entry.label > 0, id)
            assert.is_true(#entry.speak > 0, id)
        end
    end)

    it("fills the same placeholders as English, in label and in speak", function()
        for id, entry in pairs(ga) do
            assert.same(placeholders(en[id].label), placeholders(entry.label), id .. " label")
            assert.same(placeholders(en[id].speak), placeholders(entry.speak), id .. " speak")
        end
    end)

    it("keeps command and reason labels to at most 3 words (ACT-4)", function()
        for id, entry in pairs(ga) do
            if id:find("^cmd%.") or id:find("^reason%.") then
                assert.is_true(Taca.Util.wordCount(entry.label) <= 3, id .. ": " .. entry.label)
            end
        end
    end)

    it("is valid UTF-8 with no stray replacement characters", function()
        for id, entry in pairs(ga) do
            for _, text in ipairs({ entry.label, entry.speak }) do
                assert.is_nil(text:find("\239\191\189", 1, true), id)
                -- every byte is ASCII or part of a well-formed two- or three-byte sequence
                local rest = text:gsub("[\1-\127]", "")
                    :gsub("[\194-\223][\128-\191]", "")
                    :gsub("[\224-\239][\128-\191][\128-\191]", "")
                assert.equals("", rest, id)
            end
        end
    end)

    it("is not a copy of the English words", function()
        local same = 0
        local total = 0
        for id, entry in pairs(ga) do
            total = total + 1
            if entry.label == en[id].label then
                same = same + 1
            end
        end
        -- A few words are the same in both (numbers-only lines, the mod's name, "OK").
        assert.is_true(same < total * 0.05, same .. " of " .. total .. " labels are untranslated")
    end)

    it("switches and switches back without a reload", function()
        assert.is_true(Taca.Strings.setLanguage("ga"))
        assert.equals(ga["cmd.vehicle.stop"].label, Taca.Strings.label("cmd.vehicle.stop"))
        assert.is_true(Taca.Strings.setLanguage("en"))
        assert.equals("Stop", Taca.Strings.label("cmd.vehicle.stop"))
    end)
end)
