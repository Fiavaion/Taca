-- Port group `input`, the rebindable TACA_* actions and the mouse-event routing.
--
-- The actions are global: declared in modDesc.xml without a category and registered from
-- the game's own rebuild of the global player action events, which the game runs for the
-- on-foot context and again for the vehicle context each time it rebuilds that context
-- (control.md: Global on-foot actions). So they fire in a vehicle and on foot, and come
-- back by themselves after every context switch. Technique as in Courseplay and TaskList
-- (technique only, no code copied).
--
-- Mouse movement comes from the game's look axes, not from cursor positions: with the cursor
-- hidden the position is not meaningful (control.md: Relative mouse movement).

local InputAdapter = {}

-- Action name in modDesc.xml -> the input name `Taca.App:input` receives.
InputAdapter.ACTIONS = {
    { action = "TACA_LOOK", input = "look" },
    { action = "TACA_WHEEL", input = "wheel" },
    { action = "TACA_TOOL", input = "tool" },
    { action = "TACA_BOARD", input = "board" },
    { action = "TACA_STOP", input = "stop" },
    { action = "TACA_FASTER", input = "faster" },
    { action = "TACA_SLOWER", input = "slower" },
    { action = "TACA_READ", input = "read" },
    { action = "TACA_AGAIN", input = "again" },
    { action = "TACA_LISTEN", input = "listen" },
}

-- control.md: Relative mouse movement. The game's own mouse factor for the look axes.
InputAdapter.MOUSE_AXIS_SCALE = 0.001 * 16.666

-- control.md: Relative mouse movement (which look axes exist in which context)
local LOOK_AXES = {
    vehicle = { x = "AXIS_LOOK_LEFTRIGHT_VEHICLE", y = "AXIS_LOOK_UPDOWN_VEHICLE" },
    player = { x = "AXIS_LOOK_LEFTRIGHT_PLAYER", y = "AXIS_LOOK_UPDOWN_PLAYER" },
}

-- shell-ui.md: Mouse button numbers and wheel (4 up, 5 down, PARTIAL: literal numbers)
local WHEEL_UP = 4
local WHEEL_DOWN = 5

