-- What the mouse is doing (CTL-4, CTL-6, CTL-9, ACT-6). Holds the context (vehicle or foot),
-- the mode within it, and at most one overlay on top. Overlays never change the mode below.

local ModeMachine = {}
ModeMachine.__index = ModeMachine

local VEHICLE_MODES = { drive = true, look = true, tool = true }
local OVERLAYS = { wheel = true, board = true, picker = true, resume = true, settings = true }

function ModeMachine.new(options)
    local self = setmetatable({}, ModeMachine)
    self.lookReturnMs = (options and options.lookReturnMs) or 4000
    self.context = "foot"
    self.currentMode = "walk"
    -- The vehicle mode to come back to; never "tool" (CTL-9).
    self.vehicleMode = "drive"
    self.currentOverlay = nil
    self.idleMs = 0
    self.listeners = {}
    return self
end

function ModeMachine:mode()
    return self.currentMode
end

function ModeMachine:overlay()
    return self.currentOverlay
end

function ModeMachine:contextName()
    return self.context
end

function ModeMachine:onChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

-- Runs `change`, then tells listeners once if anything observable differs afterwards.
function ModeMachine:apply(change)
    local mode, overlay, context = self.currentMode, self.currentOverlay, self.context
    change()
    if mode ~= self.currentMode or overlay ~= self.currentOverlay or context ~= self.context then
        for index = 1, #self.listeners do
            local called, problem =
                pcall(self.listeners[index], self.currentMode, self.currentOverlay, self.context)
            if not called then
                Taca.Log.error("mode listener threw: %s", tostring(problem))
            end
        end
    end
end

function ModeMachine:enter(mode)
    if mode == "look" and self.currentMode ~= "look" then
        self.idleMs = 0
    end
    self.currentMode = mode
    if self.context == "vehicle" and mode ~= "tool" then
        self.vehicleMode = mode
    end
end

function ModeMachine:setContext(context)
    if context ~= "vehicle" and context ~= "foot" then
        return false
    end
    self:apply(function()
        if context == self.context then
            return
        end
        self.context = context
        if context == "vehicle" then
            self:enter(self.vehicleMode)
        else
            self.currentMode = "walk"
        end
    end)
    return true
end

function ModeMachine:setMode(mode)
    if self.context ~= "vehicle" then
        return mode == "walk"
    end
    if not VEHICLE_MODES[mode] then
        return false
    end
    self:apply(function()
        self:enter(mode)
    end)
    return true
end

-- Returns the new mode, or nil on foot where there is nothing to latch.
function ModeMachine:toggleLook()
    if self.context ~= "vehicle" then
        return nil
    end
    self:apply(function()
        self:enter(self.currentMode == "look" and "drive" or "look")
    end)
    return self.currentMode
end

function ModeMachine:toggleTool()
    if self.context ~= "vehicle" then
        return nil
    end
    self:apply(function()
        self:enter(self.currentMode == "tool" and "drive" or "tool")
    end)
    return self.currentMode
end

function ModeMachine:setLookReturnMs(ms)
    self.lookReturnMs = ms
end

-- CTL-4: look returns to drive after lookReturnMs without mouse movement. The timer only
-- runs while look is shown with no overlay on top.
function ModeMachine:update(dtMs, mouseMoved)
    if self.currentMode ~= "look" or self.currentOverlay ~= nil or self.lookReturnMs <= 0 then
        return
    end
    if mouseMoved then
        self.idleMs = 0
        return
    end
    self.idleMs = self.idleMs + dtMs
    if self.idleMs >= self.lookReturnMs then
        self:apply(function()
            self:enter("drive")
        end)
    end
end

function ModeMachine:openOverlay(name)
    if not OVERLAYS[name] then
        return false
    end
    self:apply(function()
        self.currentOverlay = name
    end)
    return true
end

function ModeMachine:closeOverlay()
    local closed = self.currentOverlay
    self:apply(function()
        self.currentOverlay = nil
    end)
    return closed
end

-- CTL-13: when the game's steering assist is steering, the mouse does not fight it.
function ModeMachine:steersWithMouse(assistActive)
    return self.context == "vehicle"
        and self.currentMode == "drive"
        and self.currentOverlay == nil
        and assistActive ~= true
end

function ModeMachine:looksWithMouse()
    return self.currentOverlay == nil and (self.context == "foot" or self.currentMode == "look")
end

function ModeMachine:toolWithMouse()
    return self.currentMode == "tool" and self.currentOverlay == nil
end

-- CTL-9: modes persist per savegame. Tool is saved as drive.
function ModeMachine:serialize()
    return { vehicleMode = self.vehicleMode }
end

function ModeMachine:restore(saved)
    if type(saved) ~= "table" then
        return
    end
    local mode = saved.vehicleMode
    if mode ~= "drive" and mode ~= "look" then
        return
    end
    self:apply(function()
        self.vehicleMode = mode
        if self.context == "vehicle" then
            self:enter(mode)
        end
    end)
end

-- CTL-6: an icon plus a word, never colour alone. An open overlay does not change it.
function ModeMachine:describe()
    return { icon = "mode_" .. self.currentMode, stringId = "mode." .. self.currentMode }
end

Taca.ModeMachine = ModeMachine
