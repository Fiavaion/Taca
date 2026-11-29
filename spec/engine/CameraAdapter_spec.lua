local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Driving = require("spec.support.engine.driving")

describe("CameraAdapter", function()
    local engine, camera, lifecycle, tractor, original

    before_each(function()
        Load.groups({ "core", "engine" })
        FakeEngine.install()
        Driving.install()
        original = {
            leftRight = VehicleCamera.actionEventLookLeftRight,
            upDown = VehicleCamera.actionEventLookUpDown,
            zoom = VehicleCamera.zoomSmoothly,
        }
        engine = Taca.Engine.new()
        local groups
        groups, lifecycle = Taca.CameraAdapter.new(engine)
        camera = groups.camera
        lifecycle.start()
        tractor = Driving.tractor({ id = "t1" })
        Driving.enter(tractor)
    end)

    after_each(FakeEngine.uninstall)

    local function turned(isMouse)
        local active = tractor:getActiveCamera()
        local before = active.rotY
        Driving.look(active, 10, isMouse)
        active:update(Driving.FRAME_MS)
        return active.rotY ~= before
    end

    local function zoomed()
        local active = tractor:getActiveCamera()
        local before = active.zoomTarget
        Driving.zoom(active, 2)
        return active.zoomTarget ~= before
    end

    it("leaves look and zoom as stock by default", function()
        assert.is_true(turned(true))
        assert.is_true(zoomed())
    end)

    it("passes the look exactly as the game would when enabled", function()
        local active = tractor:getActiveCamera()
        Driving.look(active, 10, true)
        assert.equals(10 * 0.001 * 16.666, active.lastInputValues.leftRight)
        assert.equals(10 * 0.001 * 16.666, active.lastInputValues.upDown)
    end)

    it("stops the mouse turning the vehicle camera while look is off", function()
        assert.same({ true }, { camera.setLookEnabled(false) })
        assert.is_false(turned(true))
        assert.same({ true }, { camera.setLookEnabled(true) })
        assert.is_true(turned(true))
    end)

    it("keeps a gamepad or keyboard look working while the mouse look is off", function()
        camera.setLookEnabled(false)
        assert.is_true(turned(false))
    end)

    it("stops the wheel zooming while zoom is off", function()
        assert.same({ true }, { camera.setZoomEnabled(false) })
        assert.is_false(zoomed())
        assert.same({ true }, { camera.setZoomEnabled(true) })
        assert.is_true(zoomed())
    end)

    it("gates a camera switched to later, as it registers the hooked handlers", function()
        camera.setLookEnabled(false)
        tractor:setActiveCameraIndex(2)
        assert.is_false(turned(true))
    end)

    it("cannot gate a camera activated before start until it is activated again", function()
        engine.hooks:restoreAll()
        Driving.enter(Driving.tractor({ id = "t2" }))
        tractor = FakeEngine.current
        local groups, late = Taca.CameraAdapter.new(engine)
        late.start()
        groups.camera.setLookEnabled(false)
        assert.is_true(turned(true))
        tractor:setActiveCameraIndex(2)
        assert.is_false(turned(true))
    end)

    it("applies on foot too, where only vehicle cameras are affected", function()
        Driving.leave()
        assert.same({ true }, { camera.setLookEnabled(false) })
        assert.same({ true }, { camera.setZoomEnabled(false) })
    end)

    it("installs its hooks once however often it starts", function()
        lifecycle.start()
        lifecycle.start()
        assert.equals(3, engine.hooks:count())
    end)

    it("goes back to stock when stopped", function()
        camera.setLookEnabled(false)
        camera.setZoomEnabled(false)
        lifecycle.stop()
        assert.is_true(turned(true))
        assert.is_true(zoomed())
    end)

    it("is fully undone by restoring the hooks", function()
        camera.setLookEnabled(false)
        camera.setZoomEnabled(false)
        engine.hooks:restoreAll()
        assert.equals(original.leftRight, VehicleCamera.actionEventLookLeftRight)
        assert.equals(original.upDown, VehicleCamera.actionEventLookUpDown)
        assert.equals(original.zoom, VehicleCamera.zoomSmoothly)
        assert.is_true(turned(true))
        assert.is_true(zoomed())
    end)

    it("is not supported before start or without the camera class", function()
        local groups = Taca.CameraAdapter.new(engine)
        assert.same({ false, "not_supported" }, { groups.camera.setLookEnabled(false) })
        assert.same({ false, "not_supported" }, { groups.camera.setZoomEnabled(false) })
        FakeEngine.define("VehicleCamera", nil)
        local bare, bareLife = Taca.CameraAdapter.new(Taca.Engine.new())
        assert.has_no.errors(bareLife.start)
        assert.same({ false, "not_supported" }, { bare.camera.setLookEnabled(false) })
    end)
end)
