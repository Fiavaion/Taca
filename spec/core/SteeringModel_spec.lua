local Load = require("spec.support.load")

describe("SteeringModel", function()
    local steering

    before_each(function()
        Load.core()
        steering = Taca.SteeringModel.new()
    end)

    it("starts centred and exposes its defaults", function()
        assert.equals(0, steering:axis())
        assert.same(
            { sensitivity = 2.0, deadZone = 0.0004, speedReduce = 0.5, autoCentre = 0 },
            Taca.SteeringModel.DEFAULTS
        )
    end)

    describe("position-based steering (CTL-1)", function()
        it("moves right for positive dx and left for negative dx", function()
            assert.is_near(0.2, steering:update(0.1, 16, 0), 1e-9)
            assert.is_near(0.0, steering:update(-0.1, 16, 0), 1e-9)
            assert.is_near(-0.2, steering:update(-0.1, 16, 0), 1e-9)
        end)

        it("holds the axis when the mouse stops", function()
            steering:update(0.25, 16, 0)
            local held = steering:axis()
            for _ = 1, 100 do
                steering:update(0, 16, 0)
            end
            assert.equals(held, steering:axis())
        end)

        it("does not scale movement by frame time", function()
            local a = Taca.SteeringModel.new()
            local b = Taca.SteeringModel.new()
            assert.equals(a:update(0.1, 1, 0), b:update(0.1, 1000, 0))
        end)

        it("clamps at +1 and -1", function()
            assert.equals(1, steering:update(5, 16, 0))
            assert.equals(1, steering:update(0.5, 16, 0))
            assert.equals(-1, steering:update(-50, 16, 0))
        end)

        it("reset centres and set clamps", function()
            steering:set(0.4)
            assert.equals(0.4, steering:axis())
            steering:set(7)
            assert.equals(1, steering:axis())
            steering:set(-7)
            assert.equals(-1, steering:axis())
            steering:reset()
            assert.equals(0, steering:axis())
        end)
    end)

    describe("sensitivity (CTL-11)", function()
        it("scales the axis change per screen width of travel", function()
            assert.is_near(0.3, steering:update(0.1, 16, 0, { sensitivity = 3 }), 1e-9)
        end)

        it("uses the defaults for missing cfg fields", function()
            assert.is_near(0.2, steering:update(0.1, 16, 0, {}), 1e-9)
            local other = Taca.SteeringModel.new()
            assert.is_near(0.2, other:update(0.1, 16, 0, nil), 1e-9)
        end)
    end)

    describe("dead zone (CTL-11)", function()
        it("ignores movement exactly at the threshold", function()
            assert.equals(0, steering:update(0.0004, 16, 0))
            assert.equals(0, steering:update(-0.0004, 16, 0))
        end)

        it("responds to movement just above the threshold", function()
            assert.is_true(steering:update(0.00041, 16, 0) > 0)
        end)

        it("honours a custom dead zone", function()
            assert.equals(0, steering:update(0.01, 16, 0, { deadZone = 0.01 }))
            assert.is_true(steering:update(0.011, 16, 0, { deadZone = 0.01 }) > 0)
        end)

        it("does not count dead-zone movement as movement for auto-centre", function()
            steering:set(0.5)
            steering:update(0.0003, 1000, 0, { autoCentre = 0.1 })
            assert.is_near(0.4, steering:axis(), 1e-9)
        end)
    end)

    describe("speed-adaptive reduction (CTL-11)", function()
        local function gain(speed, cfg)
            local fresh = Taca.SteeringModel.new()
            return fresh:update(0.1, 16, speed, cfg) / 0.1 / 2.0
        end

        it("is full at 0 km/h", function()
            assert.is_near(1.0, gain(0), 1e-9)
        end)

        it("is halfway at 20 km/h with the default reduction", function()
            assert.is_near(0.75, gain(20), 1e-9)
        end)

        it("reaches the floor at 40 km/h and stays there at 80", function()
            assert.is_near(0.5, gain(40), 1e-9)
            assert.is_near(0.5, gain(80), 1e-9)
        end)

        it("uses absolute speed so reversing reduces too", function()
            assert.is_near(0.5, gain(-40), 1e-9)
            assert.is_near(0.75, gain(-20), 1e-9)
        end)

        it("honours speedReduce of 0 and 1", function()
            assert.is_near(1.0, gain(80, { speedReduce = 0 }), 1e-9)
            assert.is_near(0.0, gain(40, { speedReduce = 1 }), 1e-9)
            assert.is_near(0.5, gain(20, { speedReduce = 1 }), 1e-9)
        end)
    end)

    describe("auto-centre (CTL-11)", function()
        it("is off by default", function()
            steering:set(0.5)
            steering:update(0, 10000, 0)
            assert.equals(0.5, steering:axis())
        end)

        it("moves back toward zero at the configured rate per second", function()
            steering:set(0.5)
            assert.is_near(0.4, steering:update(0, 1000, 0, { autoCentre = 0.1 }), 1e-9)
            assert.is_near(0.35, steering:update(0, 500, 0, { autoCentre = 0.1 }), 1e-9)
            steering:set(-0.5)
            assert.is_near(-0.4, steering:update(0, 1000, 0, { autoCentre = 0.1 }), 1e-9)
        end)

        it("never overshoots zero", function()
            steering:set(0.05)
            assert.equals(0, steering:update(0, 1000, 0, { autoCentre = 5 }))
            steering:set(-0.05)
            assert.equals(0, steering:update(0, 1000, 0, { autoCentre = 5 }))
            assert.equals(0, steering:update(0, 1000, 0, { autoCentre = 5 }))
        end)

        it("does not act while the mouse is moving", function()
            steering:set(0.5)
            assert.is_near(
                0.7,
                steering:update(0.1, 1000, 0, { autoCentre = 1, speedReduce = 0 }),
                1e-9
            )
        end)
    end)

    it("never leaves [-1, 1] or produces NaN over 1000 pseudo-random updates", function()
        local state = 12345
        local function random()
            state = (state * 1103515245 + 12345) % 2147483648
            return state / 2147483648
        end
        local cfg = { sensitivity = 5, autoCentre = 0.7 }
        for _ = 1, 1000 do
            local dx = (random() - 0.5) * 0.4
            if random() < 0.3 then
                dx = 0
            end
            local axis = steering:update(dx, random() * 50, random() * 100 - 50, cfg)
            assert.is_true(axis == axis)
            assert.is_true(axis >= -1 and axis <= 1)
        end
    end)
end)
