local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

describe("Overlays", function()
    local overlays, ports, world, modes, settings, trace

    local function view(name, usesCursor)
        return {
            usesCursor = usesCursor,
            onOpen = function(_, params)
                trace[#trace + 1] = name .. ":open:" .. tostring(params.page)
            end,
            onClose = function()
                trace[#trace + 1] = name .. ":close"
            end,
            click = function(_, x, y)
                trace[#trace + 1] = name .. ":click:" .. x .. "," .. y
            end,
            draw = function()
                trace[#trace + 1] = name .. ":draw"
            end,
        }
    end

    before_each(function()
        Load.upTo("ui")
        ports, world = FakePorts.new()
        modes = Taca.ModeMachine.new()
        settings = { values = { ["board.pause"] = true } }
        function settings:get(key)
            return self.values[key]
        end
        trace = {}
        overlays = Taca.Overlays.new({ ports = ports, modes = modes, settings = settings })
        overlays:register("board", view("board", true))
        overlays:register("wheel", view("wheel", false))
    end)

    it("opens a cursor overlay: shows the cursor, pauses, tells the mode machine", function()
        assert.is_true(overlays:open("board", { page = 2 }))
        assert.equals("board", overlays:current())
        assert.equals("board", modes:overlay())
        assert.is_true(world.cursor)
        assert.is_true(world.paused)
        assert.same({ "board:open:2" }, trace)
    end)

    it("closes it again: hides the cursor and undoes its own pause (BRD-7)", function()
        overlays:open("board")
        assert.is_true(overlays:close())
        assert.is_nil(overlays:current())
        assert.is_nil(modes:overlay())
        assert.is_false(world.cursor)
        assert.is_false(world.paused)
    end)

    it("leaves a pause the player made alone", function()
        world.paused = true
        overlays:open("board")
        overlays:close()
        assert.is_true(world.paused)
    end)

    it("does not pause when the setting is off", function()
        settings.values["board.pause"] = false
        overlays:open("board")
        assert.is_false(world.paused)
    end)

    it("opens the wheel without cursor or pause (ACT-6: the vehicle keeps going)", function()
        overlays:open("wheel")
        assert.is_false(world.cursor)
        assert.is_false(world.paused)
        assert.equals("wheel", modes:overlay())
    end)

    it("replaces one overlay with another, closing the first cleanly", function()
        overlays:open("board")
        overlays:open("wheel")
        assert.same({ "board:open:nil", "board:close", "wheel:open:nil" }, trace)
        assert.is_false(world.cursor)
        assert.is_false(world.paused)
        assert.equals("wheel", modes:overlay())
    end)

    it("toggles", function()
        overlays:toggle("wheel")
        assert.equals("wheel", overlays:current())
        overlays:toggle("wheel")
        assert.is_nil(overlays:current())
    end)

    it("refuses an unknown overlay and a close with nothing open", function()
        assert.same({ false, "not_found" }, { overlays:open("nope") })
        assert.same({ false, "already" }, { overlays:close() })
    end)

    it("takes every click while open and none while closed (ACT-6)", function()
        assert.is_false(overlays:click(10, 20, {}))
        overlays:open("wheel")
        assert.is_true(overlays:click(10, 20, {}))
        assert.equals("wheel:click:10,20", trace[#trace])
    end)

    it("survives a view that throws", function()
        overlays:register("resume", {
            usesCursor = true,
            draw = function()
                error("draw boom")
            end,
        })
        Load.captureLog("warn")
        overlays:open("resume")
        overlays:draw({})
        overlays:draw({})
        assert.equals("resume", overlays:current())
    end)
end)
