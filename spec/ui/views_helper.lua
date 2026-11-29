-- Shared set-up for the full-screen view specs: a real overlay controller with the four views
-- registered, real models, fake ports, and helpers to find a drawn button and click it.
-- Specs read what a view drew from `world.draw` and what it asked the game to do from
-- `ctx.calls` (every `services.dispatch`).

local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

local Helper = {}

local Ctx = {}
Ctx.__index = Ctx

-- `options.scanner` is passed to FieldScanner.new. The default scans every field on the first
-- draw, so a spec sees finished results unless it asks for slow scanning.
function Helper.new(options)
    options = options or {}
    Load.upTo("ui")
    local ports, world = FakePorts.new()
    local ctx = setmetatable({ ports = ports, world = world, calls = {} }, Ctx)
    ctx.log = Load.captureLog("warn")

    local settings = { values = Taca.SettingsSchema.defaults(), writes = {} }
    function settings:get(key)
        return self.values[key]
    end
    function settings:set(key, value)
        self.values[key] = value
        self.writes[#self.writes + 1] = key
        return true
    end

    local services = { ports = ports, settings = settings }
    services.modes = Taca.ModeMachine.new()
    services.attention = Taca.AttentionModel.new()
    services.jobs = Taca.JobsModel.new()
    services.scanner =
        Taca.FieldScanner.new(options.scanner or { perFrame = 1000, everyFrames = 1 })
    services.fleet = Taca.FleetModel.new()
    services.activity = Taca.ActivityLog.new()
    services.registry = {}
    services.vehicles = function()
        return ports.fleet.list()
    end
    services.advice = function()
        return Taca.FieldAdvice.fromScans(services.scanner:results(), ports.fields.rules())
    end
    services.overlays = Taca.Overlays.new(services)
    services.dispatch = function(id, args, source)
        ctx.calls[#ctx.calls + 1] = {
            id = id,
            args = args,
            source = source,
            overlay = services.overlays:current(),
        }
        if id == "overlay.close" then
            services.overlays:close()
        end
        return { id = id, ok = true }
    end
    services.overlays:register("board", Taca.FarmBoard.new(services))
    services.overlays:register("picker", Taca.VehiclePicker.new(services))
    services.overlays:register("resume", Taca.ResumeCard.new(services))
    services.overlays:register("settings", Taca.SettingsView.new(services))
    ctx.services = services
    ctx.settings = settings
    return ctx
end

function Helper.vehicle(world, id, name, extra)
    local def = { id = id, name = name }
    for key, value in pairs(extra or {}) do
        def[key] = value
    end
    return world:addVehicle(def)
end

function Ctx:open(name, params)
    self.services.overlays:open(name, params, {})
    self:draw()
end

-- One frame: the app's own tick moves the field scan on, then the open view draws.
function Ctx:draw()
    local ports = self.ports
    self.services.scanner:update(ports.clock.nowMs(), function(field)
        return ports.fields.scan(field.id)
    end)
    self.world.draw = {}
    self.services.overlays:draw(Taca.StateBuilder.build(self.services))
end

function Ctx:view()
    return self.services.overlays:view()
end

function Ctx:current()
    return self.services.overlays:current()
end

-- Every hit target of the open view, including a tag editor drawn inside the picker.
function Ctx:targets()
    local view = self:view()
    local all = {}
    for _, target in ipairs(view.targets) do
        all[#all + 1] = target
    end
    if view.editor ~= nil and view.editing ~= nil then
        for _, target in ipairs(view.editor.targets) do
            all[#all + 1] = target
        end
    end
    return all
end

function Ctx:actionable()
    local out = {}
    for _, target in ipairs(self:targets()) do
        if target.action ~= nil then
            out[#out + 1] = target
        end
    end
    return out
end

-- The first target (in drawing order) whose key starts with `prefix`.
function Ctx:byKey(key)
    for _, target in ipairs(self:targets()) do
        if target.key == key then
            return target
        end
    end
    return nil
end

function Ctx:withPrefix(prefix)
    local out = {}
    for _, target in ipairs(self:targets()) do
        if target.key:sub(1, #prefix) == prefix then
            out[#out + 1] = target
        end
    end
    return out
end

-- Buttons are found by the words on them, as a person would.
function Ctx:button(text)
    for _, target in ipairs(self:actionable()) do
        if target.text == text then
            return target
        end
    end
    return nil
end

function Ctx:buttons(text)
    local out = {}
    for _, target in ipairs(self:actionable()) do
        if target.text == text then
            out[#out + 1] = target
        end
    end
    return out
end

function Ctx:centre(target)
    return target.rect.x + target.rect.w / 2, target.rect.y + target.rect.h / 2
end

-- Move the pointer onto a target and click its centre, then redraw as the game would.
function Ctx:click(target)
    assert(target ~= nil, "no such button")
    local x, y = self:centre(target)
    self.services.overlays:pointer(x, y)
    self.services.overlays:click(x, y, {})
    self:draw()
end

function Ctx:hover(target)
    local x, y = self:centre(target)
    self.services.overlays:pointer(x, y)
    self:draw()
end

function Ctx:describe(target)
    local x, y = self:centre(target)
    return self.services.overlays:describeAt(x, y)
end

function Ctx:texts()
    local out = {}
    for _, op in ipairs(self.world.draw) do
        if op.op == "text" then
            out[#out + 1] = op.text
        end
    end
    return out
end

function Ctx:hasText(text)
    for _, shown in ipairs(self:texts()) do
        if shown == text then
            return true
        end
    end
    return false
end

-- True when an icon with this id was drawn wholly inside the rectangle.
function Ctx:iconIn(iconId, rect)
    for _, op in ipairs(self.world.draw) do
        if
            op.op == "icon"
            and op.icon == iconId
            and op.x >= rect.x - 0.01
            and op.y >= rect.y - 0.01
            and op.x + op.size <= rect.x + rect.w + 0.01
            and op.y + op.size <= rect.y + rect.h + 0.01
        then
            return true
        end
    end
    return false
end

-- True when a frame was drawn around exactly this rectangle.
function Ctx:frameAround(rect)
    for _, op in ipairs(self.world.draw) do
        if
            op.op == "frame"
            and math.abs(op.x - rect.x) < 0.01
            and math.abs(op.y - rect.y) < 0.01
            and math.abs(op.w - rect.w) < 0.01
            and math.abs(op.h - rect.h) < 0.01
        then
            return true
        end
    end
    return false
end

-- Every drawn thing that reaches outside the screen.
function Ctx:offScreen()
    local screenW, screenH = self.ports.render.screen()
    local out = {}
    for _, op in ipairs(self.world.draw) do
        local left, top, right, bottom
        if op.op == "text" then
            local width = self.ports.render.textWidth(op.size, op.text, op.bold)
            left, right = op.x, op.x + width
            if op.align == "center" then
                left, right = op.x - width / 2, op.x + width / 2
            elseif op.align == "right" then
                left, right = op.x - width, op.x
            end
            top, bottom = op.y, op.y + op.size
        elseif op.op == "icon" then
            left, top, right, bottom = op.x, op.y, op.x + op.size, op.y + op.size
        else
            left, top, right, bottom = op.x, op.y, op.x + op.w, op.y + op.h
        end
        if left < -0.01 or top < -0.01 or right > screenW + 0.01 or bottom > screenH + 0.01 then
            out[#out + 1] = op
        end
    end
    return out
end

-- Every actionable rectangle that reaches outside the screen.
function Ctx:targetsOffScreen()
    local screenW, screenH = self.ports.render.screen()
    local out = {}
    for _, target in ipairs(self:targets()) do
        local rect = target.rect
        if
            rect.x < -0.01
            or rect.y < -0.01
            or rect.x + rect.w > screenW + 0.01
            or rect.y + rect.h > screenH + 0.01
        then
            out[#out + 1] = target
        end
    end
    return out
end

-- Drawn words that are really string ids or unfilled placeholders.
function Ctx:rawTexts()
    local out = {}
    for _, text in ipairs(self:texts()) do
        if Taca.Strings.TABLES.en[text] ~= nil or text:find("{", 1, true) ~= nil then
            out[#out + 1] = text
        end
    end
    return out
end

-- The size of each distinct text drawn now (the largest, when a text is drawn twice).
function Ctx:textSizes()
    local sizes = {}
    for _, op in ipairs(self.world.draw) do
        if op.op == "text" and (sizes[op.text] == nil or op.size > sizes[op.text]) then
            sizes[op.text] = op.size
        end
    end
    return sizes
end

-- Texts drawn smaller than they were in `base` (a `textSizes` taken at 100%) times `scale`.
function Ctx:belowScale(base, scale)
    local out = {}
    for text, size in pairs(self:textSizes()) do
        if base[text] ~= nil and size < base[text] * scale - 0.001 then
            out[#out + 1] = text
        end
    end
    return out
end

-- Drawn texts that were cut short to fit.
function Ctx:shortened()
    local out = {}
    for _, text in ipairs(self:texts()) do
        if text:sub(-3) == "..." then
            out[#out + 1] = text
        end
    end
    return out
end

-- Actionable targets shorter than `minimum` pixels.
function Ctx:shorterThan(minimum)
    local out = {}
    for _, target in ipairs(self:actionable()) do
        if target.rect.h < minimum - 0.01 then
            out[#out + 1] = target
        end
    end
    return out
end

return Helper
