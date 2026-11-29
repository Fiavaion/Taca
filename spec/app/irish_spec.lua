-- CFG-5: the Irish option, through the whole App. Switching changes every Taca string without
-- a reload, and every screen still shows whole words.

local AppHelper = require("spec.app.app_helper")

describe("Irish (CFG-5)", function()
    local ctx, world

    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({
            settings = options.settings or { ["ui.language"] = "ga" },
            setup = function(w)
                world = w
                AppHelper.tractor(w, "t1")
                AppHelper.seeder(w, "t1")
                w:addVehicle({ id = "t2", name = "John Deere 6R", fuelPct = 5 })
                w:addJob({ jobId = 1, vehicleId = "t2", vehicleName = "John Deere 6R" })
                if options.setup ~= nil then
                    options.setup(w)
                end
            end,
        })
        ctx:frames(3)
    end

    local function label(id, args)
        return Taca.Strings.TABLES.ga[id].label:gsub("{(%w+)}", args or {})
    end

    -- Texts of the last frame that were cut short to fit.
    local function cut()
        local found = {}
        for _, text in ipairs(ctx:texts()) do
            if text:sub(-3) == "..." then
                found[#found + 1] = text
            end
        end
        return found
    end

    local function closeOverlay()
        if ctx:overlay() ~= nil then
            ctx:press("look")
        end
        ctx:frames(30)
    end

    after_each(function()
        assert.same({}, ctx:badLogLines())
        assert.same({}, ctx:rawTexts())
        Taca.Strings.setLanguage("en")
    end)

    it("starts in Irish when the settings file says so", function()
        farm()
        assert.equals("ga", Taca.Strings.language())
        closeOverlay()
        assert.is_true(ctx:hasText((label("mode.walk"))))
    end)

    it("switches while playing, and back, without a reload", function()
        farm({ settings = {} })
        closeOverlay()
        assert.is_true(ctx:hasText("Walk"))
        ctx.app.services.settings:set("ui.language", "ga")
        ctx:frame()
        assert.is_false(ctx:hasText("Walk"))
        assert.is_true(ctx:hasText((label("mode.walk"))))
        ctx.app.services.settings:set("ui.language", "en")
        ctx:frame()
        assert.is_true(ctx:hasText("Walk"))
    end)

    it("shows whole words on every screen at 100%", function()
        farm()
        closeOverlay()
        local shortened = {}
        local function note(screen)
            for _, text in ipairs(cut()) do
                shortened[#shortened + 1] = screen .. ": " .. text
            end
        end

        note("on foot")
        ctx:openWheel()
        note("wheel on foot")
        closeOverlay()
        ctx:press("board")
        assert.equals("board", ctx:overlay())
        assert.is_true(ctx:hasText((label("board.title"))))
        note("board")
        closeOverlay()
        ctx:run("fleet.picker")
        ctx:frame()
        assert.equals("picker", ctx:overlay())
        note("picker")
        closeOverlay()
        ctx:run("game.settings")
        ctx:frame()
        assert.equals("settings", ctx:overlay())
        note("settings")
        closeOverlay()
        ctx:run("game.actions")
        ctx:frame()
        assert.equals("actions", ctx:overlay())
        note("actions 1")
        ctx:click((label("ui.more")))
        note("actions 2")
        closeOverlay()

        world:enter("t1")
        ctx:frames(3)
        note("in a vehicle")
        ctx:openWheel()
        note("wheel ring 1")
        ctx:wheelPick("wheel.more")
        note("wheel ring 2")
        closeOverlay()
        assert.same({}, shortened)
    end)

    it("names a command's refusal in Irish", function()
        farm()
        closeOverlay()
        ctx:run("vehicle.lights")
        ctx:frame()
        assert.is_true(ctx:hasText((label("reason.wrong_context"))))
    end)

    it("sends Irish text to the companion, and the command list again", function()
        farm({ settings = { ["speech.enabled"] = true } })
        closeOverlay()
        world:companionStart("s1")
        for _ = 1, 5 do
            world:companionBeat()
            ctx:frames(10, 100)
        end
        world.bridge.lines = {}
        ctx.app.services.settings:set("ui.language", "ga")
        ctx:frames(5, 100)
        ctx:run("vehicle.lights")
        local decode = require("spec.support.json_decode")
        local commands, said
        for _, line in ipairs(world.bridge.lines) do
            local frame = decode(line)
            if frame.event == "commands" then
                commands = frame
            elseif frame.event == "say" then
                said = frame
            end
        end
        assert.equals("ga", commands.language)
        assert.equals(Taca.Strings.TABLES.ga["reason.wrong_context"].speak, said.speak)
    end)
end)
