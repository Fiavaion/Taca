-- Builds the whole mod on the simulated farm and drives it the way the engine does: one
-- `update` and one `draw` per frame, discrete inputs through `app:input`, the cursor through
-- `app:pointer`. Scenario specs use only these, plus what the simulated farm itself reports.
--
--   local ctx = AppHelper.new({ setup = function(world) ... end })
--   ctx:frame()            -- advance 16 ms, update, draw
--   ctx:click("Close")     -- find the button by its words, point at it, press the main click
--   ctx:openWheel(); ctx:wheelPick("work.start")

local Load = require("spec.support.load")
local FakePorts = require("spec.support.fake_ports")

local Helper = {}

local Ctx = {}
Ctx.__index = Ctx

local function deepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local out = {}
    for key, inner in pairs(value) do
        out[key] = deepCopy(inner)
    end
    return out
end

local function build(ctx, options)
    ctx.ports, ctx.world = FakePorts.new()
    if options.settings ~= nil then
        ctx.world.settings = deepCopy(options.settings)
    end
    if options.save ~= nil then
        ctx.world.save = deepCopy(options.save)
    end
    if options.setup ~= nil then
        options.setup(ctx.world)
    end
    ctx.app = Taca.App.new(ctx.ports, { version = "0.1.0-test" })
    if options.start ~= false then
        ctx.app:start()
    end
    return ctx
end

-- options.setup(world): runs before the app starts (add vehicles, fields, a saved game).
-- options.settings / options.save: pre-filled files. options.start = false: do not start.
function Helper.new(options)
    options = options or {}
    Load.upTo("app")
    local ctx = setmetatable({}, Ctx)
    ctx.log = Load.captureLog(options.logLevel or "warn")
    ctx.seen = {}
    ctx.lastTexts = {}
    ctx.frameCount = 0
    return build(ctx, options)
end

-- A brand-new app on a brand-new world that holds the first one's settings file and saved
-- game, as a reload of the save would. Log and drawn-text records carry over.
function Helper.reload(old, options)
    options = options or {}
    local ctx = setmetatable({}, Ctx)
    ctx.log = old.log
    ctx.seen = old.seen
    ctx.lastTexts = {}
    ctx.frameCount = 0
    old.app:stop()
    return build(ctx, {
        settings = old.world.settings,
        save = old.world.save,
        setup = options.setup,
        start = options.start,
    })
end

---------------------------------------------------------------------------------- frames

