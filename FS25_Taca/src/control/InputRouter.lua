-- Decides what one discrete input means right now and dispatches the command for it. This is
-- the only place inputs are mapped to commands (D7); the engine side only knows input names.
--
-- `handle` returns true when the input was Taca's in this situation, whatever the command's
-- result, and false when Taca has no use for it and the game should have it.

local InputRouter = {}
InputRouter.__index = InputRouter

InputRouter.INPUTS = {
    "primary",
    "look",
    "tool",
    "wheel",
    "board",
    "stop",
    "faster",
    "slower",
    "read",
    "again",
    "listen",
}

local KNOWN = {}
for index = 1, #InputRouter.INPUTS do
    KNOWN[InputRouter.INPUTS[index]] = true
end

function InputRouter.new(services)
    local self = setmetatable({}, InputRouter)
    self.services = services
    self.x = 0
    self.y = 0
    return self
end

-- Cursor position in reference pixels; only matters under a cursor overlay.
function InputRouter:setPointer(x, y)
    self.x = x
    self.y = y
end

local function send(self, id)
    return self.services.dispatch(id, {}, "input")
end

-- CTL-3: Stop is one action away in every state, under every overlay.
local function stop(self, state)
    if state.context == "vehicle" then
        send(self, "vehicle.stop")
    else
        send(self, "walk.stop")
    end
    return true
end

-- CTL-12: the main button runs the hinted action. With smart click off, or nothing hinted,
-- the click is the game's and Taca says nothing about it.
local function smartClick(self, state)
    if not self.services.registry:canRun("smart.click", state) then
        return false
    end
    send(self, "smart.click")
    return true
end

-- SPK-2..4: the speech and voice buttons mean the same in every state and under every screen.
local SPEECH = { read = "speech.read", again = "speech.again", listen = "voice.listen" }

-- ACT-6: while an overlay is open every input belongs to Taca and none reaches the game;
-- steering and the speed setpoint hold.
local function underOverlay(self, name, state)
    if name == "primary" then
        self.services.overlays:click(self.x, self.y, state)
    elseif name == "look" then
        -- The second mouse button backs out, as it does in the game's own menus.
        send(self, "overlay.close")
    elseif name == "wheel" then
        send(self, "game.wheel")
    elseif name == "board" then
        send(self, "game.board")
    elseif name == "stop" then
        stop(self, state)
    end
    return true
end

local IN_VEHICLE = {
    look = "mode.look",
    tool = "mode.tool",
    wheel = "game.wheel",
    board = "game.board",
}

local function inVehicle(self, name, state)
    if name == "stop" then
        return stop(self, state)
    end
    if name == "primary" then
        if state.mode == "tool" then
            -- CTL-8: in tool mode one click moves on to the next pair of axes.
            send(self, "mode.toolaxes")
            return true
        end
        return smartClick(self, state)
    end
    if name == "faster" or name == "slower" then
        local id = name == "faster" and "vehicle.speed.up" or "vehicle.speed.down"
        -- With a worker driving the wheel is the game's again.
        return send(self, id).reason ~= "worker_active"
    end
    local id = IN_VEHICLE[name]
    if id == nil then
        return false
    end
    send(self, id)
    return true
end

local ON_FOOT = {
    wheel = "game.wheel",
    board = "game.board",
    faster = "walk.faster",
    slower = "walk.slower",
}

local function onFoot(self, name, state)
    if name == "stop" then
        return stop(self, state)
    end
    if name == "primary" then
        return smartClick(self, state)
    end
    local id = ON_FOOT[name]
    if id == nil then
        return false
    end
    send(self, id)
    return true
end

function InputRouter:handle(name, state)
    if not KNOWN[name] then
        return false
    end
    -- One of the game's own menus is open: every input is the menu's, even if a Taca
    -- overlay has not yet made way for it.
    if self.services.ports.game.context() == "menu" then
        return false
    end
    if SPEECH[name] ~= nil then
        send(self, SPEECH[name])
        return true
    end
    if state.overlay ~= nil then
        return underOverlay(self, name, state)
    end
    if state.context == "vehicle" then
        return inVehicle(self, name, state)
    end
    return onFoot(self, name, state)
end

Taca.InputRouter = InputRouter
