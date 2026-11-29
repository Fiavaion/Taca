-- The "All actions" screen (G3): reached from the Action Wheel, it puts every command that
-- has no slice or mouse button of its own one click away, in a fixed order.

local AppHelper = require("spec.app.app_helper")

describe("All actions screen", function()
    local ctx, world

    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({
            settings = options.settings,
            setup = function(w)
                world = w
                AppHelper.tractor(w, "t1")
                AppHelper.seeder(w, "t1")
                if options.setup ~= nil then
                    options.setup(w)
                end
            end,
        })
        ctx:frame()
    end

    local function inTractor(w)
        w:enter("t1")
    end

    local function open()
        ctx:openWheel()
        if world.current ~= nil then
            ctx:wheelPick("wheel.more")
        end
        ctx:wheelPick("game.actions")
        ctx:frame()
        assert.equals("actions", ctx:overlay())
    end

    local function shownIds()
        local ids = {}
        for _, target in ipairs(ctx:withPrefix("a:")) do
            ids[#ids + 1] = target.key:sub(3)
        end
        return ids
    end

    local function lineText()
        return ctx:buttonByKey("line").text
    end

    local function pointAt(key)
        local rect = ctx:buttonByKey(key).rect
        ctx.app:pointer(rect.x + rect.w / 2, rect.y + rect.h / 2)
        ctx:frame()
    end

    after_each(function()
        assert.same({}, ctx:badLogLines())
    end)

    describe("reach", function()
        it("opens from the wheel on foot with one pick", function()
            farm()
            open()
            assert.is_true(world.cursor)
        end)

        it("opens from the second ring in a vehicle", function()
            farm({ setup = inTractor })
            open()
        end)

        it("closes with Close and with the right button", function()
            farm()
            open()
            ctx:click("Close")
            assert.is_nil(ctx:overlay())
            -- past the repeat filter, which holds back a second press of the same button
            ctx:frames(30)
            open()
            ctx:press("look")
            assert.is_nil(ctx:overlay())
            assert.is_false(world.cursor)
        end)
    end)

    describe("layout (D11, CFG-3)", function()
        it("shows the commands in their fixed order, fifteen to a page", function()
            farm()
            open()
            local all = Taca.ActionsConfig.commandIds()
            local first = shownIds()
            assert.equals(15, #first)
            for index = 1, 15 do
                assert.equals(all[index], first[index])
            end
            ctx:click("More")
            local second = shownIds()
            assert.equals(#all - 15, #second)
            for index = 1, #second do
                assert.equals(all[15 + index], second[index])
            end
            ctx:click("More")
            assert.same(first, shownIds())
        end)

        it("keeps the same order in a vehicle and on foot", function()
            farm()
            open()
            local onFoot = shownIds()
            farm({ setup = inTractor })
            open()
            assert.same(onFoot, shownIds())
        end)

        it("gives every button an icon and at least 96 px of height", function()
            farm()
            open()
            for _, target in ipairs(ctx:withPrefix("a:")) do
                assert.is_true(target.rect.h >= 96, target.key)
                local def = ctx.app.services.registry:get(target.key:sub(3))
                assert.is_not_nil(ctx:iconInside(def.icon, target.rect), target.key)
            end
        end)

        for _, pct in ipairs({ 100, 130, 160 }) do
            it(
                "keeps every control on screen and every command in reach at " .. pct .. "%",
                function()
                    farm({ settings = { ["ui.scalePct"] = pct } })
                    open()
                    local seen = {}
                    local pages = 0
                    repeat
                        pages = pages + 1
                        for _, target in ipairs(ctx:targets()) do
                            local r = target.rect
                            assert.is_true(r.x >= 0 and r.y >= 0, target.key)
                            assert.is_true(r.x + r.w <= 1920 + 1e-6, target.key)
                            assert.is_true(r.y + r.h <= 1080 + 1e-6, target.key)
                        end
                        for _, id in ipairs(shownIds()) do
                            seen[id] = true
                        end
                        if ctx:button("More") ~= nil then
                            ctx:click("More")
                        end
                    until seen[shownIds()[1]] or pages > 30
                    for _, id in ipairs(Taca.ActionsConfig.commandIds()) do
                        assert.is_true(seen[id], id .. " not in reach at " .. pct .. "%")
                    end
                end
            )
        end
    end)

    describe("what cannot run now (ACT-3, ACT-4)", function()
        it("is dimmed in place and does nothing when clicked", function()
            farm()
            open()
            local target = ctx:buttonByKey("a:vehicle.cruise")
            assert.is_nil(target.action)
            ctx:clickTarget(target)
            assert.equals("actions", ctx:overlay())
        end)

        it("says why on the bottom line while the pointer is on it", function()
            farm()
            open()
            assert.equals("Point, then click", lineText())
            pointAt("a:vehicle.cruise")
            assert.equals("Not here", lineText())
            pointAt("a:fleet.picker")
            assert.equals("Vehicles", lineText())
        end)

        it("shows Save game as something this game cannot do", function()
            farm()
            open()
            ctx:click("More")
            assert.is_nil(ctx:buttonByKey("a:game.save").action)
            pointAt("a:game.save")
            assert.equals("Cannot do that", lineText())
        end)
    end)

    describe("running a command", function()
        it("opens the settings, which the mouse could not reach before", function()
            farm()
            open()
            ctx:click("More")
            ctx:click("Settings")
            assert.equals("settings", ctx:overlay())
            assert.is_true(world.cursor)
        end)

        it("runs a vehicle command and closes", function()
            farm({ setup = inTractor })
            open()
            ctx:click("Beacon")
            assert.is_nil(ctx:overlay())
            assert.is_true(world:vehicle().beaconOn)
            assert.is_false(world.cursor)
        end)

        it("gets the player out of the vehicle", function()
            farm({ setup = inTractor })
            open()
            ctx:click("Get out")
            assert.is_nil(world.current)
        end)

        it("opens the Farm Board from a vehicle without a side button", function()
            farm({ setup = inTractor })
            open()
            ctx:click("More")
            ctx:click("Farm Board")
            assert.equals("board", ctx:overlay())
        end)
    end)

    it("holds the speed setpoint while it is open (ACT-6)", function()
        farm({ setup = inTractor })
        ctx:press("faster")
        ctx:frames(3)
        local kph = ctx.app.services.speed:signedKph()
        open()
        ctx:press("faster")
        ctx:frame()
        assert.equals(kph, ctx.app.services.speed:signedKph())
    end)
end)
