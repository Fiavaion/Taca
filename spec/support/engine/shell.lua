-- Stand-ins for the shell's game globals: the mod listener, input actions and contexts, the
-- cursor, pause and time scale, the clock, console commands and mod detection. Each one
-- follows its docs/engine entry, argument order included (shell-ui.md A, C, E; control.md D;
-- state.md "Game time"). Call Shell.install() after FakeEngine.install().

local FakeEngine = require("spec.support.fake_engine")

local Shell = {}

Shell.VEHICLE_CONTEXT = "VEHICLE"

-- InputAction holds every action the game knows: its own and those a modDesc declares.
local function inputActions()
    local actions = {}
    local names = {
        "TACA_LOOK",
        "TACA_WHEEL",
        "TACA_TOOL",
        "TACA_BOARD",
        "TACA_STOP",
        "TACA_FASTER",
        "TACA_SLOWER",
        "TACA_READ",
        "TACA_AGAIN",
        "TACA_LISTEN",
        "AXIS_LOOK_LEFTRIGHT_VEHICLE",
        "AXIS_LOOK_UPDOWN_VEHICLE",
        "AXIS_LOOK_LEFTRIGHT_PLAYER",
        "AXIS_LOOK_UPDOWN_PLAYER",
    }
    for _, name in ipairs(names) do
        actions[name] = name
    end
    return actions
end

