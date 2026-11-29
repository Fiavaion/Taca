local Helper = require("spec.ui.views_helper")

describe("VehiclePicker", function()
    local ctx, world, services, fleet

    local function label(id, args)
        return Taca.Strings.label(id, args)
    end

    local NAMES = {
        v1 = "Fendt 942 Vario",
        v2 = "John Deere 6R",
        v3 = "Claas Lexion",
        v4 = "Krone Baler",
        v5 = "Kuhn Seeder",
        v6 = "Horsch Tiger",
        v7 = "Amazone Sprayer",
        v8 = "Volvo Loader",
    }

    -- With no tags the picker sorts by name: v7, v3, v1, v6, v2, v4 | v5, v8.
    local function addFleet()
        for index = 1, 8 do
            local id = "v" .. index
            Helper.vehicle(world, id, NAMES[id], { fuelPct = 90 - index * 10 })
        end
        world:enter("v1")
    end

    local function tileIds()
        local ids = {}
        for _, target in ipairs(ctx:withPrefix("tile:")) do
            ids[#ids + 1] = target.key:sub(6)
        end
        return ids
    end

    local function tag(id)
        return ctx:byKey("tag:" .. id)
    end

    before_each(function()
        ctx = Helper.new()
        world, services = ctx.world, ctx.services
        fleet = services.fleet
        addFleet()
    end)

    after_each(function()
        assert.same({}, ctx.log)
    end)

    describe("grid (FLT-4)", function()
        it("shows six large tiles with name, fuel, worker state and where you are", function()
            world.vehicles.v2.workerActive = true
            ctx:open("picker")
            assert.same({ "v7", "v3", "v1", "v6", "v2", "v4" }, tileIds())
            assert.is_true(ctx:hasText("Fendt 942"))
            assert.is_true(ctx:hasText(label("picker.fuel", { pct = 80 })))
            assert.equals(1, #ctx:withPrefix("tile:v1"))
            assert.is_true(ctx:hasText(label("picker.working")))
            assert.is_true(ctx:hasText(label("picker.here")))
            local here = 0
            for _, text in ipairs(ctx:texts()) do
                if text == label("picker.here") then
                    here = here + 1
                end
            end
            assert.equals(1, here)
        end)

        it("shows the badge, shape and colour, of a tagged vehicle", function()
            fleet:setTag("v1", { shape = "diamond", colour = "purple", icon = "tag_loader" })
            ctx:open("picker")
            local tile = ctx:byKey("tile:v1")
            assert.is_true(ctx:iconIn("tag_loader", { x = 0, y = 0, w = 1920, h = 1080 }))
            local found = false
            for _, op in ipairs(world.draw) do
                if op.op == "icon" and op.icon == "badge_diamond" then
                    found = true
                    assert.same(Taca.Theme.BADGE_COLOURS.purple, op.colour)
                    assert.is_true(op.y >= tile.rect.y and op.y < tile.rect.y + tile.rect.h)
                end
            end
            assert.is_true(found)
        end)

        it("puts favourites first (FLT-2)", function()
            fleet:setFavourite("v8", true)
            fleet:setFavourite("v5", true)
            ctx:open("picker")
            assert.same({ "v5", "v8", "v7", "v3", "v1", "v6" }, tileIds())
        end)

        it("keeps a crew's vehicles next to each other (FLT-3)", function()
            local crew = fleet:createCrew(1)
            fleet:addToCrew(crew, "v8")
            fleet:addToCrew(crew, "v2")
            ctx:open("picker")
            assert.same({ "v2", "v8", "v7", "v3", "v1", "v6" }, tileIds())
            assert.is_true(ctx:hasText(label("crew.name.1")))
        end)

        it("pages with More and wraps back to the first page", function()
            ctx:open("picker")
            assert.is_true(ctx:hasText(label("ui.page", { page = 1, count = 2 })))
            ctx:click(ctx:byKey("more"))
            assert.same({ "v5", "v8" }, tileIds())
            assert.is_true(ctx:hasText(label("ui.page", { page = 2, count = 2 })))
            ctx:click(ctx:byKey("more"))
            assert.equals(6, #tileIds())
        end)

        it("has no More button when everything fits", function()
            world.vehicles.v8 = nil
            world.vehicles.v5 = nil
            world.order = { "v1", "v2", "v3", "v4", "v6", "v7" }
            ctx:open("picker")
            assert.is_nil(ctx:byKey("more"))
        end)

        it("says so when there are no vehicles", function()
            world.vehicles = {}
            world.order = {}
            world.current = nil
            ctx:open("picker")
            assert.is_true(ctx:hasText(label("picker.empty")))
            assert.same({}, tileIds())
        end)
    end)

    describe("buttons", function()
        it("closes the picker, then goes to the vehicle (FLT-2)", function()
            ctx:open("picker")
            ctx:click(ctx:byKey("tile:v3"))
            assert.equals(1, #ctx.calls)
            assert.equals("fleet.enter", ctx.calls[1].id)
            assert.same({ id = "v3" }, ctx.calls[1].args)
            assert.equals("board", ctx.calls[1].source)
            assert.is_nil(ctx.calls[1].overlay)
            assert.is_nil(ctx:current())
        end)

        it("toggles a favourite and shows the selected mark while it is on", function()
            ctx:open("picker")
            local button = ctx:byKey("fav:v3")
            assert.equals(label("fleet.favourite"), button.text)
            assert.is_false(ctx:iconIn(Taca.Theme.STATE_MARKS.selected, button.rect))
            ctx:click(button)
            assert.is_true(fleet:isFavourite("v3"))
            assert.is_true(ctx:iconIn(Taca.Theme.STATE_MARKS.selected, ctx:byKey("fav:v3").rect))
            assert.equals("v3", tileIds()[1])
            ctx:click(ctx:byKey("fav:v3"))
            assert.is_false(fleet:isFavourite("v3"))
            assert.is_false(ctx:iconIn(Taca.Theme.STATE_MARKS.selected, ctx:byKey("fav:v3").rect))
        end)

        it("opens the tag editor for the chosen vehicle, and Done comes back", function()
            ctx:open("picker")
            ctx:click(tag("v6"))
            assert.equals("picker", ctx:current())
            assert.same({}, tileIds())
            assert.is_true(ctx:hasText(label("tag.preview", { name = "Horsch Tiger" })))
            assert.is_not_nil(ctx:button(label("tag.clear")))
            ctx:click(ctx:button(label("ui.done")))
            assert.equals(6, #tileIds())
            assert.equals("picker", ctx:current())
        end)

        it("opens straight into the editor when asked to edit a vehicle", function()
            ctx:open("picker", { edit = "v2" })
            assert.same({}, tileIds())
            assert.is_true(ctx:hasText(label("tag.preview", { name = "John Deere" })))
        end)

        it("closes with the Close button, also while editing", function()
            ctx:open("picker", { edit = "v2" })
            ctx:click(ctx:button(label("ui.close")))
            assert.equals("overlay.close", ctx.calls[1].id)
            assert.is_nil(ctx:current())
        end)

        it("goes to the next vehicle in the crew, closing first (FLT-3)", function()
            local crew = fleet:createCrew(2)
            fleet:addToCrew(crew, "v1")
            fleet:addToCrew(crew, "v5")
            ctx:open("picker")
            ctx:click(ctx:byKey("crew"))
            assert.equals("fleet.enter", ctx.calls[1].id)
            assert.same({ id = "v5" }, ctx.calls[1].args)
            assert.is_nil(ctx.calls[1].overlay)
            assert.is_nil(ctx:current())
        end)

        it("hides Next in crew when the current vehicle has no crew mate", function()
            ctx:open("picker")
            assert.is_nil(ctx:byKey("crew"))
            local crew = fleet:createCrew(2)
            fleet:addToCrew(crew, "v1")
            ctx:draw()
            assert.is_nil(ctx:byKey("crew"))
        end)

        it("draws the hover outline on the tile under the pointer", function()
            ctx:open("picker")
            local tile = ctx:byKey("tile:v7")
            assert.is_false(ctx:frameAround(tile.rect))
            ctx:hover(tile)
            assert.is_true(ctx:frameAround(tile.rect))
        end)
    end)

    describe("tagging by pick-lists only (M4)", function()
        local function click(key)
            local target = ctx:byKey(key)
            assert(target, "no button " .. key)
            ctx:click(target)
        end

        it("tags and nicknames a vehicle, and the tag survives save and reload", function()
            ctx:open("picker")
            click("tag:v4")
            click("icon:tag_baler")
            click("shape:diamond")
            click("colour:orange")
            click("first:3")
            click("more")
            click("second:10")
            click("crew:5")
            assert.is_true(ctx:hasText(label("tag.preview", { name = "Red Baler" })))
            click("done")

            assert.same({
                icon = "tag_baler",
                shape = "diamond",
                colour = "orange",
                nickFirst = 3,
                nickSecond = 10,
            }, fleet:tag("v4"))
            assert.is_true(ctx:hasText("Red Baler"))
            assert.equals(5, fleet:crewOf("v4").nameIndex)

            local reloaded = Taca.FleetModel.new()
            reloaded:restore(fleet:serialize())
            assert.same(fleet:tag("v4"), reloaded:tag("v4"))
            assert.same(fleet:crewOf("v4"), reloaded:crewOf("v4"))
            services.fleet = reloaded
            ctx:draw()
            assert.is_true(ctx:hasText("Red Baler"))
            assert.is_not_nil(ctx:byKey("tile:v4"))
        end)

        it("only ever asks for choices: every editor target is a pick or a page button", function()
            ctx:open("picker", { edit = "v4" })
            for _, target in ipairs(ctx:actionable()) do
                local ok = target.key:find("^icon:")
                    or target.key:find("^shape:")
                    or target.key:find("^colour:")
                    or target.key:find("^first:")
                    or target.key:find("^second:")
                    or target.key:find("^crew:")
                    or target.key == "clear"
                    or target.key == "done"
                    or target.key == "more"
                    or target.key == "close"
                assert.is_truthy(ok, target.key)
            end
        end)
    end)

    describe("accessibility", function()
        it("makes every button at least 96 px tall at 100%", function()
            fleet:setFavourite("v1", true)
            local crew = fleet:createCrew(1)
            fleet:addToCrew(crew, "v1")
            fleet:addToCrew(crew, "v2")
            ctx:open("picker")
            assert.is_true(#ctx:actionable() > 10)
            assert.same({}, ctx:shorterThan(96))
        end)

        it("keeps the grid on a 1920x1080 screen at 160% (CFG-3)", function()
            local crew = fleet:createCrew(1)
            fleet:addToCrew(crew, "v1")
            fleet:addToCrew(crew, "v2")
            world.vehicles.v2.workerActive = true
            ctx.settings.values["ui.scalePct"] = 160
            ctx:open("picker")
            assert.same({}, ctx:offScreen())
            assert.same({}, ctx:targetsOffScreen())
            assert.same({}, ctx:shorterThan(96))
            assert.is_not_nil(ctx:byKey("crew"))
            assert.is_not_nil(ctx:byKey("more"))
        end)

        it("keeps the tag editor on screen at 160%, on every page", function()
            ctx.settings.values["ui.scalePct"] = 160
            ctx:open("picker", { edit = "v1" })
            for _ = 1, 2 do
                assert.same({}, ctx:offScreen())
                assert.same({}, ctx:targetsOffScreen())
                assert.same({}, ctx:shorterThan(96))
                ctx:click(ctx:byKey("more"))
            end
        end)

        it("draws only words from the string table", function()
            fleet:setTag("v1", { icon = "tag_star", shape = "star", colour = "pink" })
            ctx:open("picker")
            assert.same({}, ctx:rawTexts())
            ctx:click(tag("v1"))
            assert.same({}, ctx:rawTexts())
        end)

        it("describes what is under the pointer for Read this", function()
            ctx:open("picker")
            assert.equals("fleet.favourite", ctx:describe(ctx:byKey("fav:v3")).stringId)
            assert.equals("fleet.tag.title", ctx:describe(ctx:byKey("tag:v3")).stringId)
            assert.equals("cmd.fleet.enter", ctx:describe(ctx:byKey("tile:v3")).stringId)
            assert.equals("ui.close", ctx:describe(ctx:byKey("close")).stringId)
            ctx:click(tag("v3"))
            assert.equals("tag.clear", ctx:describe(ctx:byKey("clear")).stringId)
            assert.equals("ui.done", ctx:describe(ctx:byKey("done")).stringId)
            assert.equals("tag.shape", ctx:describe(ctx:byKey("row:shape")).stringId)
        end)
    end)

    describe("UI scale (CFG-3)", function()
        -- tiles per page and the grid they make: columns, rows
        local GRID = {
            [100] = { 6, 3, 2 },
            [110] = { 4, 2, 2 },
            [130] = { 2, 2, 1 },
            [160] = { 2, 2, 1 },
        }

        local function addMore()
            for index = 9, 14 do
                Helper.vehicle(world, "v" .. index, "Vehicle Number " .. index)
            end
        end

        local function distinct(values)
            local seen, count = {}, 0
            for _, value in ipairs(values) do
                local key = string.format("%.1f", value)
                if not seen[key] then
                    seen[key] = true
                    count = count + 1
                end
            end
            return count
        end

        for _, pct in ipairs({ 100, 110, 130, 160 }) do
            local perPage, columns, rows = GRID[pct][1], GRID[pct][2], GRID[pct][3]

            it("draws a " .. columns .. " by " .. rows .. " grid at " .. pct .. "%", function()
                addMore()
                ctx.settings.values["ui.scalePct"] = pct
                ctx:open("picker")
                local tiles = ctx:withPrefix("tile:")
                assert.equals(perPage, #tiles)
                local xs, ys = {}, {}
                for _, tile in ipairs(tiles) do
                    xs[#xs + 1] = tile.rect.x
                    ys[#ys + 1] = tile.rect.y
                end
                assert.equals(columns, distinct(xs))
                assert.equals(rows, distinct(ys))
            end)

            it("draws everything on screen and large enough at " .. pct .. "%", function()
                addMore()
                fleet:setFavourite("v1", true)
                local crew = fleet:createCrew(1)
                fleet:addToCrew(crew, "v1")
                fleet:addToCrew(crew, "v2")
                world.vehicles.v2.workerActive = true
                ctx:open("picker")
                local base = ctx:textSizes()
                ctx.settings.values["ui.scalePct"] = pct
                ctx:draw()
                assert.same({}, ctx:offScreen())
                assert.same({}, ctx:targetsOffScreen())
                assert.same({}, ctx:shorterThan(96 * pct / 100 - 0.001))
                assert.same({}, ctx:belowScale(base, pct / 100))
                assert.same({}, ctx:shortened())
                assert.is_not_nil(ctx:byKey("crew"))
                assert.is_not_nil(ctx:byKey("more"))
                local close = ctx:byKey("close").rect
                assert.is_true(close.x + close.w > 1920 - 60)
                assert.is_true(close.h >= 96 * pct / 100 - 0.001)
            end)

            it("reaches all 14 vehicles exactly once with More at " .. pct .. "%", function()
                addMore()
                ctx.settings.values["ui.scalePct"] = pct
                ctx:open("picker")
                local pageCount = math.ceil(14 / perPage)
                local seen = {}
                for page = 1, pageCount do
                    assert.is_true(
                        ctx:hasText(label("ui.page", { page = page, count = pageCount }))
                    )
                    for _, id in ipairs(tileIds()) do
                        seen[#seen + 1] = id
                    end
                    ctx:click(ctx:byKey("more"))
                end
                assert.equals(14, #seen)
                table.sort(seen)
                local expected = {}
                for index = 1, 14 do
                    expected[index] = "v" .. index
                end
                table.sort(expected)
                assert.same(expected, seen)
                assert.is_true(ctx:hasText(label("ui.page", { page = 1, count = pageCount })))
            end)

            it("keeps the tiles apart and their buttons inside at " .. pct .. "%", function()
                addMore()
                ctx.settings.values["ui.scalePct"] = pct
                ctx:open("picker")
                local tiles = ctx:withPrefix("tile:")
                for first = 1, #tiles do
                    for second = first + 1, #tiles do
                        local a, b = tiles[first].rect, tiles[second].rect
                        assert.is_true(
                            a.x + a.w <= b.x + 0.001
                                or b.x + b.w <= a.x + 0.001
                                or a.y + a.h <= b.y + 0.001
                                or b.y + b.h <= a.y + 0.001
                        )
                    end
                end
                for _, tile in ipairs(tiles) do
                    local id = tile.key:sub(6)
                    for _, key in ipairs({ "fav:" .. id, "tag:" .. id }) do
                        local button = ctx:byKey(key).rect
                        assert.is_true(button.y >= tile.rect.y + tile.rect.h - 0.001)
                        assert.is_true(button.h >= 96 * pct / 100 - 0.001)
                    end
                end
            end)
        end

        it("shows fewer tiles the larger the scale, never more than six", function()
            addMore()
            local previous = 6
            for _, pct in ipairs({ 100, 110, 120, 130, 140, 150, 160 }) do
                ctx.settings.values["ui.scalePct"] = pct
                ctx:open("picker")
                local count = #tileIds()
                assert.is_true(count >= 1 and count <= previous, pct)
                previous = count
                services.overlays:close()
            end
        end)

        describe("the tag editor", function()
            local PREFIXES = { "icon:", "shape:", "colour:", "first:", "second:", "crew:" }

            local function choiceKeys()
                local keys = {}
                for _, target in ipairs(ctx:actionable()) do
                    for _, prefix in ipairs(PREFIXES) do
                        if target.key:sub(1, #prefix) == prefix then
                            keys[target.key] = true
                        end
                    end
                end
                return keys
            end

            local function count(set)
                local total = 0
                for _ in pairs(set) do
                    total = total + 1
                end
                return total
            end

            local function everyChoice()
                local Fleet = Taca.FleetModel
                local expected = {}
                for _, id in ipairs(Fleet.ICONS) do
                    expected["icon:" .. id] = true
                end
                for _, id in ipairs(Fleet.SHAPES) do
                    expected["shape:" .. id] = true
                end
                for _, id in ipairs(Fleet.COLOURS) do
                    expected["colour:" .. id] = true
                end
                for index = 0, #Fleet.NICK_FIRST do
                    expected["first:" .. index] = true
                end
                for index = 0, #Fleet.NICK_SECOND do
                    expected["second:" .. index] = true
                end
                for index = 0, #Fleet.CREW_NAMES do
                    expected["crew:" .. index] = true
                end
                return expected
            end

            for _, pct in ipairs({ 100, 130, 160 }) do
                it("offers every pick-list value on some page at " .. pct .. "%", function()
                    ctx.settings.values["ui.scalePct"] = pct
                    ctx:open("picker", { edit = "v1" })
                    local reached = {}
                    local first = next(choiceKeys())
                    local pages = 0
                    repeat
                        pages = pages + 1
                        assert.same({}, ctx:offScreen())
                        assert.same({}, ctx:targetsOffScreen())
                        assert.same({}, ctx:shorterThan(96 * pct / 100 - 0.001))
                        assert.same({}, ctx:shortened())
                        for key in pairs(choiceKeys()) do
                            reached[key] = true
                        end
                        ctx:click(ctx:byKey("more"))
                    until choiceKeys()[first] or pages > 40
                    assert.is_true(pages <= 40)
                    assert.same(everyChoice(), reached)
                end)
            end

            it("puts fewer choices on a page at 160% than at 100%", function()
                ctx:open("picker", { edit = "v1" })
                local roomy = count(choiceKeys())
                ctx.settings.values["ui.scalePct"] = 160
                ctx:draw()
                assert.is_true(count(choiceKeys()) < roomy)
            end)

            it("scales its text with the scale", function()
                ctx:open("picker", { edit = "v1" })
                local base = ctx:textSizes()
                ctx.settings.values["ui.scalePct"] = 160
                ctx:draw()
                assert.same({}, ctx:belowScale(base, 1.6))
            end)
        end)
    end)
end)
