-- InGameCheck: the scripted checks behind `tacaCheck`, run directly on the services.

local AppHelper = require("spec.app.app_helper")

describe("InGameCheck", function()
    local ctx

    local function farm(inVehicle)
        ctx = AppHelper.new({
            setup = function(w)
                AppHelper.tractor(w, "t1")
                AppHelper.seeder(w, "t1")
                if inVehicle then
                    w:enter("t1")
                end
            end,
        })
        ctx:frame()
    end

    local function run()
        return Taca.InGameCheck.run(ctx.app.services)
    end

    local function statusOf(summary, name)
        for _, result in ipairs(summary.results) do
            if result.name == name then
                return result.status, result.detail
            end
        end
        return nil
    end

    it("counts add up to the number of results", function()
        farm(true)
        local summary = run()
        assert.equals(#summary.results, summary.passed + summary.failed + summary.skipped)
        assert.equals(0, summary.failed)
    end)

    it("reports PASS for a good read and gives its detail", function()
        farm(true)
        local status, detail = statusOf(run(), "fleet.list")
        assert.equals("PASS", status)
        assert.equals("1 vehicles", detail)
    end)

    it("passes the wheel layout and the catalogue audit", function()
        farm(true)
        local summary = run()
        assert.equals("PASS", statusOf(summary, "wheel.layout"))
        assert.equals("PASS", statusOf(summary, "commands.audit"))
    end)

    it(
        "fails the catalogue audit, naming the problem, when a port breaks the safety scope",
        function()
            farm(true)
            ctx.ports.game.sellEverything = function() end
            local status, detail = statusOf(run(), "commands.audit")
            assert.equals("FAIL", status)
            assert.matches("game.sellEverything", detail, 1, true)
        end
    )

    it("reports SKIP on foot for everything that needs a vehicle", function()
        farm(false)
        local summary = run()
        for _, name in ipairs({ "vehicle.snapshot", "vehicle.lights", "vehicle.beacon" }) do
            assert.equals("SKIP", statusOf(summary, name), name)
        end
        assert.equals(0, summary.failed)
    end)

    it("reports FAIL for a port that throws, with the error as detail", function()
        farm(true)
        ctx.ports.animals.list = function()
            error("no pens")
        end
        local summary = run()
        local status, detail = statusOf(summary, "animals.list")
        assert.equals("FAIL", status)
        assert.matches("no pens", detail)
        assert.equals("PASS", statusOf(summary, "fields.list"))
    end)

    it("reports FAIL for fields.rules without a plough rule", function()
        farm(true)
        ctx.ports.fields.rules = function()
            return {}
        end
        assert.equals("FAIL", statusOf(run(), "fields.rules"))
    end)

    it("fails commands.canRun when a canRun throws", function()
        farm(true)
        ctx.app.services.registry:get("vehicle.lights").canRun = function()
            error("bad")
        end
        local status, detail = statusOf(run(), "commands.canRun")
        assert.equals("FAIL", status)
        assert.matches("vehicle.lights", detail)
    end)

    it("fails a switch that does not read back, and still checks the other", function()
        farm(true)
        ctx.ports.vehicle.setLights = function()
            return true
        end
        local summary = run()
        assert.equals("FAIL", statusOf(summary, "vehicle.lights"))
        assert.equals("PASS", statusOf(summary, "vehicle.beacon"))
    end)

    it("lines gives begin, one line per result, and the verdict", function()
        farm(true)
        local summary = run()
        local lines = Taca.InGameCheck.lines(summary)
        assert.equals(#summary.results + 2, #lines)
        assert.equals("check begin", lines[1])
        assert.equals(
            string.format(
                "check end: %d passed, %d failed, %d skipped",
                summary.passed,
                summary.failed,
                summary.skipped
            ),
            lines[#lines]
        )
        assert.equals("check clock.nowMs: PASS", lines[2])
    end)

    it("leaves the rate limit as it found it", function()
        farm(true)
        ctx.app.services.registry:setMinInterval(400)
        run()
        assert.equals(400, ctx.app.services.registry.minIntervalMs)
    end)
end)
