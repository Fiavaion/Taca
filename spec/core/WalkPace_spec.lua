local Load = require("spec.support.load")

describe("WalkPace", function()
    local pace

    before_each(function()
        Load.core()
        pace = Taca.WalkPace.new()
    end)

    local function snapshot()
        local forward, run = pace:output()
        return { pace:level(), forward, run, pace:name() }
    end

    it("starts stopped", function()
        assert.same({ 0, 0, false, "stop" }, snapshot())
    end)

    it("steps up through walk and run", function()
        pace:step(1)
        assert.same({ 1, 1, false, "walk" }, snapshot())
        pace:step(1)
        assert.same({ 2, 1, true, "run" }, snapshot())
    end)

    it("steps down into back", function()
        pace:step(-1)
        assert.same({ -1, -1, false, "back" }, snapshot())
    end)

    it("clamps at back and run", function()
        for _ = 1, 5 do
            pace:step(1)
        end
        assert.equals(2, pace:level())
        for _ = 1, 10 do
            pace:step(-1)
        end
        assert.equals(-1, pace:level())
    end)

    it("passes through stop in both directions", function()
        pace:step(1)
        pace:step(-1)
        assert.same({ 0, 0, false, "stop" }, snapshot())
        pace:step(-1)
        pace:step(1)
        assert.same({ 0, 0, false, "stop" }, snapshot())
    end)

    it("stop returns to zero from any level", function()
        pace:step(1)
        pace:step(1)
        pace:stop()
        assert.same({ 0, 0, false, "stop" }, snapshot())
        pace:step(-1)
        pace:stop()
        assert.equals(0, pace:level())
    end)

    it("ignores a zero delta and treats larger deltas as one step", function()
        pace:step(0)
        assert.equals(0, pace:level())
        pace:step(4)
        assert.equals(1, pace:level())
    end)
end)
