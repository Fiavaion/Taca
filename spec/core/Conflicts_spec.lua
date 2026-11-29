local Load = require("spec.support.load")

describe("Conflicts", function()
    before_each(function()
        Load.core()
    end)

    local function mods(found)
        local out = {}
        for index = 1, #found do
            out[index] = found[index].mod
        end
        return out
    end

    it("lists the three known conflicts", function()
        local patterns = {}
        for _, known in ipairs(Taca.Conflicts.KNOWN) do
            patterns[#patterns + 1] = known.pattern
        end
        assert.same({ "mousesteering", "vehiclecontroladdon", "mousedriving" }, patterns)
    end)

    it("finds nothing among ordinary mods", function()
        assert.same({}, Taca.Conflicts.check({ "FS25_Taca", "FS25_ExtraFields", "FS25_Wheels" }))
        assert.same({}, Taca.Conflicts.check({}))
    end)

    it("finds each known mod and gives the matching text (CMP-1)", function()
        local found = Taca.Conflicts.check({
            "FS25_mouseSteering",
            "FS25_VehicleControlAddon",
            "FS25_MouseDriving",
        })
        assert.same(
            { "FS25_MouseDriving", "FS25_VehicleControlAddon", "FS25_mouseSteering" },
            mods(found)
        )
        assert.equals("conflict.mousedriving", found[1].stringId)
        assert.equals("conflict.vehiclecontroladdon", found[2].stringId)
        assert.equals("conflict.mousesteering", found[3].stringId)
    end)

    it("matches case-insensitively and by part of the name", function()
        local found =
            Taca.Conflicts.check({ "FS25_MOUSESTEERING_v2", "my_vehiclecontroladdon_fix" })
        assert.equals(2, #found)
    end)

    it("sorts by mod name whatever the load order", function()
        local found = Taca.Conflicts.check({
            "FS25_mouseSteering",
            "FS25_aMouseDriving",
            "FS25_VehicleControlAddon",
        })
        assert.same(
            { "FS25_VehicleControlAddon", "FS25_aMouseDriving", "FS25_mouseSteering" },
            mods(found)
        )
    end)

    it("never reports the mod itself", function()
        assert.same({}, Taca.Conflicts.check({ "FS25_Taca" }))
        assert.same({}, Taca.Conflicts.check({ "fs25_taca" }))
    end)

    it("reports a mod once even if it is listed twice or matches two patterns", function()
        assert.equals(1, #Taca.Conflicts.check({ "FS25_mouseSteering", "FS25_mouseSteering" }))
        local found = Taca.Conflicts.check({ "FS25_MouseSteeringMouseDriving" })
        assert.equals(1, #found)
        assert.equals("conflict.mousesteering", found[1].stringId)
    end)

    it("does not throw on odd input", function()
        assert.same({}, Taca.Conflicts.check(nil))
        assert.same({}, Taca.Conflicts.check("FS25_mouseSteering"))
        assert.same({}, Taca.Conflicts.check({ 5, true, {} }))
        assert.equals(1, #Taca.Conflicts.check({ 5, "FS25_mouseSteering" }))
    end)

    it("has plain-word text for the warning and each conflict", function()
        for _, id in ipairs({
            "conflict.title",
            "conflict.mousesteering",
            "conflict.vehiclecontroladdon",
            "conflict.mousedriving",
        }) do
            assert.is_true(Taca.Strings.has(id), id)
            assert.is_true(Taca.Util.wordCount(Taca.Strings.label(id)) <= 4, id)
        end
        for _, known in ipairs(Taca.Conflicts.KNOWN) do
            assert.is_true(Taca.Strings.has(known.stringId), known.stringId)
            assert.is_truthy(Taca.Strings.speak(known.stringId):find("turn it off", 1, true))
        end
    end)
end)
