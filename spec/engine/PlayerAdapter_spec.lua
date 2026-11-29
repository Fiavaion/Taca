local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Driving = require("spec.support.engine.driving")

describe("PlayerAdapter", function()
    local fake, engine, player, lifecycle, component, tractor

    before_each(function()
        Load.groups({ "core", "engine" })
        fake = FakeEngine.install()
        Driving.install()
        engine = Taca.Engine.new()
        local groups
        groups, lifecycle = Taca.PlayerAdapter.new(engine)
        player = groups.player
        lifecycle.start()
        component = fake.player.inputComponent
        tractor = Driving.tractor({ id = "t1", name = "Fendt 942" })
    end)

    after_each(FakeEngine.uninstall)

    local function moved()
        local list = {}
        for index = 1, #component.frames do
            list[index] = component.frames[index].moveForward
        end
        return list
    end

    describe("snapshot", function()
        it("is nil in a vehicle", function()
            Driving.enter(tractor)
            assert.is_nil(player.snapshot())
        end)

        it("names no target with nothing in range", function()
            assert.same({ enterTarget = nil }, player.snapshot())
        end)

        it("names the vehicle the game would let the player enter, as plain data", function()
            fake.mission.interactiveVehicleInRange = tractor
            assert.same({ enterTarget = { id = "t1", name = "Fendt 942" } }, player.snapshot())
        end)
    end)

    describe("setWalk", function()
        it("walks forward each frame it is called, through the game's own move handler", function()
            for _ = 1, 3 do
                assert.same({ true }, { player.setWalk(1, false) })
                Driving.footFrame()
            end
            Driving.footFrame()
            assert.same({ 1, 1, 1, 0 }, moved())
            assert.equals(1, component.frames[1].walkAxis)
        end)

        it("works when the mod runs after the player, one frame later", function()
            Driving.footFrame()
            player.setWalk(1, false)
            Driving.footFrame()
            Driving.footFrame()
            assert.same({ 0, 1, 0 }, moved())
        end)

        it("injects once per call, so a held latch never doubles the pace", function()
            player.setWalk(1, false)
            player.setWalk(1, false)
            Driving.footFrame()
            assert.same({ 1 }, moved())
        end)

        it("walks back and runs", function()
            player.setWalk(-1, false)
            Driving.footFrame()
            player.setWalk(1, true)
            Driving.footFrame()
            assert.same({ -1, 1 }, moved())
            assert.equals(0, component.frames[1].runAxis)
            assert.equals(1, component.frames[2].runAxis)
        end)

        it("follows the game's rules: dead zone and locked input", function()
            player.setWalk(0.05, false)
            Driving.footFrame()
            component.locked = true
            player.setWalk(1, false)
            Driving.footFrame()
            assert.same({ 0, 0 }, moved())
        end)

        it("only moves the local player", function()
            local other = PlayerInputComponent.new({})
            player.setWalk(1, false)
            other:update(Driving.FRAME_MS)
            assert.equals(0, other.frames[1].moveForward)
            Driving.footFrame()
            assert.same({ 1 }, moved())
        end)

        it("does nothing in a vehicle", function()
            player.setWalk(1, false)
            Driving.enter(tractor)
            assert.same({ false, "wrong_context" }, { player.setWalk(1, false) })
            Driving.leave()
            Driving.footFrame()
            assert.same({ 0 }, moved())
        end)

        it("is not supported before start or without the input component class", function()
            local groups = Taca.PlayerAdapter.new(engine)
            assert.same({ false, "not_supported" }, { groups.player.setWalk(1, false) })
            FakeEngine.define("PlayerInputComponent", nil)
            local bare, bareLife = Taca.PlayerAdapter.new(Taca.Engine.new())
            assert.has_no.errors(bareLife.start)
            assert.same({ false, "not_supported" }, { bare.player.setWalk(1, false) })
        end)

        it("forgets the pace when stopped and is undone by restoring the hooks", function()
            local hooked = PlayerInputComponent.update
            player.setWalk(1, false)
            lifecycle.stop()
            Driving.footFrame()
            assert.same({ 0 }, moved())
            engine.hooks:restoreAll()
            assert.are_not.equal(hooked, PlayerInputComponent.update)
            player.setWalk(1, false)
            Driving.footFrame()
            assert.same({ 0, 0 }, moved())
        end)

        it("installs its hook once however often it starts", function()
            lifecycle.start()
            assert.equals(1, engine.hooks:count())
        end)

        it("runs 600 frames of walking, entering and stopping without throwing", function()
            Load.captureLog("error")
            assert.has_no.errors(function()
                for frame = 1, 600 do
                    player.setWalk(math.sin(frame / 7), frame % 3 == 0)
                    if frame % 120 == 0 then
                        fake.mission.interactiveVehicleInRange = tractor
                        player.enterNearest()
                        Driving.leave()
                        fake.mission.interactiveVehicleInRange = nil
                    end
                    player.snapshot()
                    Driving.footFrame()
                    Driving.advance(Driving.FRAME_MS)
                end
            end)
        end)
    end)

    describe("enterNearest", function()
        it("enters the vehicle in range through the game's own enter handler", function()
            fake.mission.interactiveVehicleInRange = tractor
            assert.same({ true }, { player.enterNearest() })
            assert.equals(tractor, engine:controlledVehicle())
        end)

        it("says nothing is in range", function()
            assert.same({ false, "nothing_in_range" }, { player.enterNearest() })
        end)

        it("keeps the game's interaction cool-down", function()
            fake.mission.interactiveVehicleInRange = tractor
            fake.mission.lastInteractionTime = g_time
            assert.same({ false, "too_soon" }, { player.enterNearest() })
            assert.is_nil(engine:controlledVehicle())
        end)

        it("does not press enter in a vehicle, where it would leave", function()
            Driving.enter(tractor)
            assert.same({ false, "wrong_context" }, { player.enterNearest() })
            assert.equals(tractor, engine:controlledVehicle())
        end)

        it("is not supported without the game's enter handler", function()
            fake.mission.interactiveVehicleInRange = tractor
            PlayerInputComponent.onInputEnter = nil
            assert.same({ false, "not_supported" }, { player.enterNearest() })
        end)
    end)
end)