function InputAdapter.new(engine)
    local self = {
        -- event ids per context key ("vehicle" or "player"), so a rebuild replaces ours
        eventIds = {},
        pendingX = 0,
        pendingY = 0,
        frameX = 0,
        frameY = 0,
        cursorBefore = nil,
        missing = {},
    }

    local function warnMissing(name)
        if not self.missing[name] then
            self.missing[name] = true
            Taca.Log.warn("input action %s is not known to the game", name)
        end
    end

    local function removeIds(ids)
        for index = 1, #ids do
            -- control.md: g_inputBinding:removeActionEvent
            engine:call(g_inputBinding, "removeActionEvent", ids[index])
        end
    end

    -- control.md: g_inputBinding:registerActionEvent. Returns the event id or nil.
    local function register(name, target, callback, triggerUp, triggerDown, triggerAlways)
        -- control.md: InputAction.<name> for a modDesc action
        local action = InputAction ~= nil and InputAction[name] or nil
        if action == nil then
            warnMissing(name)
            return nil
        end
        local ok, success, eventId = engine:call(
            g_inputBinding,
            "registerActionEvent",
            action,
            target,
            callback,
            triggerUp,
            triggerDown,
            triggerAlways,
            true
        )
        if not ok or not success or eventId == nil then
            warnMissing(name)
            return nil
        end
        -- control.md: g_inputBinding:setActionEventTextVisibility (keep the F1 help clean)
        engine:call(g_inputBinding, "setActionEventTextVisibility", eventId, false)
        return eventId
    end

    local function lookCallback(axis)
        return function(_, _, inputValue, _, _, isMouse)
            if isMouse == true and type(inputValue) == "number" then
                local value = inputValue * InputAdapter.MOUSE_AXIS_SCALE
                if axis == "x" then
                    self.pendingX = self.pendingX + value
                else
                    self.pendingY = self.pendingY + value
                end
            end
        end
    end

    local function actionCallback(input)
        return function()
            Taca.Safe.call("input." .. input, engine.sink.input, input)
        end
    end

    -- Runs after the game's registerGlobalPlayerActionEvents(component, contextName).
    -- control.md: Global on-foot actions (contextName is Vehicle.INPUT_CONTEXT_NAME in a
    -- vehicle and nil on foot)
    local function onGlobalEvents(component, contextName)
        local inVehicle = Vehicle ~= nil and contextName == Vehicle.INPUT_CONTEXT_NAME
        local key = inVehicle and "vehicle" or "player"
        removeIds(self.eventIds[key] or {})
        local ids = {}
        for index = 1, #InputAdapter.ACTIONS do
            local entry = InputAdapter.ACTIONS[index]
            -- key-down only, active from the start (control.md: registerActionEvent)
            local id =
                register(entry.action, component, actionCallback(entry.input), false, true, false)
            if id ~= nil then
                ids[#ids + 1] = id
                if Taca.Util.indexOf(engine.registered.actions, entry.action) == nil then
                    engine.registered.actions[#engine.registered.actions + 1] = entry.action
                end
            end
        end
        local axes = LOOK_AXES[key]
        for _, axis in ipairs({ "x", "y" }) do
            -- every frame, as the game registers its own look axes
            local id = register(axes[axis], component, lookCallback(axis), false, false, true)
            if id ~= nil then
                ids[#ids + 1] = id
            end
        end
        self.eventIds[key] = ids
    end

    local input = {}

    -- Movement since the last frame in screen units; the same answer for every caller in
    -- one frame.
    function input.mouseDelta()
        return self.frameX, self.frameY
    end

    -- shell-ui.md: g_inputBinding:setShowMouseCursor (one-argument form) and
    -- g_inputBinding:getShowMouseCursor. The state found first is restored on unload.
    function input.setCursor(shown)
        if self.cursorBefore == nil then
            local ok, before = engine:call(g_inputBinding, "getShowMouseCursor")
            if ok then
                self.cursorBefore = before == true
            end
        end
        local ok, reason = engine:call(g_inputBinding, "setShowMouseCursor", shown == true)
        if not ok then
            return false, reason
        end
        return true
    end

    local lifecycle = {}

    -- control.md: Global on-foot actions (PlayerInputComponent.registerGlobalPlayerActionEvents)
    function lifecycle.start()
        if PlayerInputComponent == nil then
            Taca.Log.warn("PlayerInputComponent missing: Taca actions are not registered")
            return
        end
        local hooked = engine.hooks:append(
            PlayerInputComponent,
            "registerGlobalPlayerActionEvents",
            "PlayerInputComponent.registerGlobalPlayerActionEvents",
            function(component, contextName)
                Taca.Safe.call("input.globalEvents", onGlobalEvents, component, contextName)
            end
        )
        if not hooked then
            Taca.Log.warn(
                "registerGlobalPlayerActionEvents missing: Taca actions are not registered"
            )
        end
    end

    function lifecycle.update()
        self.frameX, self.frameY = self.pendingX, self.pendingY
        self.pendingX, self.pendingY = 0, 0
    end

    function lifecycle.stop()
        for key, ids in pairs(self.eventIds) do
            removeIds(ids)
            self.eventIds[key] = nil
        end
        if self.cursorBefore ~= nil then
            engine:call(g_inputBinding, "setShowMouseCursor", self.cursorBefore)
            self.cursorBefore = nil
        end
        self.pendingX, self.pendingY, self.frameX, self.frameY = 0, 0, 0, 0
    end

    return { input = input }, lifecycle
end

-- Called by `Taca.Mod` for every mouse event. The pointer always follows the mouse; a left
-- press is the main click; one wheel notch is one speed step. Whether a click also reaches
-- the game cannot be changed from here (shell-ui.md: Click capture).
-- shell-ui.md: Mouse event units and origin; Mouse button numbers and wheel
function InputAdapter.mouseEvent(engine, posX, posY, isDown, isUp, button)
    if type(posX) == "number" and type(posY) == "number" then
        engine.sink.pointer(engine:toReference(posX, posY))
    end
    if isDown and Input ~= nil and button == Input.MOUSE_BUTTON_LEFT then
        engine.sink.input("primary")
    elseif isUp and button == WHEEL_UP then
        engine.sink.input("faster")
    elseif isUp and button == WHEEL_DOWN then
        engine.sink.input("slower")
    end
end

Taca.InputAdapter = InputAdapter
