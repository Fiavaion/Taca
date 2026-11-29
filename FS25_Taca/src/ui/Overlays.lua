-- Owns which overlay is open. Views register themselves; commands open and close them
-- through this one controller, so cursor, pause and input routing are handled in one place.
--
-- A view is a table with these optional methods:
--   view.usesCursor            true: the real mouse cursor is shown and clicks carry a position
--                              false: the view tracks the pointer itself from mouse movement
--   view:onOpen(params, state) view:onClose()
--   view:update(dtMs, state)   view:draw(state)
--   view:pointer(x, y)         cursor position in reference pixels
--   view:click(x, y, state)    primary click
--   view:describeAt(x, y)      -> { stringId, args } | nil, for "Read this" (SPK-2)

local Overlays = {}
Overlays.__index = Overlays

function Overlays.new(services)
    local self = setmetatable({}, Overlays)
    self.services = services
    self.views = {}
    self.name = nil
    self.pausedByUs = false
    return self
end

function Overlays:register(name, view)
    self.views[name] = view
end

function Overlays:current()
    return self.name
end

function Overlays:view()
    return self.name and self.views[self.name] or nil
end

local function callView(view, method, ...)
    local fn = view and view[method]
    if fn == nil then
        return nil
    end
    local ok, a, b = Taca.Safe.call("view." .. method, fn, view, ...)
    if ok then
        return a, b
    end
    return nil
end

function Overlays:leaveCurrent(keepCursor)
    local view = self:view()
    if view == nil then
        return
    end
    local ports = self.services.ports
    callView(view, "onClose")
    if view.usesCursor and not keepCursor then
        ports.input.setCursor(false)
    end
    -- BRD-7: only undo a pause this controller made, never one the player made.
    if self.pausedByUs then
        ports.game.setPaused(false)
        self.pausedByUs = false
    end
    self.name = nil
end

function Overlays:open(name, params, state)
    local view = self.views[name]
    if view == nil then
        return false, "not_found"
    end
    if self.name == name then
        return true
    end
    self:leaveCurrent()

    local services = self.services
    if not services.modes:openOverlay(name) then
        return false, "not_supported"
    end
    self.name = name
    if view.usesCursor then
        services.ports.input.setCursor(true)
        -- BRD-7: full-screen overlays hide the road, so the game pauses unless turned off.
        if services.settings:get("board.pause") and not services.ports.game.isPaused() then
            services.ports.game.setPaused(true)
            self.pausedByUs = true
        end
    end
    callView(view, "onOpen", params or {}, state)
    return true
end

function Overlays:close()
    if self.name == nil then
        return false, "already"
    end
    self:leaveCurrent()
    self.services.modes:closeOverlay()
    return true
end

-- The game's own menu has opened on top. The open overlay closes, but the cursor is the
-- menu's now and is left showing; the game hides it again when the menu closes.
function Overlays:yieldToMenu()
    if self.name == nil then
        return
    end
    self:leaveCurrent(true)
    self.services.modes:closeOverlay()
end

function Overlays:toggle(name, params, state)
    if self.name == name then
        return self:close()
    end
    return self:open(name, params, state)
end

function Overlays:update(dtMs, state)
    callView(self:view(), "update", dtMs, state)
end

function Overlays:draw(state)
    callView(self:view(), "draw", state)
end

function Overlays:pointer(x, y)
    callView(self:view(), "pointer", x, y)
end

-- Returns true when an overlay is open: the click belongs to it and must not reach the game
-- (ACT-6), whether or not it landed on a control.
function Overlays:click(x, y, state)
    local view = self:view()
    if view == nil then
        return false
    end
    callView(view, "click", x, y, state)
    return true
end

function Overlays:describeAt(x, y)
    return callView(self:view(), "describeAt", x, y)
end

Taca.Overlays = Overlays
