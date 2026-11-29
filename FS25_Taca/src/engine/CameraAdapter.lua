-- Gates the vehicle camera while the mouse steers and the wheel sets speed. Port group
-- `camera` (docs/ARCHITECTURE.md §5).
--
-- The game registers a camera's look callbacks when the camera is activated, capturing the
-- class function at that moment (control.md: VehicleCamera look handlers), so the class
-- functions are overwritten once, at start, and consult a flag. Zoom is a method call on the
-- active camera, so its gate applies at once. With both flags on (the default) every hook
-- passes straight through and the game behaves as stock.
--
-- On foot the mouse always turns the player (docs/ARCHITECTURE.md §8): the flags only act on
-- vehicle cameras.

local CameraAdapter = {}

function CameraAdapter.new(engine)
    local flags = { look = true, zoom = true }
    local installed = { look = false, zoom = false }

    local function lookGate(
        original,
        camera,
        actionName,
        inputValue,
        callbackState,
        isAnalog,
        isMouse
    )
        if isMouse and not flags.look then
            return
        end
        return original(camera, actionName, inputValue, callbackState, isAnalog, isMouse)
    end

    local function start()
        local class = VehicleCamera
        if type(class) ~= "table" then
            return
        end
        -- control.md: VehicleCamera look handlers
        if
            not installed.look
            and engine:has(class, "actionEventLookLeftRight")
            and engine:has(class, "actionEventLookUpDown")
        then
            engine.hooks:overwrite(
                class,
                "actionEventLookLeftRight",
                "VehicleCamera.actionEventLookLeftRight",
                lookGate
            )
            engine.hooks:overwrite(
                class,
                "actionEventLookUpDown",
                "VehicleCamera.actionEventLookUpDown",
                lookGate
            )
            installed.look = true
        end
        -- control.md: VehicleCamera:zoomSmoothly
        if not installed.zoom then
            installed.zoom = engine.hooks:overwrite(
                class,
                "zoomSmoothly",
                "VehicleCamera.zoomSmoothly",
                function(original, camera, offset)
                    if not flags.zoom then
                        return
                    end
                    return original(camera, offset)
                end
            )
        end
    end

    local function stop()
        flags.look = true
        flags.zoom = true
    end

    local camera = {}

    function camera.setLookEnabled(enabled)
        if not installed.look then
            return false, "not_supported"
        end
        flags.look = enabled == true
        return true
    end

    function camera.setZoomEnabled(enabled)
        if not installed.zoom then
            return false, "not_supported"
        end
        flags.zoom = enabled == true
        return true
    end

    return { camera = camera }, { start = start, stop = stop }
end

Taca.CameraAdapter = CameraAdapter
