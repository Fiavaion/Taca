local Helper = require("spec.ui.views_helper")

describe("FarmBoard", function()
    local ctx, world, services

    local function label(id, args)
        return Taca.Strings.label(id, args)
    end

    local function field(id, stage, extra)
        local snapshot = {
            id = id,
            name = tostring(id),
            areaHa = 2,
            crop = "Wheat",
            stage = stage,
            ground = "stubble",
            needsLime = false,
            needsPlough = false,
            hasWeeds = false,
            canFertilise = false,
        }
        for key, value in pairs(extra or {}) do
            snapshot[key] = value
        end
        return snapshot
    end

    local function setFields(snapshots)
        world.fields = {}
        world.fieldScans = {}
        for _, snapshot in ipairs(snapshots) do
            world.fields[#world.fields + 1] = { id = snapshot.id, name = snapshot.name }
            world.fieldScans[snapshot.id] = snapshot
        end
        services.scanner:setFields(world.fields)
    end

    local function lowFuel(count)
        local cards = {}
        for index = 1, count do
            cards[index] = { id = "v" .. index, name = "Tractor " .. index, fuelPct = 5 }
        end
        services.attention:observeVehicles(cards, 0)
    end

    -- Card buttons of one column, in drawing order.
    local function cardButtons(columnId)
        return ctx:withPrefix("p:" .. columnId .. ":")
    end

    local function cardTexts(columnId)
        local out = {}
        for _, target in ipairs(ctx:withPrefix("c:" .. columnId .. ":")) do
            out[#out + 1] = target.text
        end
        return out
    end

    before_each(function()
        ctx = Helper.new()
        world, services = ctx.world, ctx.services
    end)

    after_each(function()
        assert.same({}, ctx.log)
    end)

    describe("columns", function()
        it("shows the three titles and a plain empty line in each (BRD-1)", function()
            ctx:open("board")
            assert.is_true(ctx:hasText(label("board.attention")))
            assert.is_true(ctx:hasText(label("board.jobs")))
            assert.is_true(ctx:hasText(label("board.next")))
            assert.is_true(ctx:hasText(label("board.attention.empty")))
            assert.is_true(ctx:hasText(label("board.jobs.empty")))
            assert.is_true(ctx:hasText(label("board.next.empty")))
        end)

        it("names the vehicle and the reason when a worker stops for an empty seeder", function()
            Helper.vehicle(world, "t1", "Fendt 942 Vario")
            services.attention:workerStopped({
                jobId = 7,
                vehicleId = "t1",
                vehicleName = "Fendt 942 Vario",
                reasonClass = "out_of_fill",
            }, 0)
            ctx:open("board")
            assert.same({ "Fendt 942: needs refill" }, cardTexts("attention"))
            assert.is_not_nil(ctx:button(label("board.goto")))
            assert.is_false(ctx:hasText(label("board.attention.empty")))
        end)

        it("makes no card for a finished job (M3)", function()
            services.attention:workerStopped({
                jobId = 7,
                vehicleId = "t1",
                vehicleName = "Fendt 942 Vario",
                reasonClass = "finished",
            }, 0)
            ctx:open("board")
            assert.same({}, cardTexts("attention"))
            assert.is_true(ctx:hasText(label("board.attention.empty")))
        end)

        it("matches three simultaneous jobs and stops the right one", function()
            for index = 1, 3 do
                local id = "w" .. index
                Helper.vehicle(world, id, "Worker " .. index)
                services.jobs:started({
                    jobId = 10 + index,
                    vehicleId = id,
                    vehicleName = "Worker " .. index,
                    kind = "fieldwork",
                    fieldName = tostring(index),
                }, index)
            end
            ctx:open("board")
            assert.same(
                { "Worker 1: field 1", "Worker 2: field 2", "Worker 3: field 3" },
                cardTexts("jobs")
            )
            local stops = ctx:buttons(label("cmd.worker.stop"))
            assert.equals(3, #stops)
            ctx:click(stops[2])
            assert.equals(1, #ctx.calls)
            assert.equals("worker.stop", ctx.calls[1].id)
            assert.same({ jobId = 12 }, ctx.calls[1].args)
            assert.equals("board", ctx.calls[1].source)
            assert.equals("board", ctx.calls[1].overlay)
            assert.equals("board", ctx:current())
        end)

        it("shows a suggestion for fields ready, harvested, needing lime; not growing", function()
            Helper.vehicle(world, "h1", "Claas Lexion", { kind = "harvester" })
            setFields({
                field(1, "ready"),
                field(2, "harvested", { needsLime = true }),
                field(3, "harvested"),
                field(4, "growing"),
            })
            ctx:open("board")
            local texts = cardTexts("next")
            assert.same({ "Field 1: harvest", "Field 2: spread lime", "Field 3: cultivate" }, texts)
            for _, text in ipairs(ctx:texts()) do
                assert.is_nil(text:find("Field 4", 1, true))
            end
        end)

        it("does not suggest lime when that rule is off", function()
            world.rules.lime = false
            setFields({ field(2, "harvested", { needsLime = true }) })
            ctx:open("board")
            assert.same({ "Field 2: cultivate" }, cardTexts("next"))
        end)

        it("offers a vehicle to go to, and no button when none can do it", function()
            Helper.vehicle(world, "h1", "Claas Lexion", { kind = "harvester" })
            setFields({ field(1, "ready"), field(2, "harvested") })
            ctx:open("board")
            local buttons = cardButtons("next")
            assert.equals(1, #buttons)
            assert.equals(label("board.goto"), buttons[1].text)
            assert.same({ "Field 1: harvest", "Field 2: cultivate" }, cardTexts("next"))
        end)

        it("offers the field on the map instead, in a game that can show it", function()
            world.supports.showField = true
            Helper.vehicle(world, "h1", "Claas Lexion", { kind = "harvester" })
            setFields({ field(1, "ready"), field(2, "harvested") })
            ctx:open("board")
            local buttons = cardButtons("next")
            assert.equals(2, #buttons)
            assert.equals(label("board.goto"), buttons[1].text)
            assert.equals(label("cmd.field.show"), buttons[2].text)
        end)

        it("keeps the cards in the order the models gave them (D11)", function()
            lowFuel(4)
            ctx:open("board")
            local expected = {}
            for _, item in ipairs(services.attention:items()) do
                expected[#expected + 1] = label(item.stringId, item.args)
            end
            assert.same(expected, cardTexts("attention"))
            ctx:draw()
            assert.same(expected, cardTexts("attention"))
        end)

        it("marks an urgent card with the urgent mark, not colour alone", function()
            Helper.vehicle(world, "t1", "Fendt 942 Vario")
            services.attention:workerStopped({
                jobId = 7,
                vehicleId = "t1",
                vehicleName = "Fendt 942 Vario",
                reasonClass = "blocked",
            }, 0)
            ctx:open("board")
            local button = ctx:button(label("board.goto"))
            assert.is_true(ctx:iconIn(Taca.Theme.STATE_MARKS.urgent, button.rect))
        end)
    end)

    describe("buttons", function()
        it("closes the board first, then goes to the vehicle", function()
            Helper.vehicle(world, "t1", "Fendt 942 Vario")
            services.attention:workerStopped({
                jobId = 7,
                vehicleId = "t1",
                vehicleName = "Fendt 942 Vario",
                reasonClass = "out_of_fuel",
            }, 0)
            ctx:open("board")
            ctx:click(ctx:button(label("board.goto")))
            assert.equals(1, #ctx.calls)
            assert.equals("fleet.enter", ctx.calls[1].id)
            assert.same({ id = "t1" }, ctx.calls[1].args)
            assert.equals("board", ctx.calls[1].source)
            assert.is_nil(ctx.calls[1].overlay)
            assert.is_nil(ctx:current())
        end)

        it("goes to a parked vehicle from a Next up card", function()
            Helper.vehicle(world, "h1", "Claas Lexion", { kind = "harvester" })
            setFields({ field(1, "ready") })
            ctx:open("board")
            ctx:click(ctx:button(label("board.goto")))
            assert.equals("fleet.enter", ctx.calls[1].id)
            assert.same({ id = "h1" }, ctx.calls[1].args)
            assert.is_nil(ctx.calls[1].overlay)
        end)

        it("stays open when a card is hidden", function()
            services.attention:observeAnimals({ { id = "a1", name = "Cows", foodPct = 5 } }, 0)
            ctx:open("board")
            ctx:click(ctx:button(label("cmd.board.dismiss")))
            assert.equals("board.dismiss", ctx.calls[1].id)
            assert.same({ key = "food:a1" }, ctx.calls[1].args)
            assert.equals("board", ctx:current())
        end)

        it("closes with the Close button in the top-right corner", function()
            ctx:open("board")
            local close = ctx:button(label("ui.close"))
            assert.is_true(close.rect.x + close.rect.w > 1920 - 60)
            assert.is_true(close.rect.y < 40)
            ctx:click(close)
            assert.equals("overlay.close", ctx.calls[1].id)
            assert.is_nil(ctx:current())
        end)

        it("shows a hover outline on the button under the pointer", function()
            Helper.vehicle(world, "t1", "Fendt 942 Vario")
            lowFuel(1)
            ctx:open("board")
            local button = ctx:button(label("board.goto"))
            assert.is_false(ctx:frameAround(button.rect))
            ctx:hover(button)
            assert.is_true(ctx:frameAround(button.rect))
        end)

        it(
            "is typed into nowhere: every target is a button, a page step or Close (BRD-6)",
            function()
                Helper.vehicle(world, "t1", "Fendt 942 Vario")
                lowFuel(7)
                services.jobs:started(
                    { jobId = 1, vehicleId = "t1", vehicleName = "A", kind = "other" },
                    0
                )
                ctx:open("board")
                for _, target in ipairs(ctx:actionable()) do
                    assert.is_truthy(
                        target.key:find("^[psc]:")
                            or target.key:find("^more:")
                            or target.key == "close"
                    )
                    assert.equals("function", type(target.action))
                end
                local view = ctx:view()
                for _, name in ipairs({ "char", "key", "textInput", "keyPressed", "drag" }) do
                    assert.is_nil(view[name])
                end
                for _, op in ipairs(world.draw) do
                    assert.is_truthy(
                        ({ rect = true, frame = true, icon = true, text = true })[op.op]
                    )
                end
            end
        )
    end)

    describe("paging (BRD-5)", function()
        -- Everything the attention column shows, page by page, and how many pages it took.
        local function pageThrough(total)
            lowFuel(total)
            ctx:open("board")
            local pageCount = math.max(1, math.ceil(total / 5))
            local seen = {}
            for page = 1, pageCount do
                assert.is_true(#cardButtons("attention") <= 5)
                for _, text in ipairs(cardTexts("attention")) do
                    seen[#seen + 1] = text
                end
                if page < pageCount then
                    ctx:click(ctx:byKey("more:attention"))
                end
            end
            return seen
        end

        for _, total in ipairs({ 0, 5, 6, 23 }) do
            it("never draws more than 5 cards in a column with " .. total .. " items", function()
                local seen = pageThrough(total)
                assert.equals(total, #seen)
                assert.equals(total > 5, ctx:byKey("more:attention") ~= nil)
            end)
        end

        it("pages through all 23 in model order and wraps to the first page", function()
            local seen = pageThrough(23)
            local expected = {}
            for _, item in ipairs(services.attention:items()) do
                expected[#expected + 1] = label(item.stringId, item.args)
            end
            assert.same(expected, seen)
            -- pageThrough stopped on the last page, which holds the last three; one more wraps.
            assert.equals(3, #cardTexts("attention"))
            ctx:click(ctx:byKey("more:attention"))
            assert.same(
                { expected[1], expected[2], expected[3], expected[4], expected[5] },
                cardTexts("attention")
            )
        end)

        it("says which page it is on", function()
            lowFuel(6)
            ctx:open("board")
            assert.is_true(ctx:hasText(label("ui.page", { page = 1, count = 2 })))
            ctx:click(ctx:byKey("more:attention"))
            assert.is_true(ctx:hasText(label("ui.page", { page = 2, count = 2 })))
        end)

        it("starts again on page 1 whenever it is opened", function()
            lowFuel(12)
            ctx:open("board")
            ctx:click(ctx:byKey("more:attention"))
            assert.is_true(ctx:hasText(label("ui.page", { page = 2, count = 3 })))
            services.overlays:close()
            ctx:open("board")
            assert.is_true(ctx:hasText(label("ui.page", { page = 1, count = 3 })))
        end)

        it("pages each column on its own", function()
            lowFuel(6)
            ctx:open("board")
            ctx:click(ctx:byKey("more:attention"))
            assert.equals(1, #cardButtons("attention"))
            assert.equals(0, #cardButtons("jobs"))
        end)
    end)

    describe("scanning (BRD-9)", function()
        it("asks for a fresh scan of every field when opened", function()
            setFields({ field(1, "ready"), field(2, "growing") })
            services.scanner:update(0, function(entry)
                return ctx.ports.fields.scan(entry.id)
            end)
            assert.same({ 2, 2 }, { services.scanner:progress() })
            services.overlays:open("board", {}, {})
            assert.same({ 0, 2 }, { services.scanner:progress() })
        end)

        it("shows how far the scan has got until it is complete", function()
            ctx = Helper.new({ scanner = { perFrame = 1, everyFrames = 1 } })
            world, services = ctx.world, ctx.services
            setFields({ field(1, "ready"), field(2, "ready"), field(3, "ready") })
            ctx:open("board")
            assert.is_true(ctx:hasText(label("board.scanning", { done = 1, total = 3 })))
            ctx:draw()
            assert.is_true(ctx:hasText(label("board.scanning", { done = 2, total = 3 })))
            ctx:draw()
            assert.is_false(ctx:hasText(label("board.scanning", { done = 3, total = 3 })))
            for _, text in ipairs(ctx:texts()) do
                assert.is_nil(text:find("Checking", 1, true))
            end
        end)
    end)

    describe("accessibility", function()
        local function crowd()
            Helper.vehicle(world, "h1", "Claas Lexion", { kind = "harvester" })
            lowFuel(8)
            for index = 1, 7 do
                services.jobs:started({
                    jobId = index,
                    vehicleId = "h1",
                    vehicleName = "Claas Lexion",
                    kind = "fieldwork",
                    fieldName = tostring(index),
                }, index)
            end
            setFields({ field(1, "ready"), field(2, "ready"), field(3, "harvested") })
        end

        it("makes every button at least 96 px tall at 100% (BRD-5)", function()
            crowd()
            ctx:open("board")
            assert.is_true(#ctx:actionable() > 10)
            assert.same({}, ctx:shorterThan(96))
        end)

        it("keeps every control and every text on a 1920x1080 screen at 160% (CFG-3)", function()
            crowd()
            ctx.settings.values["ui.scalePct"] = 160
            ctx:open("board")
            assert.same({}, ctx:offScreen())
            assert.same({}, ctx:targetsOffScreen())
            assert.same({}, ctx:shorterThan(96))
            for _, column in ipairs({ "attention", "jobs", "next" }) do
                assert.is_true(#cardButtons(column) <= 5)
            end
        end)

        it("draws only words from the string table", function()
            crowd()
            ctx:open("board")
            assert.same({}, ctx:rawTexts())
            for _, text in ipairs(ctx:texts()) do
                assert.is_true(#text > 0)
            end
        end)

        it("describes the element under the pointer for Read this", function()
            lowFuel(1)
            ctx:open("board")
            local button = ctx:button(label("board.goto"))
            assert.same({ stringId = "board.goto", args = {} }, ctx:describe(button))
            local card = ctx:withPrefix("c:attention:")[1]
            local described = ctx:describe(card)
            assert.equals("attn.fuel", described.stringId)
            assert.equals("Tractor 1", described.args.vehicle)
            assert.same({}, { services.overlays:describeAt(5, 5) })
        end)

        it("keeps the Close button in the same place whatever is on the board", function()
            ctx:open("board")
            local before = ctx:button(label("ui.close")).rect
            crowd()
            ctx:draw()
            local after = ctx:button(label("ui.close")).rect
            assert.same(before, after)
        end)
    end)

    describe("UI scale (CFG-3, BRD-5)", function()
        local CARDS_PER_COLUMN = { [100] = 5, [130] = 3, [160] = 2 }

        local function crowd()
            Helper.vehicle(world, "h1", "Claas Lexion", { kind = "harvester" })
            lowFuel(23)
            for index = 1, 12 do
                services.jobs:started({
                    jobId = index,
                    vehicleId = "h1",
                    vehicleName = "Claas Lexion",
                    kind = "fieldwork",
                    fieldName = tostring(index),
                }, index)
            end
            local snapshots = {}
            for index = 1, 12 do
                snapshots[index] = field(index, "ready")
            end
            setFields(snapshots)
        end

        local function at(pct)
            ctx.settings.values["ui.scalePct"] = pct
            ctx:draw()
        end

        for _, pct in ipairs({ 100, 130, 160 }) do
            it("shows " .. CARDS_PER_COLUMN[pct] .. " cards a column at " .. pct .. "%", function()
                crowd()
                ctx:open("board")
                at(pct)
                for _, column in ipairs({ "attention", "jobs", "next" }) do
                    assert.equals(CARDS_PER_COLUMN[pct], #cardButtons(column), column)
                    assert.is_not_nil(ctx:byKey("more:" .. column))
                end
            end)

            it("draws everything on screen and large enough at " .. pct .. "%", function()
                crowd()
                ctx:open("board")
                local base = ctx:textSizes()
                at(pct)
                assert.same({}, ctx:offScreen())
                assert.same({}, ctx:targetsOffScreen())
                assert.same({}, ctx:shorterThan(96 * pct / 100 - 0.001))
                assert.same({}, ctx:belowScale(base, pct / 100))
                -- The words on every button, heading and page note are shown whole; only a long
                -- vehicle name on a card may be cut short at the largest scales.
                for _, target in ipairs(ctx:actionable()) do
                    assert.is_true(ctx:hasText(target.text), target.text)
                end
                for _, text in ipairs(ctx:shortened()) do
                    assert.is_true(#ctx:withPrefix("c:") > 0 and text:find(": ", 1, true) ~= nil)
                end
                local close = ctx:byKey("close").rect
                assert.is_true(close.x + close.w > 1920 - 60)
                assert.is_true(close.h >= 96 * pct / 100 - 0.001)
            end)
        end

        it("keeps the cards at least 152 px tall times the scale, without overlap", function()
            crowd()
            ctx:open("board")
            for _, pct in ipairs({ 100, 130, 160 }) do
                at(pct)
                for _, column in ipairs({ "attention", "jobs", "next" }) do
                    local buttons = cardButtons(column)
                    for index = 2, #buttons do
                        local above, below = buttons[index - 1].rect, buttons[index].rect
                        assert.is_true(above.y + above.h <= below.y)
                        assert.is_true(below.y - above.y >= 152 * pct / 100 - 0.001)
                    end
                end
            end
        end)

        for _, pct in ipairs({ 100, 130, 160 }) do
            it("reaches all 23 attention cards with More at " .. pct .. "%", function()
                lowFuel(23)
                ctx.settings.values["ui.scalePct"] = pct
                ctx:open("board")
                local expected = {}
                for _, item in ipairs(services.attention:items()) do
                    expected[#expected + 1] = label(item.stringId, item.args)
                end
                local seen = {}
                local pageCount = math.ceil(23 / CARDS_PER_COLUMN[pct])
                for page = 1, pageCount do
                    assert.is_true(#cardButtons("attention") <= CARDS_PER_COLUMN[pct])
                    assert.is_true(
                        ctx:hasText(label("ui.page", { page = page, count = pageCount }))
                    )
                    for _, text in ipairs(cardTexts("attention")) do
                        seen[#seen + 1] = text
                    end
                    ctx:click(ctx:byKey("more:attention"))
                end
                assert.same(expected, seen)
                assert.is_true(ctx:hasText(label("ui.page", { page = 1, count = pageCount })))
            end)
        end

        it("never shows more than 5 cards a column, whatever the scale", function()
            crowd()
            ctx:open("board")
            at(100)
            assert.is_true(#cardButtons("attention") <= 5)
            at(50)
            assert.is_true(#cardButtons("attention") <= 5)
        end)

        it("scales the scanning note and the column headings too", function()
            ctx = Helper.new({ scanner = { perFrame = 1, everyFrames = 1 } })
            world, services = ctx.world, ctx.services
            setFields({ field(1, "ready"), field(2, "ready"), field(3, "ready") })
            ctx.settings.values["ui.scalePct"] = 160
            ctx:open("board")
            assert.same({}, ctx:offScreen())
            local sizes = ctx:textSizes()
            local noteSize = nil
            for text, size in pairs(sizes) do
                if text:find("^Checking") then
                    noteSize = size
                end
            end
            assert.is_true(noteSize >= 24 * 1.6 - 0.001)
            assert.is_true(sizes[label("board.next")] >= 34 * 1.6 - 0.001)
            assert.is_true(sizes[label("board.title")] >= 44 * 1.6 - 0.001)
        end)
    end)
end)
