local Helper = require("spec.ui.views_helper")

describe("TagEditor", function()
    local ctx, world, fleet, editor, painter

    local AREA = { x = 30, y = 128, w = 1860, h = 932 }

    local function label(id, args)
        return Taca.Strings.label(id, args)
    end

    local function draw()
        world.draw = {}
        editor:draw(painter, AREA, 1)
    end

    local function find(key)
        for _, target in ipairs(editor.targets) do
            if target.key == key then
                return target
            end
        end
        return nil
    end

    local function press(target)
        assert(target ~= nil, "no such button")
        local result =
            editor:click(target.rect.x + target.rect.w / 2, target.rect.y + target.rect.h / 2)
        draw()
        return result
    end

    -- Pages forward until the button shows, as a player would, and gives it back.
    local function reach(key)
        for _ = 1, 4 do
            local target = find(key)
            if target ~= nil then
                return target
            end
            press(find("more"))
        end
        error("cannot reach " .. key)
    end

    local function drawnIn(iconId, rect)
        for _, op in ipairs(world.draw) do
            if
                op.op == "icon"
                and op.icon == iconId
                and op.x >= rect.x - 0.01
                and op.y >= rect.y - 0.01
                and op.x + op.size <= rect.x + rect.w + 0.01
                and op.y + op.size <= rect.y + rect.h + 0.01
            then
                return op
            end
        end
        return nil
    end

    before_each(function()
        ctx = Helper.new()
        world, fleet = ctx.world, ctx.services.fleet
        painter = Taca.Draw.new(ctx.ports.render)
        editor = Taca.TagEditor.new(ctx.services)
        editor:begin("v1", "Fendt 942 Vario")
        draw()
    end)

    after_each(function()
        assert.same({}, ctx.log)
    end)

    describe("pick-lists", function()
        it("can pick every icon, shape and colour, paging when they do not fit", function()
            for _, id in ipairs(Taca.FleetModel.ICONS) do
                press(reach("icon:" .. id))
                assert.equals(id, fleet:tag("v1").icon)
            end
            for _, id in ipairs(Taca.FleetModel.SHAPES) do
                press(reach("shape:" .. id))
                assert.equals(id, fleet:tag("v1").shape)
            end
            for _, id in ipairs(Taca.FleetModel.COLOURS) do
                press(reach("colour:" .. id))
                assert.equals(id, fleet:tag("v1").colour)
            end
        end)

        it("can pick every first and second nickname word and every crew", function()
            for index = 1, #Taca.FleetModel.NICK_SECOND do
                press(reach("second:" .. index))
                assert.equals(index, fleet:tag("v1").nickSecond)
            end
            for index = 1, #Taca.FleetModel.NICK_FIRST do
                press(reach("first:" .. index))
                assert.equals(index, fleet:tag("v1").nickFirst)
            end
            for index = 1, #Taca.FleetModel.CREW_NAMES do
                press(reach("crew:" .. index))
                assert.equals(index, fleet:crewOf("v1").nameIndex)
            end
        end)

        it("has a None choice for the nickname words and the crew", function()
            press(reach("second:4"))
            press(reach("first:2"))
            press(reach("crew:3"))
            assert.equals(
                "Little Seeder",
                fleet:displayName({ id = "v1", name = "Fendt 942 Vario" })
            )

            press(reach("first:0"))
            assert.equals(0, fleet:tag("v1").nickFirst)
            assert.equals(4, fleet:tag("v1").nickSecond)
            press(reach("second:0"))
            assert.is_nil(fleet:tag("v1"))
            press(reach("crew:0"))
            assert.is_nil(fleet:crewOf("v1"))
        end)

        it("holds a first word until the second one is chosen, then applies both", function()
            press(reach("first:7"))
            assert.is_nil(fleet:tag("v1"))
            assert.is_true(drawnIn(Taca.Theme.STATE_MARKS.selected, reach("first:7").rect) ~= nil)
            press(reach("second:2"))
            assert.equals(7, fleet:tag("v1").nickFirst)
            assert.equals(2, fleet:tag("v1").nickSecond)
        end)

        it("applies each click at once, with nothing to confirm", function()
            press(find("icon:tag_truck"))
            assert.same({ icon = "tag_truck" }, fleet:tag("v1"))
            press(find("shape:cross"))
            assert.same({ icon = "tag_truck", shape = "cross" }, fleet:tag("v1"))
        end)

        it("puts a crew's name on one crew however many vehicles pick it", function()
            press(reach("crew:2"))
            editor:begin("v2", "John Deere 6R")
            draw()
            press(reach("crew:2"))
            local crews = fleet:crews()
            assert.equals(1, #crews)
            assert.same({ "v1", "v2" }, crews[1].members)
            press(reach("crew:2"))
            assert.equals(1, #fleet:crews())
            press(reach("crew:3"))
            assert.equals(2, #fleet:crews())
            assert.same({ "v1" }, fleet:crews()[1].members)
        end)
    end)

    describe("what is selected", function()
        it(
            "marks the current choice with the selected mark and an outline, not colour alone",
            function()
                press(find("shape:star"))
                local star = find("shape:star")
                assert.is_not_nil(drawnIn(Taca.Theme.STATE_MARKS.selected, star.rect))
                local framed = false
                for _, op in ipairs(world.draw) do
                    if op.op == "frame" and op.x == star.rect.x and op.y == star.rect.y then
                        framed = true
                    end
                end
                assert.is_true(framed)
                local circle = find("shape:circle")
                assert.is_nil(drawnIn(Taca.Theme.STATE_MARKS.selected, circle.rect))
            end
        )

        it("moves the mark when another choice is made in the same row", function()
            press(find("icon:tag_loader"))
            press(find("icon:tag_mower"))
            assert.is_nil(drawnIn(Taca.Theme.STATE_MARKS.selected, find("icon:tag_loader").rect))
            assert.is_not_nil(drawnIn(Taca.Theme.STATE_MARKS.selected, find("icon:tag_mower").rect))
        end)

        it("marks None when nothing is chosen", function()
            assert.is_not_nil(drawnIn(Taca.Theme.STATE_MARKS.selected, reach("crew:0").rect))
            assert.is_not_nil(drawnIn(Taca.Theme.STATE_MARKS.selected, reach("first:0").rect))
        end)

        it("draws each colour as a badge in that colour, with its colour word", function()
            local green = find("colour:green")
            local badge = drawnIn("badge_circle", green.rect)
            assert.same(Taca.Theme.BADGE_COLOURS.green, badge.colour)
            assert.equals(label("colour.green"), green.text)
            press(find("shape:triangle"))
            assert.is_not_nil(drawnIn("badge_triangle", find("colour:green").rect))
        end)

        it("previews how the vehicle will be named", function()
            local function preview()
                for _, op in ipairs(world.draw) do
                    if op.op == "text" and op.text:find("^Called:") then
                        return op.text
                    end
                end
            end
            assert.equals("Called: Fendt 942", preview())
            press(reach("first:1"))
            press(reach("second:1"))
            assert.equals("Called: Big Tractor", preview())
        end)
    end)

    describe("buttons", function()
        it("clears the tag", function()
            press(find("icon:tag_car"))
            press(find("clear"))
            assert.is_nil(fleet:tag("v1"))
            assert.is_nil(drawnIn(Taca.Theme.STATE_MARKS.selected, find("icon:tag_car").rect))
        end)

        it("clears a held first word too", function()
            press(reach("first:5"))
            press(find("clear"))
            press(reach("second:1"))
            assert.equals(0, fleet:tag("v1").nickFirst)
        end)

        it("says it is finished when Done is pressed", function()
            assert.equals("done", press(find("done")))
            assert.is_nil(press(find("clear")))
        end)

        it("shows More only when the rows need a second page, and wraps", function()
            assert.is_not_nil(find("more"))
            assert.is_not_nil(find("icon:tag_tractor"))
            assert.is_nil(find("crew:1"))
            press(find("more"))
            assert.is_not_nil(find("crew:1"))
            assert.is_nil(find("icon:tag_tractor"))
            press(find("more"))
            assert.is_not_nil(find("icon:tag_tractor"))
        end)

        it("hovers the button under the pointer", function()
            local button = find("shape:star")
            editor:pointer(button.rect.x + 5, button.rect.y + 5)
            draw()
            local framed = false
            for _, op in ipairs(world.draw) do
                if op.op == "frame" and op.x == button.rect.x and op.y == button.rect.y then
                    framed = true
                end
            end
            assert.is_true(framed)
        end)
    end)

    describe("accessibility", function()
        it("makes every choice and button at least 96 px tall", function()
            for _ = 1, 2 do
                for _, target in ipairs(editor.targets) do
                    if target.action ~= nil then
                        assert.is_true(target.rect.h >= 96, target.key)
                    end
                end
                press(find("more"))
            end
        end)

        it("keeps every target inside the area it was given", function()
            for _ = 1, 2 do
                for _, target in ipairs(editor.targets) do
                    local rect = target.rect
                    assert.is_true(
                        rect.x >= AREA.x and rect.x + rect.w <= AREA.x + AREA.w,
                        target.key
                    )
                    assert.is_true(
                        rect.y >= AREA.y and rect.y + rect.h <= AREA.y + AREA.h,
                        target.key
                    )
                end
                press(find("more"))
            end
        end)

        it("never overlaps two choices", function()
            for _ = 1, 2 do
                local actionable = {}
                for _, target in ipairs(editor.targets) do
                    if target.action ~= nil then
                        actionable[#actionable + 1] = target.rect
                    end
                end
                for first = 1, #actionable do
                    for second = first + 1, #actionable do
                        local a, b = actionable[first], actionable[second]
                        local apart = a.x + a.w <= b.x
                            or b.x + b.w <= a.x
                            or a.y + a.h <= b.y
                            or b.y + b.h <= a.y
                        assert.is_true(apart)
                    end
                end
                press(find("more"))
            end
        end)

        it("draws only words from the string table, and describes each button", function()
            for _ = 1, 2 do
                for _, op in ipairs(world.draw) do
                    if op.op == "text" then
                        assert.is_nil(Taca.Strings.TABLES.en[op.text], op.text)
                        assert.is_nil(op.text:find("{", 1, true), op.text)
                    end
                end
                for _, target in ipairs(editor.targets) do
                    if target.action ~= nil then
                        local described = editor:describeAt(
                            target.rect.x + target.rect.w / 2,
                            target.rect.y + target.rect.h / 2
                        )
                        assert.is_true(Taca.Strings.has(described.stringId), target.key)
                    end
                end
                press(find("more"))
            end
        end)
    end)

    describe("scale (CFG-3)", function()
        -- Room for one line of choices only: 44 + 8 above, 12 + 96 below, one 96 line between.
        local ONE_LINE = { x = 30, y = 128, w = 1860, h = 44 + 8 + 96 + 12 + 96 }

        local shown = { area = AREA, s = 1 }

        local function drawAt(area, s)
            shown.area, shown.s = area, s
            world.draw = {}
            editor:draw(painter, area, s)
        end

        -- A click, then a redraw with the same area and scale.
        local function go(target)
            local rect = target.rect
            editor:click(rect.x + rect.w / 2, rect.y + rect.h / 2)
            drawAt(shown.area, shown.s)
        end

        local function pickKeys()
            local keys = {}
            for _, target in ipairs(editor.targets) do
                if target.action ~= nil and target.key:find("^%a+:") then
                    keys[target.key] = true
                end
            end
            return keys
        end

        it("cuts a row that is longer than a page into pages of its own", function()
            drawAt(ONE_LINE, 1)
            local reached = {}
            local lines = {}
            for _ = 1, 40 do
                local ys = {}
                for key in pairs(pickKeys()) do
                    reached[key] = true
                    ys[find(key).rect.y] = true
                end
                local count = 0
                for _ in pairs(ys) do
                    count = count + 1
                end
                lines[#lines + 1] = count
                go(find("more"))
                if find("icon:tag_tractor") ~= nil and find("row:icon") ~= nil then
                    break
                end
            end
            for _, count in ipairs(lines) do
                assert.equals(1, count)
            end
            for _, id in ipairs(Taca.FleetModel.ICONS) do
                assert.is_true(reached["icon:" .. id], id)
            end
            for index = 0, #Taca.FleetModel.NICK_SECOND do
                assert.is_true(reached["second:" .. index], index)
            end
            for index = 0, #Taca.FleetModel.CREW_NAMES do
                assert.is_true(reached["crew:" .. index], index)
            end
        end)

        it("names the row on every page that shows part of it", function()
            drawAt(ONE_LINE, 1)
            for _ = 1, 40 do
                local rows = 0
                for _, target in ipairs(editor.targets) do
                    if target.key:find("^row:") then
                        rows = rows + 1
                    end
                end
                assert.equals(1, rows)
                go(find("more"))
            end
        end)

        it("draws the same pages at 100% as before, whole rows on a page", function()
            drawAt(AREA, 1)
            assert.is_not_nil(find("icon:tag_tractor"))
            assert.is_not_nil(find("row:colour"))
            assert.is_nil(find("row:crew"))
            go(find("more"))
            assert.is_not_nil(find("row:crew"))
        end)

        it("keeps every control on screen and at least 96 x scale tall at 160%", function()
            local area = { x = 20, y = 192.8, w = 1880, h = 1060 - 192.8 }
            for _ = 1, 12 do
                drawAt(area, 1.6)
                for _, target in ipairs(editor.targets) do
                    local rect = target.rect
                    assert.is_true(rect.x >= area.x - 0.001 and rect.x + rect.w <= 1900.001)
                    assert.is_true(rect.y >= area.y - 0.001 and rect.y + rect.h <= 1060.001)
                    if target.action ~= nil then
                        assert.is_true(rect.h >= 96 * 1.6 - 0.001, target.key)
                    end
                end
                for _, op in ipairs(world.draw) do
                    if op.op == "text" then
                        assert.is_true(op.size >= 24 * 1.6 - 0.001, op.text)
                        assert.is_nil(op.text:find("...", 1, true), op.text)
                    end
                end
                go(find("more"))
            end
        end)

        it("never overlaps two buttons at 160%", function()
            local area = { x = 20, y = 192.8, w = 1880, h = 1060 - 192.8 }
            for _ = 1, 12 do
                drawAt(area, 1.6)
                local rects = {}
                for _, target in ipairs(editor.targets) do
                    if target.action ~= nil then
                        rects[#rects + 1] = target.rect
                    end
                end
                for first = 1, #rects do
                    for second = first + 1, #rects do
                        local a, b = rects[first], rects[second]
                        assert.is_true(
                            a.x + a.w <= b.x + 0.001
                                or b.x + b.w <= a.x + 0.001
                                or a.y + a.h <= b.y + 0.001
                                or b.y + b.h <= a.y + 0.001
                        )
                    end
                end
                go(find("more"))
            end
        end)
    end)
end)
