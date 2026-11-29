-- The only mod event listener (D10). It starts the engine adapters and the app, hands them
-- each frame, routes mouse events to the input adapter and undoes everything on unload.
--
-- Start-up runs from `loadMap` or, when another mod made the game skip `loadMap`, from the
-- first `update` (shell-ui.md: addModEventListener). It is idempotent, and a start-up that
-- fails leaves the mod inert until the next `loadMap` instead of throwing every frame.

local Mod = {}

-- nil before start-up and after unload; otherwise { running, engine, lifecycles, app, ... }.
local session = nil
local lateStartTried = false

-- shell-ui.md: print (the log sink; Log.lua already put "[Taca] LEVEL" in the line)
local function printLine(line)
    print(line)
end

-- Undo whatever of start-up happened, newest first. Safe to run twice.
local function undo(current)
    if current.appStarted then
        current.appStarted = false
        Taca.Safe.call("app.stop", current.app.stop, current.app)
    end
    for index = current.started, 1, -1 do
        local lifecycle = current.lifecycles[index]
        if lifecycle ~= nil and lifecycle.stop ~= nil then
            Taca.Safe.call("mod.lifecycle.stop", lifecycle.stop)
        end
    end
    current.started = 0
    if current.engine ~= nil then
        current.engine:unsubscribeAll()
        current.engine.hooks:restoreAll()
    end
end

-- What the input adapter calls. A throw inside the app stays here.
local function sinkFor(app)
    return {
        input = function(name)
            local ok, used = Taca.Safe.call("app.input", app.input, app, name)
            return ok and used == true
        end,
        pointer = function(xPx, yPx)
            Taca.Safe.call("app.pointer", app.pointer, app, xPx, yPx)
        end,
    }
end

local function startSteps(current)
    current.engine = Taca.Engine.new()
    local ports, lifecycles = Taca.EnginePorts.build(current.engine)
    current.lifecycles = lifecycles or {}
    current.app = Taca.App.new(ports, { version = Taca.MOD_VERSION })
    current.engine.sink = sinkFor(current.app)
    for index = 1, #current.lifecycles do
        local lifecycle = current.lifecycles[index]
        current.started = index
        if lifecycle ~= nil and lifecycle.start ~= nil then
            lifecycle.start()
        end
    end
    current.app:start()
    current.appStarted = true
end

local function start()
    if session ~= nil then
        return
    end
    Taca.Log.setSink(printLine)
    session = { running = false, started = 0, appStarted = false, lifecycles = {} }
    local ok, err = pcall(startSteps, session)
    if ok then
        session.running = true
        return
    end
    Taca.Log.error("start-up failed, Taca stays off until the next load: %s", tostring(err))
    undo(session)
end

local function running()
    return session ~= nil and session.running
end

local listener = {}

function listener:loadMap(_)
    start()
end

-- shell-ui.md: update(dt) units (milliseconds)
function listener:update(dt)
    if session == nil and not lateStartTried then
        lateStartTried = true
        start()
    end
    if not running() then
        return
    end
    local lifecycles = session.lifecycles
    for index = 1, #lifecycles do
        local lifecycle = lifecycles[index]
        if lifecycle ~= nil and lifecycle.update ~= nil then
            Taca.Safe.call("mod.lifecycle.update", lifecycle.update, dt)
        end
    end
    Taca.Safe.call("app.update", session.app.update, session.app, dt)
end

-- shell-ui.md: draw()
function listener:draw()
    if running() then
        Taca.Safe.call("app.draw", session.app.draw, session.app)
    end
end

-- shell-ui.md: addModEventListener(obj) and callbacks (mouseEvent parameter list)
function listener:mouseEvent(posX, posY, isDown, isUp, button)
    if running() then
        Taca.Safe.call(
            "mod.mouseEvent",
            Taca.InputAdapter.mouseEvent,
            session.engine,
            posX,
            posY,
            isDown,
            isUp,
            button
        )
    end
end

function listener:deleteMap()
    if session ~= nil then
        undo(session)
        session = nil
    end
    Taca.Log.setSink(nil)
    lateStartTried = false
end

Mod.listener = listener

-- shell-ui.md: addModEventListener(obj) and callbacks
function Mod.register()
    addModEventListener(listener)
end

Taca.Mod = Mod
