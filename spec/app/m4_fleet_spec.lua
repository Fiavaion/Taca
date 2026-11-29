-- M4, fleet organisation: each `it` is named after a line of PRD §8 M4 (or the requirement it
-- checks). Tags and favourites are made in the picker with the main click only, saved with
-- the game, and read back by a brand-new app on the saved data.

local AppHelper = require("spec.app.app_helper")

describe("M4 acceptance", function()
    local ctx, world

    local function yard(w)
        AppHelper.tractor(w, "t1")
        AppHelper.seeder(w, "t1")
        w:addVehicle({ id = "t2", name = "Claas Axion" })
        w:addVehicle({ id = "t3", name = "Massey Ferguson 7S" })
        w:addVehicle({ id = "t4", name = "Zetor Forterra" })
    end

    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({
            settings = options.settings,
            save = options.save,
            setup = function(w)
                yard(w)
                if options.setup ~= nil then
                    options.setup(w)
                end
            end,
        })
        world = ctx.world
        ctx:frames(3)
        return ctx
    end

    local function reload(setup)
        ctx = AppHelper.reload(ctx, {
            setup = function(w)
                yard(w)
                if setup ~= nil then
                    setup(w)
                end
            end,
        })
        world = ctx.world
        ctx:frames(3)
        return ctx
    end

    -- The foot wheel's Vehicles slice, then the picker is open.
    local function openPicker()
        if ctx:overlay() ~= nil then
            ctx:frames(20)
            ctx:press("wheel")
        end
        ctx:frames(20)
        ctx:openWheel()
        ctx:wheelPick("fleet.picker")
        assert.equals("picker", ctx:overlay())
        ctx:frame()
    end

    -- A choice of the tag editor, turning its pages until the choice is on screen.
    local function choose(key)
        for _ = 1, 6 do
            local target = ctx:buttonByKey(key)
            if target ~= nil and target.action ~= nil then
                return ctx:clickTarget(target)
            end
            ctx:clickKey("more")
        end
        error("no choice " .. key)
    end

    local function tileOrder()
        local out = {}
        for _, target in ipairs(ctx:withPrefix("tile:")) do
            out[#out + 1] = target.key:sub(6)
        end
        return out
    end

    -- Tag t2 as "Red Harvester": a harvester icon, a blue square, in the harvest crew.
    local function tagT2()
        openPicker()
        ctx:clickKey("tag:t2")
        choose("icon:tag_harvester")
        choose("shape:square")
        choose("colour:blue")
        choose("first:3")
        choose("second:2")
        ctx:click("Done")
    end

    local function allOnScreen(targets)
        local width, height = ctx.ports.render.screen()
        for _, target in ipairs(targets) do
            local r = target.rect
            if
                r.x < -0.01
                or r.y < -0.01
                or r.x + r.w > width + 0.01
                or r.y + r.h > height + 0.01
            then
                return false, target.key
            end
        end
        return true
    end

    describe("tags", function()
        it("a vehicle is tagged and nicknamed using pick-lists only", function()
            farm()
            openPicker()
            ctx:clickKey("tag:t2")
            assert.is_true(ctx:hasText("Tag this vehicle"))
            assert.is_true(ctx:hasTextWith("Called: Claas Axion"))
            -- every control of the editor is a button reached with the main click
            for _, target in ipairs(ctx:targets()) do
                if target.action ~= nil then
                    assert.is_true(#target.text > 0, target.key)
                end
            end
            choose("icon:tag_harvester")
            choose("shape:square")
            choose("colour:blue")
            choose("first:3")
            choose("second:2")
            assert.is_true(ctx:hasTextWith("Called: Red Harvester"))
            ctx:click("Done")
            assert.is_true(ctx:hasText("Red Harvester"))
            assert.same({
                icon = "tag_harvester",
                shape = "square",
                colour = "blue",
                nickFirst = 3,
                nickSecond = 2,
            }, ctx.app.services.fleet:tag("t2"))
        end)

        it("a first word on its own does not make a nickname until the second arrives", function()
            farm()
            openPicker()
            ctx:clickKey("tag:t2")
            choose("first:3")
            assert.is_true(ctx:hasTextWith("Called: Claas Axion"))
            choose("second:2")
            assert.is_true(ctx:hasTextWith("Called: Red Harvester"))
        end)

        it("the nickname can be taken off with None, and the whole tag with Clear tag", function()
            farm()
            tagT2()
            ctx:clickKey("tag:t2")
            choose("second:0")
            assert.is_true(ctx:hasTextWith("Called: Claas Axion"))
            ctx:click("Clear tag")
            assert.is_nil(ctx.app.services.fleet:tag("t2"))
        end)

        it("the tag survives save and reload", function()
            farm()
            tagT2()
            world:gameSave()
            assert.equals(1, #world.save.fleet.tags)
            reload()
            assert.equals(
                "Red Harvester",
                ctx.app.services.fleet:displayName({ id = "t2", name = "Claas Axion" })
            )
            openPicker()
            assert.is_true(ctx:hasText("Red Harvester"))
            assert.is_false(ctx:hasText("Claas Axion"))
            ctx:clickKey("tag:t2")
            assert.is_true(ctx:hasTextWith("Called: Red Harvester"))
            assert.same({
                icon = "tag_harvester",
                shape = "square",
                colour = "blue",
                nickFirst = 3,
                nickSecond = 2,
            }, ctx.app.services.fleet:tag("t2"))
        end)

        it("every nickname word comes from the string table", function()
            farm()
            tagT2()
            assert.same({}, ctx:rawTexts())
        end)
    end)

    describe("favourites and crews", function()
        it("favourites lead the vehicle picker", function()
            farm()
            openPicker()
            assert.same({ "t2", "t1", "t3", "t4" }, tileOrder())
            ctx:clickKey("fav:t4")
            assert.same({ "t4", "t2", "t1", "t3" }, tileOrder())
            ctx:clickKey("fav:t3")
            assert.same({ "t3", "t4", "t2", "t1" }, tileOrder())
            ctx:clickKey("fav:t4")
            assert.same({ "t3", "t2", "t1", "t4" }, tileOrder())
        end)

        it("favourites lead the switch-vehicle cycle", function()
            farm()
            openPicker()
            ctx:clickKey("fav:t3")
            ctx:click("Close")
            ctx:frames(20)
            ctx:openWheel()
            ctx:wheelPick("fleet.next")
            assert.equals("t3", world.current)
        end)

        it("a favourite shows its mark and is not just a colour", function()
            farm()
            openPicker()
            ctx:clickKey("fav:t2")
            assert.is_true(ctx:iconInside("mark_selected", ctx:buttonByKey("fav:t2").rect))
            assert.is_false(ctx:iconInside("mark_selected", ctx:buttonByKey("fav:t1").rect))
        end)

        it("a crew's vehicles show together, after the favourites", function()
            farm()
            openPicker()
            for _, id in ipairs({ "t3", "t1" }) do
                ctx:clickKey("tag:" .. id)
                choose("crew:1")
                ctx:click("Done")
            end
            ctx:clickKey("fav:t4")
            -- t4 favourite; then the harvest crew (t1 and t3, by name); then the rest (t2)
            assert.same({ "t4", "t1", "t3", "t2" }, tileOrder())
            assert.is_true(ctx:hasText("Harvest crew"))
        end)

        it("Next in crew goes to the next vehicle of the crew", function()
            farm()
            openPicker()
            for _, id in ipairs({ "t3", "t1" }) do
                ctx:clickKey("tag:" .. id)
                choose("crew:1")
                ctx:click("Done")
            end
            ctx:clickKey("tile:t1")
            assert.equals("t1", world.current)
            ctx:frames(20)
            ctx:run("fleet.picker")
            ctx:frame()
            ctx:click("Next in crew")
            assert.equals("t3", world.current)
            assert.is_nil(ctx:overlay())
        end)

        it("favourites and crews survive save and reload", function()
            farm()
            openPicker()
            ctx:clickKey("fav:t4")
            ctx:clickKey("tag:t1")
            choose("crew:2")
            ctx:click("Done")
            world:gameSave()
            reload()
            openPicker()
            assert.same({ "t4", "t1", "t2", "t3" }, tileOrder())
            assert.is_true(ctx:hasText("Seeding crew"))
        end)

        it("the picker pages with More when there are more than six vehicles", function()
            farm({
                setup = function(w)
                    for index = 5, 9 do
                        w:addVehicle({ id = "t" .. index, name = "Extra " .. index })
                    end
                end,
            })
            openPicker()
            assert.equals(6, #tileOrder())
            ctx:click("More")
            assert.equals(3, #tileOrder())
            ctx:click("More")
            assert.equals(6, #tileOrder())
        end)

        it("a tile puts the player in that vehicle and closes the picker", function()
            farm()
            openPicker()
            ctx:clickKey("tile:t3")
            assert.equals("t3", world.current)
            assert.is_nil(ctx:overlay())
        end)

        it("the picker shows fuel, a working worker and where the player is", function()
            farm({
                setup = function(w)
                    w.vehicles.t1.fuelPct = 42
                end,
            })
            world:addJob({ jobId = 1, vehicleId = "t2", vehicleName = "Claas Axion" })
            ctx:frames(3)
            world:enter("t3")
            ctx:frames(3)
            ctx:run("fleet.picker")
            ctx:frame()
            assert.is_true(ctx:hasText("Fuel 42%"))
            assert.is_true(ctx:hasText("Worker driving"))
            assert.is_true(ctx:hasText("You are here"))
        end)
    end)

    describe("the resume card", function()
        local function play()
            farm()
            openPicker()
            ctx:clickKey("tile:t1")
            ctx:frames(30)
            ctx:openWheel()
            ctx:wheelPick("work.start")
            ctx:runUntil(function()
                return not ctx.app.services.sequencer:isRunning()
            end, 10000)
            ctx:frames(30)
            ctx:openWheel()
            ctx:wheelPick("work.stop")
            ctx:runUntil(function()
                return not ctx.app.services.sequencer:isRunning()
            end, 10000)
            ctx:frames(30)
            world:leave()
            ctx:frames(5)
            tagT2()
            ctx:frames(20)
            ctx:clickKey("tile:t2")
            ctx:frames(30)
        end

        it("after reload names the last vehicle and the last three activities correctly", function()
            play()
            world:gameSave()
            reload()
            ctx:frames(5)
            assert.equals("resume", ctx:overlay())
            assert.is_true(ctx:hasText("Welcome back"))
            assert.is_true(ctx:hasText("Last drove Red Harvester"))
            -- newest first, three of them
            assert.is_true(ctx:hasText("Drove Red Harvester"))
            assert.is_true(ctx:hasText("Stopped work in Fendt 942"))
            assert.is_true(ctx:hasText("Started work in Fendt 942"))
            local drove = 0
            for _, text in ipairs(ctx:texts()) do
                if text:find("^Drove ") then
                    drove = drove + 1
                end
            end
            assert.equals(1, drove, "the first entry of t1 is not one of the last three")
            assert.is_false(ctx:hasText("Drove Fendt 942"))
        end)

        it("Take me there goes to the last vehicle and closes the card", function()
            play()
            world:gameSave()
            reload()
            ctx:frames(5)
            ctx:click("Take me there")
            assert.equals("t2", world.current)
            assert.is_nil(ctx:overlay())
            assert.is_false(world.cursor)
        end)

        it("appears once after load, not again", function()
            play()
            world:gameSave()
            reload()
            ctx:frames(5)
            assert.equals("resume", ctx:overlay())
            ctx:click("Close")
            assert.is_nil(ctx:overlay())
            ctx:frames(2000)
            assert.is_nil(ctx:overlay())
        end)

        it("is not shown on a brand-new game with nothing to say", function()
            farm()
            ctx:frames(200)
            assert.is_nil(ctx:overlay())
        end)

        it("is not shown when the player has already opened something else first", function()
            play()
            world:gameSave()
            reload()
            ctx:frames(5)
            ctx:press("board")
            assert.equals("board", ctx:overlay())
            ctx:frames(2000)
            assert.equals("board", ctx:overlay())
        end)
    end)

    describe("mouse mode and the save (CTL-9)", function()
        it("the mouse mode comes back with the save", function()
            farm()
            world:enter("t1")
            ctx:frames(3)
            ctx:press("look")
            assert.equals("look", ctx.app.services.modes:mode())
            world:gameSave()
            reload()
            world:enter("t1")
            ctx:frame()
            assert.equals("look", ctx.app.services.modes:mode())
            assert.is_true(ctx:hasText("Look"))
        end)

        it("Tool mode is saved as Drive", function()
            farm({
                setup = function(w)
                    w.vehicles.t1.hasToolAxes = true
                end,
            })
            world:enter("t1")
            ctx:frames(3)
            ctx:press("tool")
            world:gameSave()
            reload(function(w)
                w.vehicles.t1.hasToolAxes = true
            end)
            world:enter("t1")
            ctx:frame()
            assert.equals("drive", ctx.app.services.modes:mode())
        end)
    end)

    describe("settings view", function()
        local function openSettings()
            assert.matches("ok", ctx:run("game.settings"))
            ctx:frame()
            assert.equals("settings", ctx:overlay())
        end

        it("UI scale steps up to 160% from the settings view and is stored", function()
            farm()
            openSettings()
            ctx:clickKey("tab:display")
            for _ = 1, 6 do
                ctx:clickKey("more:ui.scalePct")
            end
            assert.equals(160, world.settings["ui.scalePct"])
            assert.is_true(ctx:hasText("160"))
            -- at the end of its range the button is dim and does nothing
            assert.is_nil(ctx:buttonByKey("more:ui.scalePct").action)
            assert.equals(160, world.settings["ui.scalePct"])
        end)

        it("UI scale 160% keeps every control on screen at 1080p, in every view", function()
            farm({
                settings = { ["ui.scalePct"] = 160 },
                setup = function(w)
                    w.fields = { { id = 1, name = "1" } }
                    w.fieldScans[1] = { id = 1, name = "1", stage = "ready", crop = "Wheat" }
                    for index = 5, 9 do
                        w:addVehicle({ id = "t" .. index, name = "Extra " .. index })
                    end
                end,
            })
            world:addJob({ jobId = 1, vehicleId = "t1", vehicleName = "Fendt 942 Vario" })
            world:addJob({ jobId = 2, vehicleId = "t2", vehicleName = "Claas Axion" })
            ctx:frames(5)
            world:stopJob(2, "out_of_fill")
            ctx:frames(50)
            for _, id in ipairs({ "game.board", "fleet.picker", "game.settings" }) do
                ctx:frames(20)
                if ctx:overlay() ~= nil then
                    ctx:run("overlay.close")
                    ctx:frames(20)
                end
                assert.matches("ok", ctx:run(id))
                ctx:frames(40)
                local ok, key = allOnScreen(ctx:targets())
                assert.is_true(ok, id .. " " .. tostring(key))
                local width, height = ctx.ports.render.screen()
                for _, op in ipairs(world.draw) do
                    if op.op == "rect" or op.op == "frame" then
                        assert.is_true(op.x >= -0.01 and op.y >= -0.01, id)
                        assert.is_true(
                            op.x + op.w <= width + 0.01 and op.y + op.h <= height + 0.01,
                            id
                        )
                    end
                end
            end
            -- the tag editor too
            ctx:run("overlay.close")
            ctx:frames(20)
            ctx:run("fleet.picker")
            ctx:frame()
            choose("tag:t1")
            local ok, key = allOnScreen(ctx:targets())
            assert.is_true(ok, tostring(key))
        end)

        it("the Action Wheel and the HUD stay on screen at 160%", function()
            farm({ settings = { ["ui.scalePct"] = 160 } })
            world:enter("t1")
            ctx:frames(3)
            ctx:openWheel()
            local width, height = ctx.ports.render.screen()
            for _, slice in ipairs(ctx:view().sliceList) do
                local tile = ctx:wheelTile(slice.id)
                assert.is_true(tile.x >= 0 and tile.y >= 0, slice.id)
                assert.is_true(tile.x + tile.w <= width and tile.y + tile.h <= height, slice.id)
            end
        end)

        it("Restore defaults asks once, and Yes puts every setting back", function()
            farm({
                settings = {
                    ["steer.sensitivity"] = 6,
                    ["ui.scalePct"] = 150,
                    ["board.pause"] = true,
                    ["look.slowPct"] = 25,
                },
            })
            openSettings()
            ctx:click("Restore defaults")
            assert.is_true(ctx:hasText("Reset all settings?"))
            -- nothing changed until the answer
            assert.equals(6, ctx.app.services.settings:get("steer.sensitivity"))
            ctx:click("Yes")
            assert.same(Taca.SettingsSchema.defaults(), ctx.app.services.settings:all())
            assert.same(Taca.SettingsSchema.defaults(), world.settings)
            assert.is_false(ctx:hasText("Reset all settings?"))
        end)

        it("No leaves the settings alone", function()
            farm({ settings = { ["steer.sensitivity"] = 6 } })
            openSettings()
            ctx:click("Restore defaults")
            ctx:click("No")
            assert.equals(6, ctx.app.services.settings:get("steer.sensitivity"))
            assert.is_false(ctx:hasText("Reset all settings?"))
        end)

        it("restored defaults take effect on the next frame, with no restart", function()
            farm({
                settings = { ["steer.sensitivity"] = 6 },
                setup = function(w)
                    w:enter("t1")
                end,
            })
            openSettings()
            ctx:click("Restore defaults")
            ctx:click("Yes")
            ctx:click("Close")
            ctx:move(0.05, 0)
            assert.near(0.1, world:lastCall("vehicle.setSteer")[2], 1e-9)
        end)
    end)

    describe("Send worker (BRD-10)", function()
        it("stays disabled unless the port supports it", function()
            farm()
            local answer = ctx:run("worker.send vehicleId=t1 fieldId=3")
            assert.equals("worker.send: not_supported (Cannot do that)", answer)
            assert.equals(0, #ctx.ports.ai.activeJobs())
        end)

        it("starts the job, which appears in Working now, when the port supports it", function()
            farm({
                setup = function(w)
                    w.supports.sendWorker = true
                    w.fields = { { id = 3, name = "3" } }
                    w.fieldScans[3] = { id = 3, name = "3", stage = "ready", crop = "Wheat" }
                end,
            })
            assert.equals("worker.send: ok", ctx:run("worker.send vehicleId=t1 fieldId=3"))
            ctx:frames(80)
            ctx:press("board")
            assert.same(
                { "p:jobs:job:1" },
                (function()
                    local out = {}
                    for _, target in ipairs(ctx:withPrefix("p:jobs:")) do
                        out[#out + 1] = target.key
                    end
                    return out
                end)()
            )
            assert.is_true(ctx:hasText("Fendt 942: field 3"))
        end)

        it("needs a vehicle and a field", function()
            farm({
                setup = function(w)
                    w.supports.sendWorker = true
                end,
            })
            assert.matches("not_found", ctx:run("worker.send fieldId=3"))
            ctx:frames(20)
            assert.matches("no_field", ctx:run("worker.send vehicleId=t1"))
        end)
    end)

    describe("a clashing mod (CMP-1)", function()
        it("raises one warning toast and one log line", function()
            farm({
                setup = function(w)
                    w.mods = { "FS25_Taca", "FS25_VehicleControlAddon" }
                end,
            })
            ctx:frames(3)
            local lines = 0
            for _, line in ipairs(ctx.log) do
                if line:find("conflicting mod loaded", 1, true) then
                    lines = lines + 1
                end
            end
            assert.equals(1, lines)
            assert.equals(1, #ctx.app.toastView:rects())
            assert.is_true(ctx:hasText("Turn off VCA mod"))
        end)
    end)
end)