-- control.md: g_inputBinding:registerActionEvent(actionName, target, callback, triggerUp,
-- triggerDown, triggerAlways, startActive, callbackState, disableConflictingBindings) ->
-- success, eventId. Events belong to the context being built.
local function extendInputBinding(binding)
    binding.nextId = 0
    binding.contextName = "PLAYER"
    binding.cursor = false
    binding.hiddenText = {}

    function binding:registerActionEvent(
        actionName,
        target,
        callback,
        triggerUp,
        triggerDown,
        triggerAlways,
        startActive,
        callbackState
    )
        assert(type(callback) == "function", "registerActionEvent: callback is not a function")
        if actionName == nil then
            return false, nil
        end
        self.nextId = self.nextId + 1
        local id = "event" .. self.nextId
        self.events[#self.events + 1] = {
            id = id,
            actionName = actionName,
            targetObject = target,
            callback = callback,
            triggerUp = triggerUp,
            triggerDown = triggerDown,
            triggerAlways = triggerAlways,
            isActive = startActive,
            callbackState = callbackState,
            context = self.contextName,
        }
        return true, id
    end

    function binding:removeActionEvent(eventId)
        local kept = {}
        for _, event in ipairs(self.events) do
            if event.id ~= eventId then
                kept[#kept + 1] = event
            end
        end
        self.events = kept
    end

    function binding:setActionEventTextVisibility(eventId, visible)
        self.hiddenText[eventId] = not visible
    end

    -- shell-ui.md: g_inputBinding:setShowMouseCursor / getShowMouseCursor
    function binding:setShowMouseCursor(show)
        self.cursor = show
    end

    function binding:getShowMouseCursor()
        return self.cursor
    end

    return binding
end

function Shell.install()
    local fake = FakeEngine
    FakeEngine.define("InputAction", inputActions())
    FakeEngine.extend("Vehicle", { INPUT_CONTEXT_NAME = Shell.VEHICLE_CONTEXT })
    -- shell-ui.md: Mouse button numbers and wheel
    FakeEngine.define("Input", {
        MOUSE_BUTTON_NONE = 0,
        MOUSE_BUTTON_LEFT = 1,
        MOUSE_BUTTON_MIDDLE = 2,
        MOUSE_BUTTON_RIGHT = 3,
    })
    extendInputBinding(fake.input)

    -- control.md: Global on-foot actions. The base function registers the game's own global
    -- events; mods append to it.
    local component = {}
    local PlayerInputComponent = FakeEngine.extend("PlayerInputComponent", {})
    function PlayerInputComponent.registerGlobalPlayerActionEvents(_, _) end
    Shell.component = component

    -- shell-ui.md: Pause listeners, Pause (manual), Time scale
    local mission = fake.mission
    mission.pauseListeners = {}
    mission.missionInfo.timeScale = 1
    mission.environment = { currentMonotonicDay = 12, currentHour = 6, currentMinute = 30 }
    function mission:addPauseListeners(target, callback)
        self.pauseListeners[#self.pauseListeners + 1] = { target = target, callback = callback }
    end
    function mission:removePauseListeners(target)
        local kept = {}
        for _, entry in ipairs(self.pauseListeners) do
            if entry.target ~= target then
                kept[#kept + 1] = entry
            end
        end
        self.pauseListeners = kept
    end
    function mission:setManualPause(paused)
        self.paused = paused
        for _, entry in ipairs(self.pauseListeners) do
            entry.callback(entry.target, paused)
        end
    end
    function mission:setTimeScale(value)
        self.missionInfo.timeScale = value
    end

    -- shell-ui.md: getTimeSec (seconds, real time)
    Shell.timeSec = 100
    FakeEngine.define("getTimeSec", function()
        return Shell.timeSec
    end)

    -- shell-ui.md: Console commands: addConsoleCommand(name, description, methodName, target)
    Shell.consoleCommands = {}
    FakeEngine.define("addConsoleCommand", function(name, description, methodName, target)
        Shell.consoleCommands[name] =
            { description = description, methodName = methodName, target = target }
    end)
    FakeEngine.define("removeConsoleCommand", function(name)
        Shell.consoleCommands[name] = nil
    end)

    -- shell-ui.md: g_gui:getIsGuiVisible
    Shell.guiVisible = false
    local gui = {}
    function gui:getIsGuiVisible()
        return Shell.guiVisible
    end
    FakeEngine.extend("g_gui", gui)

    -- shell-ui.md: Detecting other mods
    FakeEngine.define(
        "g_modIsLoaded",
        { FS25_Taca = true, FS25_AutoDrive = true, FS25_Off = false }
    )
    local modManager = {}
    function modManager:getModByName(name)
        if name == "FS25_Taca" then
            return { version = "0.1.0.0", title = "Taca" }
        end
        return nil
    end
    FakeEngine.define("g_modManager", modManager)

    -- shell-ui.md: addModEventListener(obj)
    Shell.listeners = {}
    FakeEngine.define("addModEventListener", function(listener)
        Shell.listeners[#Shell.listeners + 1] = listener
    end)

    return Shell
end

-- The game rebuilding a context's action events: on foot it calls the global registration
-- with no context name, in a vehicle with Vehicle.INPUT_CONTEXT_NAME (control.md: Global
-- on-foot actions). Whether the game drops a context's old events on a rebuild is not on
-- disk, so the stand-in keeps them and the adapter must replace its own.
function Shell.rebuild(contextName)
    local binding = FakeEngine.input
    binding.contextName = contextName or "PLAYER"
    PlayerInputComponent.registerGlobalPlayerActionEvents(Shell.component, contextName)
end

local function eventsFor(actionName)
    local binding = FakeEngine.input
    local found = {}
    for _, event in ipairs(binding.events) do
        if
            event.actionName == actionName
            and event.context == binding.contextName
            and event.isActive
        then
            found[#found + 1] = event
        end
    end
    return found
end

-- A key press: every key-down event of that action in the current context runs once.
function Shell.press(actionName)
    for _, event in ipairs(eventsFor(actionName)) do
        if event.triggerDown then
            event.callback(event.targetObject, actionName, 1, event.callbackState, false)
        end
    end
end

-- One frame of a look axis: (target, actionName, inputValue, callbackState, isAnalog, isMouse)
-- (control.md: Relative mouse movement)
function Shell.axis(actionName, value, isMouse)
    for _, event in ipairs(eventsFor(actionName)) do
        if event.triggerAlways then
            event.callback(
                event.targetObject,
                actionName,
                value,
                event.callbackState,
                true,
                isMouse
            )
        end
    end
end

-- How many events of an action exist in a context.
function Shell.count(actionName, contextName)
    local count = 0
    for _, event in ipairs(FakeEngine.input.events) do
        if event.actionName == actionName and event.context == (contextName or "PLAYER") then
            count = count + 1
        end
    end
    return count
end

return Shell
