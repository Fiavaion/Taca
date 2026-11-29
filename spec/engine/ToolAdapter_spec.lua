local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Tools = require("spec.support.engine.tools")

describe("ToolAdapter", function()
    local engine, ports, tractor

    local function describeTools()
        return Taca.ToolAdapter.describe(engine, tractor)
    end

    local function toolById(id)
        for _, tool in ipairs(describeTools().tools) do
            if tool.id == id then
                return tool
            end
        end
        return nil
    end

    local function seeder(def)
        def = def or {}
        local tool = Tools.implement({
            id = def.id or "seeder",
            name = "Seeder",
            specs = { "spec_sowingMachine" },
            speedLimit = 15,
        })
        Tools.withFold(tool, def.fold)
        Tools.withPower(tool)
        return tool
    end

    local function plough(id)
        return Tools.implement({ id = id or "plough", name = "Plough", specs = { "spec_plow" } })
    end

    local function trailer(id)
        local tool = Tools.implement({
            id = id or "trailer",
            name = "Trailer",
            specs = { "spec_trailer" },
            allowsLowering = false,
        })
        Tools.withTrailer(tool)
        Tools.withCover(tool)
        return tool
    end

    before_each(function()
        Load.groups({ "core", "engine" })
        FakeEngine.install()
        Tools.install(FakeEngine)
        engine = Taca.Engine.new()
        ports = Taca.ToolAdapter.new(engine)
        tractor = Tools.tractor({ id = "t1", name = "Fendt 942" })
        FakeEngine.enter(tractor)
    end)

    after_each(FakeEngine.uninstall)

    describe("new", function()
        it(
            "returns the tool group and the tool-mode half of the vehicle group, no lifecycle",
            function()
                local groups, lifecycle = Taca.ToolAdapter.new(engine)
                assert.is_nil(lifecycle)
                for _, name in ipairs({
                    "setLowered",
                    "setUnfolded",
                    "setOn",
                    "attachNearest",
                    "detachSelected",
                    "selectNext",
                    "toggleTip",
                    "togglePipe",
                    "toggleCover",
                }) do
                    assert.equals("function", type(groups.tool[name]), name)
                end
                assert.equals("function", type(groups.vehicle.setToolAxes))
                assert.equals("function", type(groups.vehicle.toolAxisPairs))
            end
        )
    end)

    describe("describe", function()
        it("lists nothing for a tractor with nothing attached", function()
            assert.same({ tools = {}, attachTarget = nil, hasToolAxes = false }, describeTools())
            assert.same(
                { tools = {}, attachTarget = nil, hasToolAxes = false },
                Taca.ToolAdapter.describe(engine, nil)
            )
        end)

        it("describes a folding seeder", function()
            Tools.attach(tractor, seeder())
            local tools = describeTools().tools
            assert.equals(1, #tools)
            assert.same({
                id = "seeder",
                name = "Seeder",
                selected = true,
                kind = "seeder",
                canLower = true,
                lowered = false,
                canFold = true,
                unfolded = false,
                folding = false,
                canPower = true,
                on = false,
                canTip = false,
                tipping = nil,
                hasPipe = false,
                pipeOut = nil,
                hasCover = false,
                coverOpen = nil,
                workKph = 15,
            }, tools[1])
        end)

        it("describes a plough: it lowers but neither folds nor turns on", function()
            Tools.attach(tractor, plough())
            local tool = describeTools().tools[1]
            assert.equals("plough", tool.kind)
            assert.is_true(tool.canLower)
            assert.is_false(tool.canFold)
            assert.is_nil(tool.unfolded)
            assert.is_false(tool.canPower)
            assert.is_nil(tool.on)
            assert.is_nil(tool.workKph)
        end)

        it("describes a trailer: it tips and has a cover", function()
            Tools.attach(tractor, trailer(), { allowsLowering = false })
            local tool = describeTools().tools[1]
            assert.equals("trailer", tool.kind)
            assert.is_false(tool.canLower)
            assert.is_true(tool.canTip)
            assert.is_false(tool.tipping)
            assert.is_true(tool.hasCover)
            assert.is_false(tool.coverOpen)
        end)

        it(
            "lists a combine itself before its header, because the pipe is on the combine",
            function()
                local combine =
                    Tools.tractor({ id = "c1", name = "Combine", specs = { "spec_combine" } })
                Tools.withPipe(combine)
                Tools.withPower(combine)
                local header =
                    Tools.implement({ id = "h1", name = "Header", specs = { "spec_cutter" } })
                Tools.withHeightControl(header)
                Tools.withPower(header, { byAttacher = true })
                Tools.attach(combine, header, { allowsLowering = false })
                FakeEngine.enter(combine)
                local tools = Taca.ToolAdapter.describe(engine, combine).tools
                assert.equals(2, #tools)
                assert.equals("c1", tools[1].id)
                assert.equals("other", tools[1].kind)
                assert.is_true(tools[1].hasPipe)
                assert.is_false(tools[1].pipeOut)
                assert.is_true(tools[1].canPower)
                assert.is_true(tools[1].selected)
                assert.equals("h1", tools[2].id)
                assert.equals("header", tools[2].kind)
                assert.is_true(tools[2].canLower)
                assert.is_false(tools[2].lowered)
                assert.is_false(tools[2].canPower)
            end
        )

        it("describes a front loader as a loader with tool axes", function()
            local loader = Tools.implement({ id = "fl", name = "Loader" })
            Tools.withMovingTools(loader, {
                { axis = "AXIS_FRONTLOADER_ARM" },
                { axis = "AXIS_FRONTLOADER_TOOL" },
            })
            Tools.attach(tractor, loader, { jointType = "frontloader", allowsLowering = false })
            local described = describeTools()
            assert.equals("loader", described.tools[1].kind)
            assert.is_true(described.hasToolAxes)
            assert.equals(1, ports.vehicle.toolAxisPairs())
        end)

        it("follows a trailer behind a trailer, in attach order", function()
            local first = Tools.makeAttacher(trailer("tr1"))
            Tools.attach(tractor, first, { allowsLowering = false })
            Tools.attach(first, trailer("tr2"), { allowsLowering = false })
            local tools = describeTools().tools
            assert.equals(2, #tools)
            assert.equals("tr1", tools[1].id)
            assert.equals("tr2", tools[2].id)
        end)

        it("names the implement in attach range", function()
            local spare = plough("p2")
            spare.fullName = "Spare plough"
            Tools.inRange(tractor, spare)
            assert.same({ name = "Spare plough" }, describeTools().attachTarget)
        end)

        it("reads a fact it cannot get as nil, not a guess", function()
            local tool = seeder()
            tool.getIsTurnedOn = nil
            tool.getIsUnfolded = nil
            Tools.attach(tractor, tool)
            local described = toolById("seeder")
            assert.is_true(described.canPower)
            assert.is_nil(described.on)
            assert.is_nil(described.unfolded)
        end)

        it("reports a fold in motion as folding", function()
            Tools.attach(tractor, seeder())
            assert.is_true(ports.tool.setUnfolded("seeder", true))
            Tools.advance(500)
            local tool = toolById("seeder")
            assert.is_true(tool.folding)
            assert.is_false(tool.unfolded)
        end)
    end)

    describe("tool.setLowered", function()
        it("lowers the selected tool through its attacher joint and reads it back", function()
            Tools.attach(tractor, plough())
            assert.same({ true }, { ports.tool.setLowered(nil, true) })
            assert.is_true(toolById("plough").lowered)
            assert.same({ true }, { ports.tool.setLowered(nil, false) })
            assert.is_false(toolById("plough").lowered)
        end)

        it("lowers every tool that can with 'all', and one tool by id", function()
            Tools.attach(tractor, plough("p1"))
            Tools.attach(tractor, plough("p2"))
            assert.is_true(ports.tool.setLowered("all", true))
            assert.is_true(toolById("p1").lowered)
            assert.is_true(toolById("p2").lowered)
            assert.is_true(ports.tool.setLowered("p2", false))
            assert.is_true(toolById("p1").lowered)
            assert.is_false(toolById("p2").lowered)
        end)

        it("says not_supported for a tool with nothing to lower (needsLowering false)", function()
            local weight = Tools.implement({ id = "w", name = "Weight", needsLowering = false })
            Tools.attach(tractor, weight)
            assert.is_false(toolById("w").canLower)
            assert.same({ false, "not_supported" }, { ports.tool.setLowered("w", true) })
        end)

        it("says blocked when the game will not lower now", function()
            local tool = plough()
            tool.loweringBlocked = true
            Tools.attach(tractor, tool)
            assert.same({ false, "blocked" }, { ports.tool.setLowered(nil, true) })
        end)

        it("does not press the lower key past the game's refusal (a folded seeder)", function()
            local tool = seeder()
            tool.loweringBlocked = true
            Tools.attach(tractor, tool)
            FakeEngine.action("LOWER_IMPLEMENT", tool)
            assert.same({ false, "blocked" }, { ports.tool.setLowered(nil, true) })
            assert.equals(0, #FakeEngine.actions.LOWER_IMPLEMENT)
        end)

        it("lowers a header by attacher joint control", function()
            local header =
                Tools.implement({ id = "h1", name = "Header", specs = { "spec_cutter" } })
            Tools.withHeightControl(header)
            Tools.attach(tractor, header, { allowsLowering = false })
            assert.is_true(ports.tool.setLowered("h1", true))
            assert.is_true(toolById("h1").lowered)
            assert.is_true(ports.tool.setLowered("h1", true))
            assert.is_true(toolById("h1").lowered)
        end)

        it(
            "falls back to the game's lower key for the selected tool the direct call misses",
            function()
                local tool = plough()
                tool.ignoresLowerAll = true
                Tools.attach(tractor, tool)
                FakeEngine.action("LOWER_IMPLEMENT", tool)
                assert.is_true(ports.tool.setLowered(nil, true))
                assert.equals(1, #FakeEngine.actions.LOWER_IMPLEMENT)
                assert.equals(tool, FakeEngine.actions.LOWER_IMPLEMENT[1].target)
            end
        )

        it("does not press the lower key for a tool that is not selected", function()
            Tools.attach(tractor, plough("p1"))
            local other = plough("p2")
            other.ignoresLowerAll = true
            Tools.attach(tractor, other)
            Tools.select(tractor, tractor)
            FakeEngine.action("LOWER_IMPLEMENT", other)
            assert.same({ false, "blocked" }, { ports.tool.setLowered("p2", true) })
            assert.equals(0, #FakeEngine.actions.LOWER_IMPLEMENT)
        end)

        it("lowers a self-propelled machine's own pickup", function()
            local baler = Tools.tractor({ id = "b1", name = "Baler", specs = { "spec_baler" } })
            Tools.withPickup(baler)
            FakeEngine.enter(baler)
            assert.is_true(ports.tool.setLowered("b1", true))
            assert.is_true(baler.spec_pickup.isLowered)
        end)
    end)

    describe("tool.setUnfolded", function()
        it("unfolds into working position once the animation has run", function()
            Tools.attach(tractor, seeder())
            assert.is_true(ports.tool.setUnfolded(nil, true))
            Tools.advance(2000)
            local tool = toolById("seeder")
            assert.is_true(tool.unfolded)
            assert.is_false(tool.folding)
            assert.is_true(ports.tool.setUnfolded(nil, false))
            Tools.advance(2000)
            assert.is_false(toolById("seeder").unfolded)
        end)

        it("ends ready for work on a tool whose fold direction is inverted", function()
            local tool = seeder({ fold = { turnOnFoldDirection = -1 } })
            Tools.attach(tractor, tool)
            assert.equals(1, tool.spec_foldable.foldAnimTime)
            assert.is_false(toolById("seeder").unfolded)
            assert.is_true(ports.tool.setUnfolded("seeder", true))
            Tools.advance(2000)
            assert.equals(0, tool.spec_foldable.foldAnimTime)
            assert.is_true(toolById("seeder").unfolded)
        end)

        it("does nothing when already heading where it is asked to go", function()
            local tool = seeder()
            Tools.attach(tractor, tool)
            assert.is_true(ports.tool.setUnfolded(nil, true))
            local calls = 0
            local original = tool.setFoldState
            tool.setFoldState = function(...)
                calls = calls + 1
                return original(...)
            end
            assert.is_true(ports.tool.setUnfolded(nil, true))
            assert.equals(0, calls)
        end)

        it("says blocked when folding is not allowed now", function()
            Tools.attach(tractor, seeder({ fold = { allowed = false } }))
            assert.same({ false, "blocked" }, { ports.tool.setUnfolded(nil, true) })
        end)

        it("says not_supported for a tool that does not fold", function()
            Tools.attach(tractor, plough())
            assert.same({ false, "not_supported" }, { ports.tool.setUnfolded(nil, true) })
        end)

        it("lifts the hitch of a fold-middle tool when folding it", function()
            local tool = seeder({ fold = { foldMiddleAnimTime = 0.8, unfolded = true } })
            Tools.attach(tractor, tool)
            assert.is_true(ports.tool.setLowered("seeder", true))
            assert.is_true(tractor.spec_attacherJoints.attacherJoints[1].moveDown)
            assert.is_true(ports.tool.setUnfolded("seeder", false))
            assert.is_false(tractor.spec_attacherJoints.attacherJoints[1].moveDown)
        end)
    end)

    describe("tool.setOn", function()
        it("turns an unfolded seeder on and off", function()
            Tools.attach(tractor, seeder({ fold = { unfolded = true } }))
            assert.is_true(ports.tool.setOn(nil, true))
            assert.is_true(toolById("seeder").on)
            assert.is_true(ports.tool.setOn(nil, false))
            assert.is_false(toolById("seeder").on)
        end)

        it("says empty for a sprayer with nothing in the tank", function()
            local sprayer = Tools.implement({ id = "sp", name = "Sprayer" })
            Tools.withSprayer(sprayer, { level = 0 })
            Tools.withPower(sprayer)
            Tools.attach(tractor, sprayer)
            assert.equals("sprayer", toolById("sp").kind)
            assert.same({ false, "empty" }, { ports.tool.setOn("sp", true) })
        end)

        it("says engine_off when the tractor gives no power", function()
            tractor.powered = false
            Tools.attach(tractor, seeder({ fold = { unfolded = true } }))
            assert.same({ false, "engine_off" }, { ports.tool.setOn(nil, true) })
        end)

        it("says blocked when the game refuses (a folded seeder)", function()
            Tools.attach(tractor, seeder())
            assert.same({ false, "blocked" }, { ports.tool.setOn(nil, true) })
        end)
    end)

    describe("sprayer kinds", function()
        local function kindOf(opts)
            local tool = Tools.implement({ id = "k", name = "Tool" })
            Tools.withSprayer(tool, opts)
            Tools.attach(tractor, tool)
            return toolById("k").kind
        end

        it("names a tool that takes herbicide a sprayer", function()
            assert.equals("sprayer", kindOf({ takes = { "HERBICIDE" } }))
        end)

        it("names a tool that takes lime a spreader", function()
            assert.equals("spreader", kindOf({ takes = { "LIME" } }))
        end)

        it("names a manure spreader a fertiliser tool", function()
            assert.equals("fertiliser", kindOf({ manure = true, takes = {} }))
        end)

        it("names a slurry tanker a fertiliser tool", function()
            assert.equals("fertiliser", kindOf({ slurry = true, takes = {} }))
        end)

        it("names a tool that takes neither lime nor herbicide a fertiliser tool", function()
            assert.equals("fertiliser", kindOf({ takes = {} }))
        end)

        it("names it a fertiliser tool when the game has no fill type table", function()
            FillType = nil
            assert.equals("fertiliser", kindOf({ takes = {} }))
        end)

        it("names it a fertiliser tool when the tank cannot be asked", function()
            local tool = Tools.implement({ id = "k", name = "Tool" })
            Tools.withSprayer(tool, { takes = { "LIME" } })
            tool.getFillUnitSupportsFillType = nil
            Tools.attach(tractor, tool)
            assert.equals("fertiliser", toolById("k").kind)
        end)
    end)

    describe("tool.attachNearest", function()
        it("says nothing_in_range when nothing is in range", function()
            assert.same({ false, "nothing_in_range" }, { ports.tool.attachNearest() })
        end)

        it("attaches the implement in range", function()
            Tools.inRange(tractor, plough("p9"))
            assert.is_true(ports.tool.attachNearest())
            assert.is_not_nil(toolById("p9"))
            assert.is_nil(describeTools().attachTarget)
        end)

        it("says blocked when the game will not attach it", function()
            local spare = plough("p9")
            spare.spec_attachable.attachAllowed = false
            Tools.inRange(tractor, spare)
            assert.same({ false, "blocked" }, { ports.tool.attachNearest() })
        end)
    end)

    describe("tool.detachSelected", function()
        it("detaches the selected tool", function()
            Tools.attach(tractor, plough())
            assert.is_true(ports.tool.detachSelected())
            assert.same({}, describeTools().tools)
        end)

        it("says no_tool with nothing attached", function()
            assert.same({ false, "no_tool" }, { ports.tool.detachSelected() })
        end)

        it("says blocked when the game will not detach it", function()
            local tool = plough()
            tool.spec_attachable.detachAllowed = false
            Tools.attach(tractor, tool)
            assert.same({ false, "blocked" }, { ports.tool.detachSelected() })
        end)

        it("says not_supported when the selection is the driven machine itself", function()
            local combine = Tools.tractor({ id = "c1", name = "Combine" })
            Tools.withPipe(combine)
            FakeEngine.enter(combine)
            assert.same({ false, "not_supported" }, { ports.tool.detachSelected() })
        end)
    end)

    describe("tool.selectNext", function()
        it("steps the game's selection the way its own key does", function()
            Tools.attach(tractor, plough("p1"))
            Tools.attach(tractor, plough("p2"))
            Tools.select(tractor, tractor)
            assert.is_true(ports.tool.selectNext())
            assert.is_true(toolById("p1").selected)
            assert.is_true(ports.tool.selectNext())
            assert.is_false(toolById("p1").selected)
            assert.is_true(toolById("p2").selected)
        end)

        it("says no_tool with nothing attached", function()
            assert.same({ false, "no_tool" }, { ports.tool.selectNext() })
        end)
    end)

    describe("toggles", function()
        it("tips a trailer and stops it again", function()
            Tools.attach(tractor, trailer(), { allowsLowering = false })
            assert.is_true(ports.tool.toggleTip())
            assert.is_true(toolById("trailer").tipping)
            assert.is_true(ports.tool.toggleTip())
            assert.is_false(toolById("trailer").tipping)
        end)

        it("opens and closes a cover", function()
            Tools.attach(tractor, trailer(), { allowsLowering = false })
            assert.is_true(ports.tool.toggleCover())
            assert.is_true(toolById("trailer").coverOpen)
            assert.is_true(ports.tool.toggleCover())
            assert.is_false(toolById("trailer").coverOpen)
        end)

        it("swings a combine's pipe out and back", function()
            local combine = Tools.tractor({ id = "c1", name = "Combine" })
            Tools.withPipe(combine)
            FakeEngine.enter(combine)
            assert.is_true(ports.tool.togglePipe())
            assert.is_true(Taca.ToolAdapter.describe(engine, combine).tools[1].pipeOut)
            assert.is_true(ports.tool.togglePipe())
            assert.is_false(Taca.ToolAdapter.describe(engine, combine).tools[1].pipeOut)
        end)

        it("uses the first tool that can when the selected one cannot", function()
            Tools.attach(tractor, plough())
            Tools.attach(tractor, trailer(), { allowsLowering = false })
            Tools.select(tractor, tractor.spec_attacherJoints.attachedImplements[1].object)
            assert.is_true(ports.tool.toggleTip())
            assert.is_true(toolById("trailer").tipping)
        end)

        it("says blocked when the state does not change", function()
            local combine = Tools.tractor({ id = "c1", name = "Combine" })
            Tools.withPipe(combine)
            combine.spec_pipe.isStateChangeAllowed = false
            FakeEngine.enter(combine)
            assert.same({ false, "blocked" }, { ports.tool.togglePipe() })
        end)

        it("says not_supported when no tool has the function", function()
            Tools.attach(tractor, plough())
            assert.same({ false, "not_supported" }, { ports.tool.toggleTip() })
            assert.same({ false, "not_supported" }, { ports.tool.togglePipe() })
            assert.same({ false, "not_supported" }, { ports.tool.toggleCover() })
        end)
    end)

    describe("tool axes", function()
        local loader

        before_each(function()
            loader = Tools.implement({ id = "fl", name = "Loader" })
            Tools.withMovingTools(loader, {
                { axis = "AXIS_FRONTLOADER_ARM" },
                { axis = "AXIS_FRONTLOADER_TOOL", invertAxis = true },
                { axis = "AXIS_FRONTLOADER_ARM2" },
            })
            Tools.attach(tractor, loader, { jointType = "frontloader", allowsLowering = false })
        end)

        it("counts pairs, rounding an odd axis up", function()
            assert.equals(2, ports.vehicle.toolAxisPairs())
        end)

        it(
            "drives the chosen pair through the game's axis handler: y the first, x the second",
            function()
                assert.is_true(ports.vehicle.setToolAxes(0.5, -0.25, 1))
                local tools = loader.spec_cylindered.movingTools
                assert.equals(-0.25, tools[1].move)
                assert.equals(-0.5, tools[2].move)
                assert.equals(0, tools[3].move)
                assert.is_true(ports.vehicle.setToolAxes(0.5, 0.75, 2))
                assert.equals(0, tools[1].move)
                assert.equals(0, tools[2].move)
                assert.equals(0.75, tools[3].move)
            end
        )

        it("stops every axis on (0, 0)", function()
            ports.vehicle.setToolAxes(1, 1, 1)
            assert.is_true(ports.vehicle.setToolAxes(0, 0, 1))
            for _, tool in ipairs(loader.spec_cylindered.movingTools) do
                assert.equals(0, tool.move)
            end
        end)

        it("clamps input to -1..1", function()
            assert.is_true(ports.vehicle.setToolAxes(3, -3, 1))
            assert.equals(-1, loader.spec_cylindered.movingTools[1].move)
        end)

        it("leaves out tools of another control group and inactive tools", function()
            loader.spec_cylindered.movingTools[3].controlGroupIndex = 2
            assert.equals(1, ports.vehicle.toolAxisPairs())
            loader.spec_cylindered.movingTools[2].isActive = false
            assert.equals(1, ports.vehicle.toolAxisPairs())
            loader.spec_cylindered.movingTools[1].isActive = false
            assert.equals(0, ports.vehicle.toolAxisPairs())
            assert.same({ false, "not_supported" }, { ports.vehicle.setToolAxes(0, 0, 1) })
        end)

        it("answers 0 pairs and no_vehicle on foot", function()
            FakeEngine.enter(nil)
            assert.equals(0, ports.vehicle.toolAxisPairs())
            assert.same({ false, "no_vehicle" }, { ports.vehicle.setToolAxes(0, 0, 1) })
        end)

        it("says not_supported when the axis handler is missing", function()
            _G.Cylindered = {}
            assert.same({ false, "not_supported" }, { ports.vehicle.setToolAxes(0, 0, 1) })
        end)
    end)

    describe("reasons", function()
        it("says no_vehicle on foot for every tool port", function()
            FakeEngine.enter(nil)
            local calls = {
                function()
                    return ports.tool.setLowered(nil, true)
                end,
                function()
                    return ports.tool.setUnfolded("all", true)
                end,
                function()
                    return ports.tool.setOn("x", true)
                end,
                ports.tool.attachNearest,
                ports.tool.detachSelected,
                ports.tool.selectNext,
                ports.tool.toggleTip,
                ports.tool.togglePipe,
                ports.tool.toggleCover,
            }
            for index, call in ipairs(calls) do
                assert.same({ false, "no_vehicle" }, { call() }, "call " .. index)
            end
        end)

        it("says no_tool with nothing attached", function()
            assert.same({ false, "no_tool" }, { ports.tool.setLowered(nil, true) })
            assert.same({ false, "no_tool" }, { ports.tool.setUnfolded("all", true) })
            assert.same({ false, "no_tool" }, { ports.tool.setOn(nil, true) })
            assert.same({ false, "no_tool" }, { ports.tool.toggleTip() })
        end)

        it("says not_supported for an id that is not attached", function()
            Tools.attach(tractor, plough())
            assert.same({ false, "not_supported" }, { ports.tool.setLowered("nope", true) })
        end)

        it("degrades a missing engine method to not_supported without throwing", function()
            local tool = seeder()
            tool.setFoldState = nil
            Tools.attach(tractor, tool)
            assert.same({ false, "not_supported" }, { ports.tool.setUnfolded(nil, true) })
            assert.is_true(toolById("seeder").canFold)
        end)

        it("reports a throwing engine method as engine_error", function()
            Load.captureLog("warn")
            local tool = seeder({ fold = { unfolded = true } })
            tool.setIsTurnedOn = function()
                error("game patch")
            end
            Tools.attach(tractor, tool)
            assert.same({ false, "engine_error" }, { ports.tool.setOn(nil, true) })
        end)
    end)

    it("never throws over 300 random calls", function()
        Load.captureLog("error")
        local combine = Tools.tractor({ id = "c1", name = "Combine" })
        Tools.withPipe(combine)
        Tools.withPower(combine)
        local header = Tools.implement({ id = "h1", name = "Header", specs = { "spec_cutter" } })
        Tools.withHeightControl(header)
        Tools.attach(combine, header, { allowsLowering = false })
        local first = Tools.makeAttacher(trailer("tr1"))
        Tools.attach(tractor, seeder())
        Tools.attach(tractor, first, { allowsLowering = false })
        Tools.attach(first, trailer("tr2"), { allowsLowering = false })
        Tools.inRange(tractor, plough("p9"))
        local vehicles = { tractor, combine, nil }
        local targets = { nil, "all", "seeder", "tr1", "h1", "nope" }
        local names = {
            "setLowered",
            "setUnfolded",
            "setOn",
            "attachNearest",
            "detachSelected",
            "selectNext",
            "toggleTip",
            "togglePipe",
            "toggleCover",
        }
        math.randomseed(42)
        for _ = 1, 300 do
            FakeEngine.enter(vehicles[math.random(1, 3)])
            local name = names[math.random(1, #names)]
            local ok, reason =
                ports.tool[name](targets[math.random(1, #targets)], math.random() > 0.5)
            assert.is_boolean(ok)
            if not ok then
                assert.is_true(Taca.Reasons.isCode(reason), tostring(reason))
            end
            ports.vehicle.setToolAxes(
                math.random() * 2 - 1,
                math.random() * 2 - 1,
                math.random(0, 2)
            )
            ports.vehicle.toolAxisPairs()
            Tools.advance(math.random(0, 600))
            if FakeEngine.current ~= nil then
                Taca.ToolAdapter.describe(engine, FakeEngine.current)
            end
        end
    end)
end)
