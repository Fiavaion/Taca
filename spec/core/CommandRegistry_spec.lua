local Load = require("spec.support.load")

describe("CommandRegistry", function()
    local reg, calls, logLines

    local function def(overrides)
        local base = {
            id = "vehicle.stop",
            group = "vehicle",
            icon = "stop",
            string = "cmd.vehicle.stop",
            context = "vehicle",
            run = function(_, args, ports)
                calls[#calls + 1] = { args = args, ports = ports }
                return true
            end,
        }
        for key, value in pairs(overrides or {}) do
            base[key] = value
        end
        return base
    end

    local function state(nowMs, context)
        return { nowMs = nowMs or 0, context = context or "vehicle" }
    end

    before_each(function()
        Load.core()
        logLines = Load.captureLog("debug")
        reg = Taca.CommandRegistry.new({ minIntervalMs = 250 })
        calls = {}
    end)

    describe("register", function()
        it("accepts a well-formed definition and lists it in order", function()
            assert.is_true(reg:register(def()))
            assert.is_true(reg:register(def({ id = "vehicle.lights" })))
            local list = reg:list()
            assert.equals(2, #list)
            assert.equals("vehicle.stop", list[1].id)
            assert.equals("vehicle.lights", list[2].id)
            assert.equals("vehicle.stop", reg:get("vehicle.stop").id)
        end)

        it("refuses duplicates and malformed definitions", function()
            assert.is_true(reg:register(def()))
            assert.same({ false, "duplicate" }, { reg:register(def()) })
            assert.same({ false, "id" }, { reg:register(def({ id = "" })) })
            assert.same({ false, "context" }, { reg:register(def({ id = "a", context = "menu" })) })
            assert.same({ false, "run" }, { reg:register(def({ id = "b", run = false })) })
            assert.same({ false, "canRun" }, { reg:register(def({ id = "c", canRun = 1 })) })
            assert.same(
                { false, "presentation" },
                { reg:register(def({ id = "d", icon = false })) }
            )
        end)
    end)

    describe("dispatch", function()
        it("runs a command and passes args and ports", function()
            reg.ports = { marker = true }
            reg:register(def())
            local result = reg:dispatch("vehicle.stop", state(1000), { a = 1 }, "wheel")
            assert.is_true(result.ok)
            assert.is_nil(result.reason)
            assert.equals("wheel", result.source)
            assert.equals(1000, result.nowMs)
            assert.equals(1, #calls)
            assert.equals(1, calls[1].args.a)
            assert.is_true(calls[1].ports.marker)
        end)

        it("gives run an empty args table when none is passed", function()
            reg:register(def())
            reg:dispatch("vehicle.stop", state(0))
            assert.same({}, calls[1].args)
        end)

        it("reports an unknown command", function()
            local result = reg:dispatch("nope", state(0))
            assert.is_false(result.ok)
            assert.equals("unknown_command", result.reason)
        end)

        it("refuses a command in the wrong context", function()
            reg:register(def())
            local result = reg:dispatch("vehicle.stop", state(0, "foot"))
            assert.equals("wrong_context", result.reason)
            assert.equals(0, #calls)
        end)

        it("runs an 'any' command in every context", function()
            reg:register(def({ id = "game.pause", context = "any" }))
            assert.is_true(reg:dispatch("game.pause", state(0, "foot")).ok)
            assert.is_true(reg:dispatch("game.pause", state(1000, "vehicle")).ok)
        end)

        it("returns the canRun reason and does not run", function()
            reg:register(def({
                canRun = function()
                    return false, "no_tool"
                end,
            }))
            local result = reg:dispatch("vehicle.stop", state(0))
            assert.equals("no_tool", result.reason)
            assert.equals(0, #calls)
        end)

        it("returns the run reason on failure, defaulting to failed", function()
            reg:register(def({
                run = function()
                    return false, "blocked"
                end,
            }))
            reg:register(def({
                id = "x",
                run = function()
                    return false
                end,
            }))
            assert.equals("blocked", reg:dispatch("vehicle.stop", state(0)).reason)
            assert.equals("failed", reg:dispatch("x", state(0)).reason)
        end)

        it("never throws: an error in run becomes engine_error and is logged (CMD-3)", function()
            reg:register(def({
                run = function()
                    error("boom")
                end,
            }))
            local result = reg:dispatch("vehicle.stop", state(0))
            assert.is_false(result.ok)
            assert.equals("engine_error", result.reason)
            assert.is_truthy(logLines[1]:find("%[Taca%] ERROR run vehicle.stop threw"))
        end)

        it("never throws: an error in canRun becomes engine_error", function()
            reg:register(def({
                canRun = function()
                    error("boom")
                end,
            }))
            assert.equals("engine_error", reg:dispatch("vehicle.stop", state(0)).reason)
            assert.equals(0, #calls)
        end)
    end)

    describe("rate limit (CMD-6)", function()
        it("filters a repeat inside the interval and accepts one after it", function()
            reg:register(def())
            assert.is_true(reg:dispatch("vehicle.stop", state(1000)).ok)
            assert.equals("too_soon", reg:dispatch("vehicle.stop", state(1249)).reason)
            assert.is_true(reg:dispatch("vehicle.stop", state(1250)).ok)
            assert.equals(2, #calls)
        end)

        it("is per command", function()
            reg:register(def())
            reg:register(def({ id = "vehicle.lights" }))
            assert.is_true(reg:dispatch("vehicle.stop", state(1000)).ok)
            assert.is_true(reg:dispatch("vehicle.lights", state(1001)).ok)
        end)

        it("counts only accepted dispatches", function()
            local allowed = false
            reg:register(def({
                canRun = function()
                    return allowed, "blocked"
                end,
            }))
            assert.equals("blocked", reg:dispatch("vehicle.stop", state(1000)).reason)
            allowed = true
            assert.is_true(reg:dispatch("vehicle.stop", state(1001)).ok)
        end)

        it("does not apply to repeatable commands", function()
            reg:register(def({ repeatable = true }))
            assert.is_true(reg:dispatch("vehicle.stop", state(1000)).ok)
            assert.is_true(reg:dispatch("vehicle.stop", state(1001)).ok)
        end)

        it("can be reconfigured", function()
            reg:register(def())
            reg:setMinInterval(1000)
            assert.is_true(reg:dispatch("vehicle.stop", state(0)).ok)
            assert.equals("too_soon", reg:dispatch("vehicle.stop", state(999)).reason)
        end)
    end)

    describe("canRun", function()
        it("checks context and the command's own test, but not the rate limit", function()
            reg:register(def())
            assert.is_true(reg:canRun("vehicle.stop", state(0)))
            assert.same(
                { false, "wrong_context" },
                { reg:canRun("vehicle.stop", state(0, "foot")) }
            )
            assert.same({ false, "unknown_command" }, { reg:canRun("nope", state(0)) })
            reg:dispatch("vehicle.stop", state(0))
            assert.is_true(reg:canRun("vehicle.stop", state(1)))
        end)
    end)

    describe("listeners", function()
        it("hear every result, including refusals", function()
            local heard = {}
            reg:onResult(function(result)
                heard[#heard + 1] = result
            end)
            reg:register(def())
            reg:dispatch("vehicle.stop", state(0))
            reg:dispatch("nope", state(0))
            assert.equals(2, #heard)
            assert.is_true(heard[1].ok)
            assert.equals("unknown_command", heard[2].reason)
        end)

        it("cannot break dispatch by throwing", function()
            reg:onResult(function()
                error("listener boom")
            end)
            reg:register(def())
            assert.is_true(reg:dispatch("vehicle.stop", state(0)).ok)
        end)
    end)
end)
