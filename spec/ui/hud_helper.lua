-- Shared set-up for the HUD and Action Wheel specs: real models, a real registry with stub
-- commands for every wheel slot, a real Overlays with the wheel registered, and a
-- `dispatch` that records what was sent and whether the wheel was already closed.

local FakePorts = require("spec.support.fake_ports")

local Helper = {}

local SCREEN_W = 1920
local SCREEN_H = 1080

-- Call after Load.upTo("ui").
function Helper.build()
    local ports, world = FakePorts.new()
    local settings = {
        values = {
            ["ui.scalePct"] = 100,
            ["toast.sound"] = true,
            ["input.smartClick"] = false,
            ["board.pause"] = true,
        },
    }
    function settings:get(key)
        return self.values[key]
    end

    local registry = Taca.CommandRegistry.new()
    local services = {
        ports = ports,
        registry = registry,
        settings = settings,
        modes = Taca.ModeMachine.new(),
        speed = Taca.SpeedSetpoint.new(),
        pace = Taca.WalkPace.new(),
        toasts = Taca.Toasts.new(),
        sequencer = Taca.Sequencer.new(registry),
        blocked = {},
        sent = {},
    }
    services.overlays = Taca.Overlays.new(services)

    function services.dispatch(id, args, source)
        services.sent[#services.sent + 1] = {
            id = id,
            args = args,
            source = source,
            wheelClosed = services.overlays:current() ~= "wheel",
        }
        return { id = id, ok = true, source = source }
    end

    local onFoot = {}
    for _, ring in ipairs(Taca.WheelConfig.RINGS.foot) do
        for _, slice in ipairs(ring) do
            onFoot[slice.id] = true
        end
    end
    for _, id in ipairs(Taca.WheelConfig.commandIds()) do
        local context = onFoot[id] and "foot" or "vehicle"
        if id == "wheel.more" then
            context = "any"
        end
        registry:register({
            id = id,
            icon = "icon_" .. (string.gsub(id, "%.", "_")),
            string = "cmd." .. id,
            context = context,
            canRun = function()
                local reason = services.blocked[id]
                if reason ~= nil then
                    return false, reason
                end
                return true
            end,
            run = function()
                return true
            end,
        })
    end
    registry:register({
        id = "test.step",
        icon = "icon_test",
        string = "cmd.vehicle.stop",
        context = "any",
        run = function()
            return true
        end,
    })

    services.wheel = Taca.ActionWheel.new(services)
    services.overlays:register("wheel", services.wheel)
    services.overlays:register("board", { usesCursor = true })
    return services, world
end

-- A state snapshot for the context; the mode machine follows it.
function Helper.state(services, context)
    services.modes:setContext(context)
    if context == "vehicle" then
        return {
            nowMs = 0,
            context = "vehicle",
            vehicle = { workerActive = false, assistActive = false },
        }
    end
    return { nowMs = 0, context = "foot" }
end

-- Draw calls of one kind, in order.
function Helper.ops(world, op)
    local found = {}
    for index = 1, #world.draw do
        if world.draw[index].op == op then
            found[#found + 1] = world.draw[index]
        end
    end
    return found
end

function Helper.texts(world)
    local out = {}
    for _, call in ipairs(Helper.ops(world, "text")) do
        out[#out + 1] = call.text
    end
    return out
end

function Helper.hasText(world, text)
    for _, call in ipairs(Helper.ops(world, "text")) do
        if call.text == text then
            return true
        end
    end
    return false
end

function Helper.hasIcon(world, icon)
    for _, call in ipairs(Helper.ops(world, "icon")) do
        if call.icon == icon then
            return true
        end
    end
    return false
end

-- True when every drawn rectangle, frame, icon and text lies on the 1920 x 1080 screen.
-- Returns false and the offending call otherwise.
function Helper.onScreen(ports, world)
    local eps = 0.001
    local function inside(x, y, w, h)
        return x >= -eps and y >= -eps and x + w <= SCREEN_W + eps and y + h <= SCREEN_H + eps
    end
    for index = 1, #world.draw do
        local call = world.draw[index]
        local ok = true
        if call.op == "rect" or call.op == "frame" then
            ok = inside(call.x, call.y, call.w, call.h)
        elseif call.op == "icon" then
            ok = inside(call.x, call.y, call.size, call.size)
        elseif call.op == "text" then
            local width = ports.render.textWidth(call.size, call.text, call.bold)
            local left = call.x
            if call.align == "center" then
                left = call.x - width / 2
            elseif call.align == "right" then
                left = call.x - width
            end
            ok = inside(left, call.y, width, call.size)
        end
        if not ok then
            return false, call
        end
    end
    return true
end

return Helper
