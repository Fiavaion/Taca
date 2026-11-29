local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Driving = require("spec.support.engine.driving")

describe("AssistAdapter", function()
    local fake, engine, assist, tractor

    before_each(function()
        Load.groups({ "core", "engine" })
        fake = FakeEngine.install()
        Driving.install()
        engine = Taca.Engine.new()
        assist = Taca.AssistAdapter.new(engine).assist
        tractor = Driving.tractor({ id = "t1" })
        Driving.enter(tractor)
    end)

    after_each(FakeEngine.uninstall)

    local function describe_()
        return Taca.AssistAdapter.describe(engine, tractor)
    end

    describe("describe", function()
        it("reads the worker, the steering assist and its lines", function()
            assert.same({
                workerActive = false,
                canStartWorker = true,
                assistAvailable = true,
                assistActive = false,
                assistLines = false,
            }, describe_())
        end)

        it("cannot start a worker in the steering assist mode", function()
            tractor = Driving.tractor({ id = "t2", mode = "assist" })
            assert.is_false(describe_().canStartWorker)
        end)

        it("says no assist on a vehicle without one", function()
            tractor = Driving.tractor({ id = "t2", assist = false })
            local facts = describe_()
            assert.is_false(facts.assistAvailable)
            assert.is_false(facts.assistActive)
        end)

        it("gives nil for a fact it cannot read", function()
            FakeEngine.define("AIModeSelection", nil)
            FakeEngine.define("g_gameSettings", nil)
            tractor.getIsAIActive = nil
            local facts = describe_()
            assert.is_nil(facts.workerActive)
            assert.is_nil(facts.canStartWorker)
            assert.is_nil(facts.assistLines)
        end)
    end)

    describe("setWorker", function()
        it("taps the game's worker key: press then release, and the worker starts", function()
            assert.same({ true }, { assist.setWorker(true) })
            assert.same(
                { 1, 0 },
                { fake.actions.TOGGLE_AI[1].value, fake.actions.TOGGLE_AI[2].value }
            )
            local facts = describe_()
            assert.is_true(facts.workerActive)
            assert.is_false(facts.canStartWorker)
            assert.is_nil(tractor.openedAiDialog)
        end)

        it("stops a running worker with the same key", function()
            assist.setWorker(true)
            assert.same({ true }, { assist.setWorker(false) })
            assert.is_false(describe_().workerActive)
        end)

        it("answers already and no_worker", function()
            assert.same({ false, "no_worker" }, { assist.setWorker(false) })
            assist.setWorker(true)
            assert.same({ false, "already" }, { assist.setWorker(true) })
        end)

        it("is not ready when the game would not start one", function()
            Driving.enter(Driving.tractor({ id = "t2", canStart = false }))
            assert.same({ false, "not_ready" }, { assist.setWorker(true) })
        end)

        it("does not press the key without a startable job, which would open the menu", function()
            tractor = Driving.tractor({ id = "t2", startable = false })
            Driving.enter(tractor)
            assert.same({ false, "not_ready" }, { assist.setWorker(true) })
            assert.is_nil(fake.actions.TOGGLE_AI[1])
            assert.is_nil(tractor.openedAiMenu)
        end)

        it(
            "does not press the key in the steering assist mode, where it toggles the assist",
            function()
                tractor = Driving.tractor({ id = "t2", mode = "assist" })
                Driving.enter(tractor)
                assert.same({ false, "not_ready" }, { assist.setWorker(true) })
                assert.is_false(tractor.spec_aiAutomaticSteering.steeringEnabled)
            end
        )

        it("leaves the hire permission to the game's own key", function()
            tractor = Driving.tractor({ id = "t2", permission = false })
            Driving.enter(tractor)
            assert.same({ true }, { assist.setWorker(true) })
            assert.is_false(describe_().workerActive)
        end)

        it("is not supported without the AI calls the ledger names", function()
            tractor.getHasStartableAIJob = nil
            assert.same({ false, "not_supported" }, { assist.setWorker(true) })
            tractor.getAIModeSelection = nil
            assert.same({ false, "not_supported" }, { assist.setWorker(true) })
            tractor.getIsAIActive = nil
            assert.same({ false, "not_supported" }, { assist.setWorker(true) })
        end)
    end)

    describe("setSteer", function()
        it("switches the steering assist on and off", function()
            assert.same({ true }, { assist.setSteer(true) })
            assert.is_true(describe_().assistActive)
            assert.same({ true }, { assist.setSteer(false) })
            assert.is_false(describe_().assistActive)
        end)

        it("is unavailable without a guidance course or without the assist", function()
            Driving.enter(Driving.tractor({ id = "t2", course = false }))
            assert.same({ false, "assist_unavailable" }, { assist.setSteer(true) })
            Driving.enter(Driving.tractor({ id = "t3", assist = false }))
            assert.same({ false, "assist_unavailable" }, { assist.setSteer(true) })
        end)

        it("is not supported without the enable call", function()
            tractor.setAIAutomaticSteeringEnabled = nil
            assert.same({ false, "not_supported" }, { assist.setSteer(true) })
        end)
    end)

    describe("toggleLines", function()
        it("presses the game's guide lines key", function()
            assert.same({ true }, { assist.toggleLines() })
            assert.is_true(describe_().assistLines)
            assist.toggleLines()
            assert.is_false(describe_().assistLines)
        end)

        it("is unavailable without the assist and not supported without the key", function()
            fake.input.events = {}
            assert.same({ false, "not_supported" }, { assist.toggleLines() })
            Driving.enter(Driving.tractor({ id = "t2", assist = false }))
            assert.same({ false, "assist_unavailable" }, { assist.toggleLines() })
        end)
    end)

    it("answers no_vehicle for every function on foot", function()
        Driving.leave()
        assert.same({ false, "no_vehicle" }, { assist.setWorker(true) })
        assert.same({ false, "no_vehicle" }, { assist.setSteer(true) })
        assert.same({ false, "no_vehicle" }, { assist.toggleLines() })
    end)
end)
