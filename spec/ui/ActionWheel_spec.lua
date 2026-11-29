local Load = require("spec.support.load")
local Helper = require("spec.ui.hud_helper")

describe("ActionWheel", function()
    local services, world, wheel, state

    -- The wheel centre is the origin of its virtual pointer. The pointer starts there on
    -- every opening and is moved by one mouse step, in reference pixels.
    local function openAndPoint(dx, dy)
        services.overlays:close()
        services.overlays:open("wheel", {}, state)
        world:setMouse(dx / 1920, dy / 1080)
        wheel:update(16, state)
        world:setMouse(0, 0)
    end

    -- Moves the pointer `distance` px from the centre toward a compass angle, 0 = up, clockwise.
    local function pointAt(angle, distance)
        local radians = math.rad(angle)
        openAndPoint(distance * math.sin(radians), -distance * math.cos(radians))
    end

    local function centreOf(index)
        return Taca.WheelLayout.sectors(wheel.sliceList)[index].centre
    end

    local function draw()
        world.draw = {}
        wheel:draw(state)
    end

    -- A label is drawn whole, never shortened to fit its tile.
    local function labelDrawn(text)
        for _, call in ipairs(Helper.ops(world, "text")) do
            if call.text == text then
                return true
            end
        end
        return false
    end

    before_each(function()
        Load.upTo("ui")
        services, world = Helper.build()
        wheel = services.wheel
        state = Helper.state(services, "vehicle")
        services.overlays:open("wheel", {}, state)
    end)

    describe("opening", function()
        it("is not a cursor overlay and never pauses (ACT-6)", function()
            assert.is_false(wheel.usesCursor)
            assert.is_false(world.cursor)
            assert.is_false(world.paused)
        end)

        it("shows ring 1 for the vehicle with nothing selected", function()
            assert.equals(1, wheel.ringIndex)
            assert.is_nil(wheel.selected)
            assert.same(Taca.WheelConfig.ring("vehicle", 1), wheel.sliceList)
        end)

        it("draws every slice at its WheelLayout tile, with the icon of its command", function()
            draw()
            local dead = Taca.Theme.SIZES
            local tiles = Taca.WheelLayout.tiles(
                960,
                540 - 60,
                wheel.sliceList,
                dead.wheelRadius,
                dead.wheelTile
            )
            local fills = Helper.ops(world, "rect")
            for index, slice in ipairs(wheel.sliceList) do
                local rect = tiles[index]
                local found = false
                for _, call in ipairs(fills) do
                    if
                        math.abs(call.x - rect.x) < 0.01
                        and math.abs(call.y - rect.y) < 0.01
                        and math.abs(call.w - rect.w) < 0.01
                    then
                        found = true
                    end
                end
                assert.is_true(found, "no tile for " .. slice.id)
                assert.is_true(Helper.hasIcon(world, "icon_" .. string.gsub(slice.id, "%.", "_")))
            end
        end)

        it("falls back to the id with underscores when a command is not registered", function()
            assert.equals("wheel_nothing", wheel:iconOf("wheel.nothing"))
        end)

        it("draws the words of the Strings table, never a raw id", function()
            draw()
            for _, slice in ipairs(wheel.sliceList) do
                assert.is_true(
                    labelDrawn(Taca.Strings.label("cmd." .. slice.id)),
                    "label of " .. slice.id
                )
            end
            for _, text in ipairs(Helper.texts(world)) do
                assert.is_nil(string.find(text, "cmd%.", 1))
                assert.is_nil(string.find(text, "ui%.", 1))
            end
            assert.is_true(Helper.hasText(world, Taca.Strings.label("ui.cancel")))
        end)

        it("has no scrim: the road stays visible", function()
            draw()
            local screenCovering = 0
            for _, call in ipairs(Helper.ops(world, "rect")) do
                if call.w >= 1920 and call.h >= 1080 then
                    screenCovering = screenCovering + 1
                end
            end
            assert.equals(0, screenCovering)
        end)

        it("keeps the same command in the same slice across ten openings (ACT-3)", function()
            local first = nil
            for _ = 1, 10 do
                services.overlays:close()
                services.overlays:open("wheel", {}, state)
                local ids = {}
                for index, slice in ipairs(wheel.sliceList) do
                    ids[index] = slice.id
                end
                draw()
                local rects = Helper.ops(world, "rect")
                local layout = {}
                for index, call in ipairs(rects) do
                    layout[index] = call.x .. "," .. call.y .. "," .. call.w
                end
                local snapshot = { ids = ids, layout = layout }
                if first == nil then
                    first = snapshot
                else
                    assert.same(first, snapshot)
                end
            end
            assert.equals("vehicle.stop", first.ids[1])
        end)

        it("opens the foot ring on foot", function()
            services.overlays:close()
            state = Helper.state(services, "foot")
            services.overlays:open("wheel", {}, state)
            assert.same(Taca.WheelConfig.ring("foot", 1), wheel.sliceList)
            assert.equals("foot.enter", wheel.sliceList[1].id)
            draw()
            for _, slice in ipairs(wheel.sliceList) do
                assert.is_true(labelDrawn(Taca.Strings.label("cmd." .. slice.id)))
            end
        end)
    end)

    describe("pointing", function()
        it("selects every slice by direction alone", function()
            for index = 1, #wheel.sliceList do
                pointAt(centreOf(index), 200)
                assert.equals(index, wheel.selected, "slice " .. index)
            end
        end)

        it("selects the same slice at a short and a long distance (ACT-2)", function()
            for index = 1, #wheel.sliceList do
                pointAt(centreOf(index), 100)
                local near = wheel.selected
                pointAt(centreOf(index), 400)
                assert.equals(near, wheel.selected)
                assert.equals(index, near)
            end
        end)

        it("selects nothing inside the dead zone", function()
            pointAt(centreOf(2), 10)
            assert.is_nil(wheel.selected)
            pointAt(centreOf(2), 80)
            assert.is_nil(wheel.selected)
        end)

        it("adds mouse steps to the pointer and keeps it within reach", function()
            openAndPoint(0, 0)
            world:setMouse(0, 100 / 1080)
            wheel:update(16, state)
            assert.equals(1, wheel.selected)
            world:setMouse(0, 100000 / 1080)
            wheel:update(16, state)
            draw()
            local dot = nil
            for _, call in ipairs(Helper.ops(world, "rect")) do
                if call.colour.r == Taca.Theme.COLOURS.focus.r and call.w < 30 then
                    dot = call
                end
            end
            local distance =
                math.sqrt((dot.x + dot.w / 2 - 960) ^ 2 + (dot.y + dot.h / 2 - 480) ^ 2)
            assert.is_true(distance <= 330 * 1.2 + 0.01)
        end)

        it("shows the selected slice as hovered and the hub as hovered when idle", function()
            local function tileOutlines()
                local found = {}
                for _, call in ipairs(Helper.ops(world, "frame")) do
                    if call.thickness == 6 then
                        found[#found + 1] = call
                    end
                end
                return found
            end
            draw()
            local hub = tileOutlines()
            assert.equals(1, #hub)
            assert.equals(960 - 90, hub[1].x)
            pointAt(centreOf(3), 200)
            draw()
            local frames = tileOutlines()
            assert.equals(1, #frames)
            local tiles = Taca.WheelLayout.tiles(960, 480, wheel.sliceList, 330, 160)
            local rect = tiles[3]
            local onThird = false
            for _, call in ipairs(frames) do
                if math.abs(call.x - rect.x) < 0.01 and math.abs(call.y - rect.y) < 0.01 then
                    onThird = true
                end
            end
            assert.is_true(onThird)
        end)
    end)

    describe("clicking", function()
        it("closes with no dispatch when the pointer is in the dead zone (ACT-2)", function()
            openAndPoint(0, 0)
            assert.is_true(services.overlays:click(5, 5, state))
            assert.is_nil(services.overlays:current())
            assert.same({}, services.sent)
        end)

        it("dispatches the chosen command once, from the wheel, after closing it", function()
            pointAt(centreOf(2), 200)
            services.overlays:click(1, 1, state)
            assert.equals(1, #services.sent)
            local sent = services.sent[1]
            assert.equals("work.start", sent.id)
            assert.equals("wheel", sent.source)
            assert.same({}, sent.args)
            assert.is_true(sent.wheelClosed)
            assert.is_nil(services.overlays:current())
        end)

        it("ignores the click position: the virtual pointer decides", function()
            pointAt(centreOf(1), 200)
            services.overlays:click(1900, 5, state)
            assert.equals("vehicle.stop", services.sent[1].id)
        end)

        it("keeps Stop straight down from the centre (CTL-3)", function()
            openAndPoint(0, 250)
            assert.equals(1, wheel.selected)
        end)

        it("does not dispatch an unavailable command and stays open", function()
            services.blocked["tool.lower"] = "no_tool"
            pointAt(centreOf(5), 200)
            services.overlays:click(1, 1, state)
            assert.same({}, services.sent)
            assert.equals("wheel", services.overlays:current())
        end)

        it("switches ring on More, stays open and keeps Stop in slice 1", function()
            local more = #wheel.sliceList
            assert.equals("wheel.more", wheel.sliceList[more].id)
            pointAt(centreOf(more), 200)
            services.overlays:click(1, 1, state)
            assert.equals(1, #services.sent)
            assert.equals("wheel.more", services.sent[1].id)
            assert.equals("wheel", services.sent[1].source)
            assert.equals("wheel", services.overlays:current())

            wheel:nextRing()
            assert.equals(2, wheel.ringIndex)
            assert.equals("vehicle.stop", wheel.sliceList[1].id)
            assert.equals(2, wheel.sliceList[1].weight)
            assert.equals("wheel.more", wheel.sliceList[#wheel.sliceList].id)
            assert.equals(more, wheel.selected)

            wheel:nextRing()
            assert.equals(1, wheel.ringIndex)
        end)
    end)

    describe("unavailable commands (ACT-3, ACT-4)", function()
        it("draws the slice dimmed and marked, in the same place", function()
            draw()
            local before = {}
            for index, call in ipairs(Helper.ops(world, "rect")) do
                before[index] = call.x .. "," .. call.y .. "," .. call.w
            end
            assert.is_false(Helper.hasIcon(world, "mark_disabled"))

            services.blocked["tool.lower"] = "no_tool"
            draw()
            local after = {}
            for index, call in ipairs(Helper.ops(world, "rect")) do
                after[index] = call.x .. "," .. call.y .. "," .. call.w
            end
            assert.same(before, after)
            assert.is_true(Helper.hasIcon(world, "mark_disabled"))
            assert.is_true(Helper.hasText(world, Taca.Strings.label("cmd.tool.lower")))
        end)

        it("says why in words on the hovered slice, on a backing panel", function()
            services.blocked["tool.lower"] = "no_tool"
            pointAt(centreOf(5), 200)
            draw()
            local reason = Taca.Strings.label("reason.no_tool")
            assert.is_true(Helper.hasText(world, reason))
            local line = nil
            for _, call in ipairs(Helper.ops(world, "text")) do
                if call.text == reason then
                    line = call
                end
            end
            local backed = false
            for _, call in ipairs(Helper.ops(world, "rect")) do
                if call.w == 640 and line.y >= call.y and line.y + line.size <= call.y + call.h then
                    backed = true
                end
            end
            assert.is_true(backed)
        end)

        it("names the hovered available command, and invites pointing when idle", function()
            draw()
            assert.is_true(Helper.hasText(world, Taca.Strings.label("ui.hint.wheel")))
            pointAt(centreOf(2), 200)
            draw()
            local count = 0
            for _, call in ipairs(Helper.ops(world, "text")) do
                if call.text == "Start work" then
                    count = count + 1
                end
            end
            assert.equals(2, count)
        end)
    end)

    describe("context", function()
        it("closes when the player leaves the vehicle", function()
            local foot = Helper.state(services, "foot")
            wheel:update(16, foot)
            assert.is_nil(services.overlays:current())
        end)

        it("stays open while the context holds", function()
            wheel:update(16, state)
            assert.equals("wheel", services.overlays:current())
        end)
    end)

    describe("reading aloud", function()
        it("describes the selected slice, nothing when idle", function()
            assert.is_nil(services.overlays:describeAt(0, 0))
            pointAt(centreOf(2), 200)
            assert.same({ stringId = "cmd.work.start" }, services.overlays:describeAt(0, 0))
        end)
    end)

    describe("scale (CFG-3)", function()
        it("keeps everything on screen at 160% in every pointing direction", function()
            services.settings.values["ui.scalePct"] = 160
            services.blocked["tool.lower"] = "no_tool"
            for angle = 0, 315, 45 do
                pointAt(angle, 1000)
                draw()
                local fits, call = Helper.onScreen(services.ports, world)
                assert.is_true(fits, "angle " .. angle .. " draws off screen")
                assert.is_nil(call)
            end
            openAndPoint(0, 0)
            draw()
            assert.is_true(Helper.onScreen(services.ports, world))
        end)

        it("keeps everything on screen at 160% on foot and on More", function()
            services.settings.values["ui.scalePct"] = 160
            wheel:nextRing()
            draw()
            assert.is_true(Helper.onScreen(services.ports, world))
            services.overlays:close()
            state = Helper.state(services, "foot")
            services.overlays:open("wheel", {}, state)
            draw()
            assert.is_true(Helper.onScreen(services.ports, world))
        end)

        it("draws larger at 160% than at 100%", function()
            draw()
            local small = Helper.ops(world, "rect")[1].w
            services.settings.values["ui.scalePct"] = 160
            draw()
            assert.is_true(Helper.ops(world, "rect")[1].w > small)
        end)

        it("does not move the wheel when the ring changes", function()
            draw()
            local first = Helper.ops(world, "rect")[1]
            wheel:nextRing()
            draw()
            local second = Helper.ops(world, "rect")[1]
            assert.equals(first.x, second.x)
            assert.equals(first.y, second.y)
        end)
    end)

    describe("labels and tiles", function()
        local function intersect(a, b)
            return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
        end

        local function everyRing(check)
            for _, context in ipairs({ "vehicle", "foot" }) do
                services.overlays:close()
                state = Helper.state(services, context)
                services.overlays:open("wheel", {}, state)
                for _ = 1, Taca.WheelConfig.ringCount(context) do
                    draw()
                    check(context)
                    wheel:nextRing()
                end
            end
        end

        for _, pct in ipairs({ 100, 130, 160 }) do
            it("draws every label of every ring whole at " .. pct .. "%", function()
                services.settings.values["ui.scalePct"] = pct
                everyRing(function()
                    for _, call in ipairs(Helper.ops(world, "text")) do
                        assert.is_nil(call.text:find("...", 1, true), call.text)
                    end
                    for _, slice in ipairs(wheel.sliceList) do
                        assert.is_true(labelDrawn(Taca.Strings.label("cmd." .. slice.id)), slice.id)
                    end
                end)
            end)

            it("keeps the tiles and the hub apart at " .. pct .. "%", function()
                services.settings.values["ui.scalePct"] = pct
                everyRing(function()
                    local colours = Taca.Theme.COLOURS
                    local tileColours = { colours.card, colours.cardHover, colours.cardDisabled }
                    local tiles = {}
                    for _, rect in ipairs(Helper.ops(world, "rect")) do
                        if Taca.Util.indexOf(tileColours, rect.colour) ~= nil then
                            tiles[#tiles + 1] = rect
                        end
                    end
                    assert.equals(#wheel.sliceList + 1, #tiles)
                    for first = 1, #tiles do
                        for second = first + 1, #tiles do
                            assert.is_false(intersect(tiles[first], tiles[second]))
                        end
                    end
                end)
            end)
        end
    end)
end)
