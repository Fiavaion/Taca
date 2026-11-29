local Load = require("spec.support.load")

describe("ResumeModel", function()
    local function activity(stringId, kind, vehicle)
        return {
            kind = kind or "enter",
            stringId = stringId,
            args = { vehicle = vehicle or "Fendt" },
            vehicleId = "v1",
        }
    end

    local function item(key)
        return { key = key, icon = "fuel", stringId = "attn." .. key, args = { vehicle = "Fendt" } }
    end

    before_each(function()
        Load.core()
    end)

    it("returns nil when there is nothing to show", function()
        assert.is_nil(Taca.ResumeModel.build({ activities = {}, attention = {} }))
        assert.is_nil(Taca.ResumeModel.build({}))
        assert.is_nil(Taca.ResumeModel.build(nil))
        assert.is_nil(Taca.ResumeModel.build("x"))
    end)

    it("names the last vehicle and the last three activities, newest first (M4)", function()
        local log = Taca.ActivityLog.new()
        log:add({
            kind = "enter",
            stringId = "act.entered",
            args = { vehicle = "Fendt 942" },
            vehicleId = "v1",
        }, 1, 10)
        log:add({
            kind = "work",
            stringId = "act.work.start",
            args = { vehicle = "Fendt 942" },
            vehicleId = "v1",
        }, 1, 20)
        log:add({
            kind = "attach",
            stringId = "act.attach",
            args = { vehicle = "Fendt 942" },
            vehicleId = "v1",
        }, 1, 30)
        log:add({ kind = "save", stringId = "act.saved" }, 1, 40)
        local card = { id = "v1", name = "Fendt 942", icon = "tag_harvester" }
        local model = Taca.ResumeModel.build({
            lastVehicle = card,
            lastVehicleName = "Fendt 942",
            activities = log:last(3),
            attention = {},
        })
        assert.equals("resume.title", model.titleId)
        assert.equals(4, #model.lines)
        assert.same({
            icon = "tag_harvester",
            stringId = "resume.vehicle",
            args = { vehicle = "Fendt 942" },
        }, model.lines[1])
        assert.equals("act.saved", model.lines[2].stringId)
        assert.equals("act.attach", model.lines[3].stringId)
        assert.equals("act.work.start", model.lines[4].stringId)
        assert.equals(
            "Last drove Fendt 942",
            Taca.Strings.label("resume.vehicle", model.lines[1].args)
        )
        assert.equals(
            "Started work in Fendt 942",
            Taca.Strings.label(model.lines[4].stringId, model.lines[4].args)
        )
    end)

    it("offers 'Take me there' for a vehicle that still exists", function()
        local model = Taca.ResumeModel.build({ lastVehicle = { id = "v1", name = "Fendt" } })
        assert.same(
            { stringId = "resume.go", command = "fleet.enter", args = { id = "v1" } },
            model.primary
        )
        assert.same({ stringId = "ui.close", command = "overlay.close" }, model.secondary)
    end)

    it("uses the card's name when no display name is given", function()
        local model = Taca.ResumeModel.build({ lastVehicle = { id = "v1", name = "Claas Lexion" } })
        assert.equals("Claas Lexion", model.lines[1].args.vehicle)
        assert.equals("tag_tractor", model.lines[1].icon)
    end)

    it("prefers the display name over the card's name", function()
        local model = Taca.ResumeModel.build({
            lastVehicle = { id = "v1", name = "Fendt 942 Vario" },
            lastVehicleName = "Big Tractor",
        })
        assert.equals("Big Tractor", model.lines[1].args.vehicle)
    end)

    it("names a vehicle that is gone but offers no button", function()
        local model = Taca.ResumeModel.build({
            lastVehicleName = "Old Truck",
            activities = { activity("act.entered") },
        })
        assert.equals("resume.vehicle", model.lines[1].stringId)
        assert.equals("Old Truck", model.lines[1].args.vehicle)
        assert.is_nil(model.primary)
    end)

    it("says there is no vehicle yet when only activities or attention exist", function()
        local model = Taca.ResumeModel.build({ activities = { activity("act.saved", "save") } })
        assert.equals("resume.novehicle", model.lines[1].stringId)
        assert.is_nil(model.primary)
        model = Taca.ResumeModel.build({ attention = { item("a") } })
        assert.equals("resume.novehicle", model.lines[1].stringId)
        assert.equals("attn.a", model.lines[2].stringId)
    end)

    it("shows no button for a card without an id", function()
        local model = Taca.ResumeModel.build({ lastVehicle = { name = "Fendt" } })
        assert.is_nil(model.primary)
        assert.equals("Fendt", model.lines[1].args.vehicle)
    end)

    it("limits activities to three and attention to three, seven lines in all", function()
        local activities, attention = {}, {}
        for index = 1, 6 do
            activities[index] = activity("act." .. index)
            attention[index] = item("k" .. index)
        end
        local model = Taca.ResumeModel.build({
            lastVehicle = { id = "v1", name = "Fendt" },
            activities = activities,
            attention = attention,
        })
        assert.equals(7, #model.lines)
        assert.equals("act.1", model.lines[2].stringId)
        assert.equals("act.3", model.lines[4].stringId)
        assert.equals("attn.k1", model.lines[5].stringId)
        assert.equals("attn.k3", model.lines[7].stringId)
    end)

    it("keeps attention items in the order given", function()
        local model = Taca.ResumeModel.build({
            lastVehicle = { id = "v1", name = "Fendt" },
            attention = { item("z"), item("a") },
        })
        assert.equals("attn.z", model.lines[2].stringId)
        assert.equals("attn.a", model.lines[3].stringId)
    end)

    it("gives every line an icon, a string id and arguments", function()
        local model = Taca.ResumeModel.build({
            lastVehicle = { id = "v1", name = "Fendt" },
            activities = { activity("act.entered", "enter"), { kind = "odd", stringId = "act.x" } },
            attention = { { stringId = "attn.plain" } },
        })
        for _, line in ipairs(model.lines) do
            assert.is_string(line.icon)
            assert.is_string(line.stringId)
            assert.is_table(line.args)
        end
        assert.equals("info", model.lines[3].icon)
        assert.equals("attention", model.lines[4].icon)
        assert.equals("fuel", Taca.ResumeModel.build({ attention = { item("a") } }).lines[2].icon)
    end)

    it("ignores inputs of the wrong type", function()
        local model = Taca.ResumeModel.build({
            lastVehicle = "x",
            lastVehicleName = 4,
            activities = "x",
            attention = { item("a") },
        })
        assert.equals("resume.novehicle", model.lines[1].stringId)
        assert.equals(2, #model.lines)
    end)

    it("uses strings that exist", function()
        for _, id in ipairs({ "resume.title", "resume.vehicle", "resume.novehicle", "resume.go" }) do
            assert.is_true(Taca.Strings.has(id), id)
        end
    end)
end)
