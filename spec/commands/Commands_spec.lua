local Helper = require("spec.commands.helper")

describe("Commands", function()
    local h

    before_each(function()
        h = Helper.new()
    end)

    describe("registerAll", function()
        it("registers every file's commands and returns the count", function()
            assert.equals(#h.reg:list(), h.count)
            assert.is_true(h.count > 0)
        end)

        it("hands the registry its ports", function()
            assert.equals(h.ports, h.reg.ports)
        end)

        it("fails loudly, naming the command, when a definition is refused", function()
            local reg = Taca.CommandRegistry.new()
            reg:register({
                id = "vehicle.stop",
                icon = "stop",
                string = "cmd.vehicle.stop",
                context = "vehicle",
                run = function()
                    return true
                end,
            })
            local ok, problem = pcall(Taca.Commands.registerAll, reg, h.services)
            assert.is_false(ok)
            assert.is_truthy(tostring(problem):find("vehicle.stop refused: duplicate", 1, true))
        end)
    end)

    describe("audit", function()
        it("passes for the shipped catalogue and ports", function()
            local ok, problems = Taca.Commands.audit(h.reg, h.ports)
            assert.same({}, problems)
            assert.is_true(ok)
        end)

        local function register(id, stringId)
            h.reg:register({
                id = id,
                icon = "x",
                string = stringId or ("cmd." .. id),
                context = "any",
                run = function()
                    return true
                end,
            })
        end

        it("catches a command id with a forbidden word, in any case", function()
            register("shop.Sell.all", "cmd.game.save")
            local ok, problems = Taca.Commands.audit(h.reg, h.ports)
            assert.is_false(ok)
            assert.is_truthy(problems[1]:find("shop.Sell.all", 1, true))
        end)

        it("catches a port function with a forbidden word", function()
            h.ports.vehicle.resetVehicle = function() end
            local ok, problems = Taca.Commands.audit(h.reg, h.ports)
            assert.is_false(ok)
            assert.same({ "port vehicle.resetVehicle contains 'reset'" }, problems)
        end)

        it("catches a port group with a forbidden word", function()
            h.ports.shop = {}
            local _, problems = Taca.Commands.audit(h.reg, h.ports)
            assert.same({ "port group shop contains 'shop'" }, problems)
        end)

        it("catches a command without its cmd string", function()
            register("game.nothing")
            local _, problems = Taca.Commands.audit(h.reg, h.ports)
            assert.same({ "no string cmd.game.nothing" }, problems)
        end)

        it("catches a command whose string is not cmd.<id>", function()
            register("game.other", "cmd.game.save")
            local _, problems = Taca.Commands.audit(h.reg, h.ports)
            assert.same({ "command game.other uses string cmd.game.save" }, problems)
        end)

        it("catches a wheel slot or an All actions entry with no registered command", function()
            local reg = Taca.CommandRegistry.new()
            local ok, problems = Taca.Commands.audit(reg, h.ports)
            assert.is_false(ok)
            local expected = #Taca.WheelConfig.commandIds() + #Taca.ActionsConfig.commandIds()
            assert.equals(expected, #problems)
            assert.is_truthy(problems[1]:find("wheel command", 1, true))
            assert.is_truthy(problems[#problems]:find("All actions command", 1, true))
        end)

        it("lists the forbidden words of D14", function()
            assert.same(
                { "sell", "buy", "delete", "reset", "money", "shop", "destroy" },
                Taca.Commands.FORBIDDEN_WORDS
            )
        end)
    end)
end)
