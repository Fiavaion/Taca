-- Builds the `services` table the command layer runs on (ARCHITECTURE §9 "Services"), with the
-- real core models, the simulated farm behind `ports`, and the whole catalogue registered.
-- Overlays are a recording stand-in: the `ui` group loads after `commands`.

local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

local Helper = {}

local function fakeSettings(values)
    local settings = { values = values }
    function settings:get(key)
        return self.values[key]
    end
    function settings:set(key, value)
        self.values[key] = value
    end
    return settings
end

local function fakeOverlays(modes)
    local overlays = { calls = {}, name = nil, views = {} }
    function overlays:open(name, params, state)
        self.calls[#self.calls + 1] = { "open", name, params, state }
        if self.name == name then
            return true
        end
        if not modes:openOverlay(name) then
            return false, "not_supported"
        end
        self.name = name
        return true
    end
    function overlays:close()
        self.calls[#self.calls + 1] = { "close" }
        if self.name == nil then
            return false, "already"
        end
        self.name = nil
        modes:closeOverlay()
        return true
    end
    function overlays:toggle(name, params, state)
        self.calls[#self.calls + 1] = { "toggle", name, params, state }
        if self.name == name then
            return self:close()
        end
        return self:open(name, params, state)
    end
    function overlays:current()
        return self.name
    end
    function overlays:view()
        return self.name and self.views[self.name] or nil
    end
    return overlays
end

-- options.minIntervalMs: the registry's rate limit (default 0, so a spec can press the same
-- command twice without moving time; the registry spec covers the limit itself).
function Helper.new(options)
    options = options or {}
    Load.upTo("commands")
    local ports, world = FakePorts.new()
    local reg = Taca.CommandRegistry.new({ minIntervalMs = options.minIntervalMs or 0 })
    local modes = Taca.ModeMachine.new()
    local services = {
        ports = ports,
        registry = reg,
        modes = modes,
        speed = Taca.SpeedSetpoint.new(),
        pace = Taca.WalkPace.new(),
        toolAxes = Taca.ToolAxes.new(),
        fleet = Taca.FleetModel.new(),
        attention = Taca.AttentionModel.new(),
        settings = fakeSettings({ ["input.smartClick"] = false, ["board.pause"] = false }),
        overlays = fakeOverlays(modes),
        flags = {},
        -- Off, as with no companion program; a spec switches `on` and adds what it needs.
        speech = {
            on = false,
            enabled = function(self)
                return self.on
            end,
        },
        voice = {
            on = false,
            enabled = function(self)
                return self.on
            end,
        },
    }
    services.sequencer = Taca.Sequencer.new(reg)
    services.state = function()
        return Taca.StateBuilder.build(services)
    end
    services.dispatch = function(id, args, source)
        return reg:dispatch(id, services.state(), args, source or "test")
    end

    local h = {
        ports = ports,
        world = world,
        reg = reg,
        services = services,
        count = Taca.Commands.registerAll(reg, services),
        finished = {},
    }
    services.sequencer:onFinish(function(result)
        h.finished[#h.finished + 1] = result
    end)

    -- Dispatch as the console would (M1: "runs from the console").
    function h.run(id, args, source)
        return services.dispatch(id, args, source or "console")
    end

    -- Move the farm's clock on and give the sequencer a fresh look, as one game frame would.
    function h.tick(ms)
        world:advance(ms)
        services.sequencer:update(services.state())
    end

    -- Frames of `stepMs` until the running sequence ends or `limitMs` passes.
    function h.settle(stepMs, limitMs)
        local spent = 0
        while services.sequencer:isRunning() and spent < limitMs do
            h.tick(stepMs)
            spent = spent + stepMs
        end
        return spent
    end

    -- A tractor the player sits in, with any extra fields from `def`.
    function h.tractor(def)
        local spec = { id = "t1", name = "Fendt 942 Vario" }
        for key, value in pairs(def or {}) do
            spec[key] = value
        end
        local vehicle = world:addVehicle(spec)
        world:enter(vehicle.id)
        return vehicle
    end

    -- A port that accepts the call and changes nothing: a game that silently ignores it.
    function h.ignore(group, name)
        ports[group][name] = function()
            return true
        end
    end

    return h
end

return Helper