function Ctx:collect()
    self.lastTexts = {}
    for _, op in ipairs(self.world.draw) do
        if op.op == "text" then
            self.lastTexts[#self.lastTexts + 1] = op.text
            self.seen[op.text] = true
        end
    end
end

-- One game frame: time moves on, the mod updates, the screen is cleared and drawn.
function Ctx:frame(ms)
    ms = ms or 16
    self.world:advance(ms)
    self.app:update(ms)
    self.world.draw = {}
    self.app:draw()
    self.frameCount = self.frameCount + 1
    self:collect()
end

function Ctx:frames(count, ms)
    for _ = 1, count do
        self:frame(ms)
    end
end

-- Runs frames until `done()` is true or `limitMs` of game time has passed. Returns the time
-- spent, or nil when the limit was reached first.
function Ctx:runUntil(done, limitMs, stepMs)
    local step = stepMs or 16
    local spent = 0
    while spent <= limitMs do
        if done() then
            return spent
        end
        self:frame(step)
        spent = spent + step
    end
    return nil
end

-- The mouse moves by (dx, dy) for `count` frames (default 1), then rests.
function Ctx:move(dx, dy, count)
    self.world:setMouse(dx, dy or 0)
    self:frames(count or 1)
    self.world:setMouse(0, 0)
end

-- One discrete input, then a frame. Returns whether Taca used the input.
function Ctx:press(name)
    local used = self.app:input(name)
    self:frame()
    return used
end

-- The same input without a frame after it.
function Ctx:input(name)
    return self.app:input(name)
end

---------------------------------------------------------------------------------- reading

function Ctx:overlay()
    return self.app.services.overlays:current()
end

function Ctx:view()
    return self.app.services.overlays:view()
end

-- The vehicle the player is in, as the simulated game holds it.
function Ctx:vehicle()
    return self.world:vehicle()
end

function Ctx:texts()
    return self.lastTexts
end

function Ctx:hasText(text)
    for _, shown in ipairs(self.lastTexts) do
        if shown == text then
            return true
        end
    end
    return false
end

-- True when any drawn text of the last frame contains `part`.
function Ctx:hasTextWith(part)
    for _, shown in ipairs(self.lastTexts) do
        if shown:find(part, 1, true) ~= nil then
            return true
        end
    end
    return false
end

function Ctx:icons()
    local out = {}
    for _, op in ipairs(self.world.draw) do
        if op.op == "icon" then
            out[#out + 1] = op
        end
    end
    return out
end

-- Every distinct text drawn so far that looks like a raw string id ("board.title").
function Ctx:rawTexts()
    local out = {}
    for text in pairs(self.seen) do
        if text:match("^%l+%.[%l%.]+$") ~= nil or text:find("{", 1, true) ~= nil then
            out[#out + 1] = text
        end
    end
    table.sort(out)
    return out
end

-- Log lines at level ERROR, and "missing id" warnings from the string table.
function Ctx:badLogLines()
    local out = {}
    for _, line in ipairs(self.log) do
        if line:find("ERROR", 1, true) ~= nil or line:find("missing id", 1, true) ~= nil then
            out[#out + 1] = line
        end
    end
    return out
end

---------------------------------------------------------------------------------- buttons

-- Every hit target of the open view, including a tag editor inside the picker.
function Ctx:targets()
    local view = self:view()
    local all = {}
    if view == nil or view.targets == nil then
        return all
    end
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

-- A button is found by the words on it, as a person would.
function Ctx:button(text)
    for _, target in ipairs(self:targets()) do
        if target.action ~= nil and target.text == text then
            return target
        end
    end
    return nil
end

function Ctx:buttonByKey(key)
    for _, target in ipairs(self:targets()) do
        if target.key == key then
            return target
        end
    end
    return nil
end

-- Every target whose key starts with `prefix`.
function Ctx:withPrefix(prefix)
    local out = {}
    for _, target in ipairs(self:targets()) do
        if target.key:sub(1, #prefix) == prefix then
            out[#out + 1] = target
        end
    end
    return out
end

function Ctx:clickAt(x, y)
    self.app:pointer(x, y)
    local used = self.app:input("primary")
    self:frame()
    return used
end

function Ctx:clickTarget(target)
    assert(target ~= nil, "no such button on screen")
    return self:clickAt(target.rect.x + target.rect.w / 2, target.rect.y + target.rect.h / 2)
end

function Ctx:click(text)
    local target = self:button(text)
    assert(target ~= nil, "no button reads '" .. text .. "'")
    return self:clickTarget(target)
end

function Ctx:clickKey(key)
    local target = self:buttonByKey(key)
    assert(target ~= nil and target.action ~= nil, "no button with key " .. key)
    return self:clickTarget(target)
end

---------------------------------------------------------------------------------- the wheel

-- Opens the Action Wheel with its own input and draws it.
function Ctx:openWheel()
    assert(self.app:input("wheel") == true, "the wheel input was not used")
    self:frame()
    assert(self:overlay() == "wheel", "the wheel did not open")
end

-- Position of the command in the open ring, or nil.
function Ctx:wheelIndex(commandId)
    for index, slice in ipairs(self:view().sliceList) do
        if slice.id == commandId then
            return index
        end
    end
    return nil
end

-- Moves the wheel's pointer with mouse movement alone until it points into the slice of
-- `commandId`, whatever it pointed at before.
function Ctx:wheelPoint(commandId)
    local index = self:wheelIndex(commandId)
    assert(index ~= nil, commandId .. " is not on the open ring")
    local sectors = Taca.WheelLayout.sectors(self:view().sliceList)
    local radians = math.rad(sectors[index].centre)
    local screenW, screenH = self.ports.render.screen()
    local far = 20000
    self.world:setMouse(math.sin(radians) * far / screenW, -math.cos(radians) * far / screenH)
    self:frame()
    self.world:setMouse(0, 0)
    assert(self:view().selected == index, "the pointer is not in the slice of " .. commandId)
end

-- Points at the slice and clicks. Returns whether the click was used.
function Ctx:wheelPick(commandId)
    self:wheelPoint(commandId)
    return self:press("primary")
end

-- The rectangle of a slice's tile at the wheel's current size.
function Ctx:wheelTile(commandId)
    local view = self:view()
    local m = view:metrics()
    local tiles = Taca.WheelLayout.tiles(m.cx, m.cy, view.sliceList, m.radius, m.tile)
    return tiles[self:wheelIndex(commandId)]
end

-- True when a drawn icon sits wholly inside the rectangle.
function Ctx:iconInside(iconId, rect)
    for _, op in ipairs(self:icons()) do
        if
            op.icon == iconId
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

---------------------------------------------------------------------------------- console

-- What the player's console answers to `tacaRun <text>`.
function Ctx:run(text)
    return self.world.console.tacaRun.fn(text)
end

-- A standard farm: a tractor with a folding seeder, in the yard.
function Helper.tractor(world, id, def)
    local spec = { id = id or "t1", name = "Fendt 942 Vario" }
    for key, value in pairs(def or {}) do
        spec[key] = value
    end
    return world:addVehicle(spec)
end

function Helper.seeder(world, vehicleId, def)
    local spec = { id = "s1", name = "Seeder", kind = "seeder", canFold = true, workKph = 12 }
    for key, value in pairs(def or {}) do
        spec[key] = value
    end
    return world:addTool(vehicleId, spec)
end

Helper.deepCopy = deepCopy

return Helper
