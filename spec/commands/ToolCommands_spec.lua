local Helper = require("spec.commands.helper")

describe("ToolCommands", function()
    local h, world

    before_each(function()
        h = Helper.new()
        world = h.world
        h.tractor()
    end)

    local function expectFail(reason, result)
        assert.is_false(result.ok)
        assert.equals(reason, result.reason)
    end

    local function tool(id)
        return world:tool("t1", id)
    end

    local function seeder(def)
        local spec = { id = "s1", name = "Seeder", kind = "seeder", canFold = true }
        for key, value in pairs(def or {}) do
            spec[key] = value
        end
        return world:addTool("t1", spec)
    end

    local TOGGLES = {
        { id = "tool.lower", capability = "canLower", field = "lowered", port = "setLowered" },
        { id = "tool.fold", capability = "canFold", field = "unfolded", port = "setUnfolded" },
        { id = "tool.power", capability = "canPower", field = "on", port = "setOn" },
    }

    for _, case in ipairs(TOGGLES) do
        describe(case.id, function()
            it("toggles the selected tool", function()
                seeder()
                local before = tool("s1")[case.field]
                assert.is_true(h.run(case.id).ok)
                assert.equals(not before, tool("s1")[case.field])
                assert.is_true(h.run(case.id).ok)
                assert.equals(before, tool("s1")[case.field])
            end)

            it("names the selected tool to the port, never nil", function()
                seeder()
                h.run(case.id)
                assert.equals("s1", world:lastCall("tool." .. case.port)[2])
            end)

            it("forces a state with args.on and says already when it holds", function()
                seeder()
                assert.is_true(h.run(case.id, { on = true }).ok)
                assert.is_true(tool("s1")[case.field])
                expectFail("already", h.run(case.id, { on = true }))
                assert.is_true(h.run(case.id, { on = false }).ok)
                expectFail("already", h.run(case.id, { on = false }))
                assert.is_false(tool("s1")[case.field])
            end)

            it("acts on one tool by args.toolId", function()
                seeder()
                world:addTool("t1", { id = "x2", canFold = true, canLower = true, canPower = true })
                assert.is_true(h.run(case.id, { toolId = "x2", on = true }).ok)
                assert.is_true(tool("x2")[case.field])
                assert.equals("x2", world:lastCall("tool." .. case.port)[2])
            end)

            it("says not_found for a toolId that is not attached", function()
                seeder()
                expectFail("not_found", h.run(case.id, { toolId = "nope" }))
            end)

            it("acts on every capable tool with args.all", function()
                seeder()
                world:addTool("t1", { id = "x2", canFold = true })
                world:addTool("t1", {
                    id = "x3",
                    canLower = false,
                    canFold = false,
                    canPower = false,
                    [case.field] = false,
                })
                assert.is_true(h.run(case.id, { all = true, on = true }).ok)
                assert.equals("all", world:lastCall("tool." .. case.port)[2])
                assert.is_true(tool("s1")[case.field])
                assert.is_true(tool("x2")[case.field])
                assert.is_false(tool("x3")[case.field])
            end)

            it("with args.all says already only when every capable tool is there", function()
                seeder({ [case.field] = true })
                world:addTool("t1", { id = "x2", canFold = true, [case.field] = false })
                assert.is_true(h.run(case.id, { all = true, on = true }).ok)
                expectFail("already", h.run(case.id, { all = true, on = true }))
            end)

            it(
                "with args.all and no args.on brings every tool to the state not all have",
                function()
                    seeder({ [case.field] = true })
                    world:addTool("t1", { id = "x2", canFold = true, [case.field] = false })
                    assert.is_true(h.run(case.id, { all = true }).ok)
                    assert.is_true(tool("s1")[case.field])
                    assert.is_true(tool("x2")[case.field])
                    assert.is_true(h.run(case.id, { all = true }).ok)
                    assert.is_false(tool("s1")[case.field])
                    assert.is_false(tool("x2")[case.field])
                end
            )

            it("says no_tool with nothing attached", function()
                expectFail("no_tool", h.run(case.id))
                expectFail("no_tool", h.run(case.id, { all = true }))
            end)

            it("says no_tool when nothing is selected", function()
                seeder().selected = false
                expectFail("no_tool", h.run(case.id))
            end)

            it("is not supported when no attached tool can do it", function()
                world:addTool(
                    "t1",
                    { id = "w", canLower = false, canFold = false, canPower = false }
                )
                expectFail("not_supported", h.run(case.id))
                expectFail("not_supported", h.run(case.id, { all = true }))
            end)

            it("is not supported when the selected tool cannot do it", function()
                world:addTool(
                    "t1",
                    { id = "w", canLower = false, canFold = false, canPower = false }
                )
                seeder()
                expectFail("not_supported", h.run(case.id))
            end)

            it("passes on a refusal from the game", function()
                seeder()
                h.ports.tool[case.port] = function()
                    return false, "blocked"
                end
                expectFail("blocked", h.run(case.id, { on = true }))
            end)

            it("refuses while a tool is mid-fold", function()
                seeder({ folding = true })
                expectFail("busy", h.run(case.id, { on = true }))
            end)
        end)
    end

    describe("timing (CMD-4)", function()
        it("fold returns ok once the game accepted it; the fold finishes later", function()
            seeder()
            world.foldDelayMs = 3000
            assert.is_true(h.run("tool.fold", { on = true }).ok)
            assert.is_true(tool("s1").folding)
            assert.is_false(tool("s1").unfolded)
            world:advance(3000)
            assert.is_true(tool("s1").unfolded)
        end)

        it("lower returns ok without reading back, since lowering takes time", function()
            seeder()
            h.ignore("tool", "setLowered")
            assert.is_true(h.run("tool.lower", { on = true }).ok)
        end)

        it("power is read back and fails when the tool did not start", function()
            seeder()
            h.ignore("tool", "setOn")
            expectFail("failed", h.run("tool.power", { on = true }))
        end)

        it("power with args.all fails when any target did not start", function()
            seeder()
            world:addTool("t1", { id = "x2" })
            h.ports.tool.setOn = function()
                tool("s1").on = true
                return true
            end
            expectFail("failed", h.run("tool.power", { all = true, on = true }))
        end)

        it("power passes on a reason such as an empty seeder", function()
            seeder()
            world.blocked.power = "empty"
            expectFail("empty", h.run("tool.power", { on = true }))
        end)
    end)

    describe("tool.attach", function()
        it("attaches what is in range", function()
            world:vehicle().attachTarget = { id = "p1", name = "Plough", kind = "plough" }
            assert.is_true(h.run("tool.attach").ok)
            assert.is_not_nil(tool("p1"))
            assert.is_nil(world:vehicle().attachTarget)
        end)

        it("detaches the selected tool when nothing is in range", function()
            seeder()
            assert.is_true(h.run("tool.attach").ok)
            assert.same({}, world:vehicle().tools)
        end)

        it("detaches with args.detach even when something is in range", function()
            seeder()
            world:vehicle().attachTarget = { id = "p1", name = "Plough" }
            assert.is_true(h.run("tool.attach", { detach = true }).ok)
            assert.same({}, world:vehicle().tools)
            assert.is_not_nil(world:vehicle().attachTarget)
        end)

        it("says nothing_in_range with nothing near and nothing attached", function()
            expectFail("nothing_in_range", h.run("tool.attach"))
        end)

        it("says no_tool when told to detach with nothing attached", function()
            world:vehicle().attachTarget = { id = "p1", name = "Plough" }
            expectFail("no_tool", h.run("tool.attach", { detach = true }))
        end)

        it("refuses to detach a lowered, running tool", function()
            seeder({ lowered = true, on = true, unfolded = true })
            expectFail("blocked", h.run("tool.attach"))
            expectFail("blocked", h.run("tool.attach", { detach = true }))
            assert.is_not_nil(tool("s1"))
        end)

        it("still attaches when the selected tool is lowered and running", function()
            seeder({ lowered = true, on = true, unfolded = true })
            world:vehicle().attachTarget = { id = "p1", name = "Plough" }
            assert.is_true(h.run("tool.attach").ok)
            assert.is_not_nil(tool("p1"))
        end)

        it("detaches a lowered tool that is off, and a running one that is raised", function()
            seeder({ lowered = true })
            assert.is_true(h.run("tool.attach").ok)
            seeder({ id = "s2", on = true })
            assert.is_true(h.run("tool.attach").ok)
        end)

        it("fails when the game did not attach or detach (CMD-4)", function()
            world:vehicle().attachTarget = { id = "p1", name = "Plough" }
            h.ignore("tool", "attachNearest")
            expectFail("failed", h.run("tool.attach"))
            seeder()
            h.ignore("tool", "detachSelected")
            expectFail("failed", h.run("tool.attach", { detach = true }))
        end)

        it("passes on the port's reason", function()
            world:vehicle().attachTarget = { id = "p1", name = "Plough" }
            h.ports.tool.attachNearest = function()
                return false, "blocked"
            end
            expectFail("blocked", h.run("tool.attach"))
        end)
    end)

    local ACTIONS = {
        { id = "tool.unload", capability = "canTip", field = "tipping", port = "toggleTip" },
        { id = "tool.pipe", capability = "hasPipe", field = "pipeOut", port = "togglePipe" },
        { id = "tool.cover", capability = "hasCover", field = "coverOpen", port = "toggleCover" },
    }

    for _, case in ipairs(ACTIONS) do
        describe(case.id, function()
            before_each(function()
                world:addTool("t1", { id = "w", kind = "trailer", [case.capability] = true })
            end)

            it("toggles through the game's action", function()
                assert.is_true(h.run(case.id).ok)
                assert.is_true(tool("w")[case.field])
                assert.is_true(h.run(case.id).ok)
                assert.is_false(tool("w")[case.field])
            end)

            it("forces a state and says already when it holds", function()
                expectFail("already", h.run(case.id, { on = false }))
                assert.is_true(h.run(case.id, { on = true }).ok)
                expectFail("already", h.run(case.id, { on = true }))
                assert.is_true(tool("w")[case.field])
            end)

            it("passes on the port's reason", function()
                h.ports.tool[case.port] = function()
                    return false, "blocked"
                end
                expectFail("blocked", h.run(case.id))
            end)
        end)

        describe(case.id .. " without a capable tool", function()
            it("says no_tool with nothing attached", function()
                expectFail("no_tool", h.run(case.id))
            end)

            it("is not supported when no tool has it", function()
                seeder()
                expectFail("not_supported", h.run(case.id))
            end)
        end)
    end

    describe("tool.next", function()
        it("selects the next tool, read back", function()
            seeder()
            world:addTool("t1", { id = "x2" })
            assert.is_true(h.run("tool.next").ok)
            assert.is_true(tool("x2").selected)
            assert.is_false(tool("s1").selected)
            assert.is_true(h.run("tool.next").ok)
            assert.is_true(tool("s1").selected)
        end)

        it("says no_tool with nothing attached and already with one tool", function()
            expectFail("no_tool", h.run("tool.next"))
            seeder()
            expectFail("already", h.run("tool.next"))
        end)

        it("fails when the selection did not move", function()
            seeder()
            world:addTool("t1", { id = "x2" })
            h.ignore("tool", "selectNext")
            expectFail("failed", h.run("tool.next"))
        end)

        it("passes on the port's reason", function()
            seeder().selected = false
            world:addTool("t1", { id = "x2" })
            expectFail("no_tool", h.run("tool.next"))
        end)
    end)

    it("every tool command is a vehicle command", function()
        world:leave()
        for _, id in ipairs({ "tool.lower", "tool.fold", "tool.power", "tool.attach", "tool.next" }) do
            expectFail("wrong_context", h.run(id))
        end
    end)
end)
