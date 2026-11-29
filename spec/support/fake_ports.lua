-- A small simulated farm behind the `ports` interface (docs/ARCHITECTURE.md §5), so commands,
-- control loops, the UI and the whole App run in specs without the game.
--
--   local ports, world = FakePorts.new()
--   world:addVehicle({ id = "t1", name = "Fendt 942 Vario" })
--   world:addTool("t1", { id = "s1", name = "Seeder", kind = "seeder", canFold = true })
--   world:enter("t1")
--
-- Every port call is appended to `world.calls` as { name, ... } for assertions.

local FakePorts = {}

local World = {}
World.__index = World

local function copy(value)
    if type(value) ~= "table" then
        return value
    end
    local out = {}
    for key, inner in pairs(value) do
        out[key] = copy(inner)
    end
    return out
end

local TOOL_DEFAULTS = {
    name = "Tool",
    kind = "other",
    selected = false,
    canLower = true,
    lowered = false,
    canFold = false,
    unfolded = true,
    folding = false,
    canPower = true,
    on = false,
    canTip = false,
    tipping = false,
    hasPipe = false,
    pipeOut = false,
    hasCover = false,
    coverOpen = false,
    workKph = 12,
}

local VEHICLE_DEFAULTS = {
    name = "Tractor",
    kind = "tractor",
    speedKph = 0,
    direction = 1,
    maxKph = 50,
    motorOn = true,
    cruiseOn = false,
    cruiseKph = 0,
    lightsOn = false,
    beaconOn = false,
    workerActive = false,
    canStartWorker = true,
    assistAvailable = true,
    assistActive = false,
    assistLines = false,
    hasToolAxes = false,
    fuelPct = 80,
    damagePct = 0,
}

function World:record(name, ...)
    self.calls[#self.calls + 1] = { name, ... }
end

-- Names of the calls made, in order, optionally only those starting with `prefix`.
function World:callNames(prefix)
    local names = {}
    for index = 1, #self.calls do
        local name = self.calls[index][1]
        if prefix == nil or name:sub(1, #prefix) == prefix then
            names[#names + 1] = name
        end
    end
    return names
end

function World:lastCall(name)
    for index = #self.calls, 1, -1 do
        if self.calls[index][1] == name then
            return self.calls[index]
        end
    end
    return nil
end

function World:clearCalls()
    self.calls = {}
end

function World:addVehicle(def)
    local vehicle = copy(VEHICLE_DEFAULTS)
    for key, value in pairs(def) do
        vehicle[key] = copy(value)
    end
    assert(vehicle.id, "vehicle needs an id")
    vehicle.tools = vehicle.tools or {}
    vehicle.fills = vehicle.fills or {}
    vehicle.steer = 0
    vehicle.targetKph = 0
    vehicle.targetDirection = 0
    vehicle.attachTarget = def.attachTarget
    self.vehicles[vehicle.id] = vehicle
    self.order[#self.order + 1] = vehicle.id
    return vehicle
end

function World:addTool(vehicleId, def)
    local vehicle = assert(self.vehicles[vehicleId], "unknown vehicle")
    local tool = copy(TOOL_DEFAULTS)
    for key, value in pairs(def) do
        tool[key] = copy(value)
    end
    assert(tool.id, "tool needs an id")
    if tool.canFold and def.unfolded == nil then
        tool.unfolded = false
    end
    if #vehicle.tools == 0 then
        tool.selected = true
    end
    vehicle.tools[#vehicle.tools + 1] = tool
    return tool
end

function World:vehicle(id)
    return self.vehicles[id or self.current]
end

function World:tool(vehicleId, toolId)
    local vehicle = self.vehicles[vehicleId]
    for index = 1, #vehicle.tools do
        if vehicle.tools[index].id == toolId then
            return vehicle.tools[index]
        end
    end
    return nil
end

function World:enter(id)
    assert(self.vehicles[id], "unknown vehicle")
    self.current = id
    self.context = "vehicle"
end

function World:leave()
    self.current = nil
    self.context = "foot"
end

-- Move time on. Fold transitions started with a delay complete when their time comes.
function World:advance(ms)
    self.nowMs = self.nowMs + ms
    for index = #self.pending, 1, -1 do
        local item = self.pending[index]
        if self.nowMs >= item.atMs then
            item.apply()
            table.remove(self.pending, index)
        end
    end
end

-- The game saves: every listener the mod registered runs, as the storage adapter's hook would.
function World:gameSave()
    for index = 1, #self.saveListeners do
        self.saveListeners[index]()
    end
end

function World:setMouse(dx, dy)
    self.mouse.dx = dx
    self.mouse.dy = dy or 0
end

-- A companion program starts: it writes its session file and hosts the pipe. A pipe the
-- mod held open belonged to an earlier companion and is gone.
function World:companionStart(id, protocol)
    self.bridge.session = { id = id, beat = "0", protocol = protocol or "1" }
    self.bridge.pipeHosted = true
    self.bridge.pipeOpen = false
end

-- The companion's heartbeat: the session file changes.
function World:companionBeat()
    local session = self.bridge.session
    session.beat = tostring(tonumber(session.beat) + 1)
end

-- The companion dies: the pipe goes, and its session file stays behind unchanged.
function World:companionStop()
    self.bridge.pipeHosted = false
    self.bridge.pipeOpen = false
end

function World:addJob(job)
    self.jobs[#self.jobs + 1] = copy(job)
    local vehicle = self.vehicles[job.vehicleId]
    if vehicle then
        vehicle.workerActive = true
    end
    if self.aiListener and self.aiListener.started then
        self.aiListener.started(copy(job))
    end
end

-- Stop a job the way the game would, with a reason class (see AttentionModel).
function World:stopJob(jobId, reasonClass)
    for index = 1, #self.jobs do
        local job = self.jobs[index]
        if job.jobId == jobId then
            table.remove(self.jobs, index)
            local vehicle = self.vehicles[job.vehicleId]
            if vehicle then
                vehicle.workerActive = false
            end
            if self.aiListener and self.aiListener.stopped then
                self.aiListener.stopped({
                    jobId = job.jobId,
                    vehicleId = job.vehicleId,
                    vehicleName = job.vehicleName,
                    reasonClass = reasonClass or "stopped_by_user",
                })
            end
            return true
        end
    end
    return false
end

local function selectedTool(vehicle)
    for index = 1, #vehicle.tools do
        if vehicle.tools[index].selected then
            return vehicle.tools[index], index
        end
    end
    return nil
end

-- Apply `fn(tool)` to one tool (by id), the selected tool (nil id) or every tool ("all").
local function eachTarget(vehicle, toolId, capability, fn)
    if vehicle == nil then
        return false, "no_vehicle"
    end
    if #vehicle.tools == 0 then
        return false, "no_tool"
    end
    local hit = false
    for index = 1, #vehicle.tools do
        local tool = vehicle.tools[index]
        local wanted = (toolId == "all")
            or (toolId == nil and tool.selected)
            or (toolId ~= nil and tool.id == toolId)
        if wanted and tool[capability] then
            hit = true
            local ok, reason = fn(tool)
            if ok == false then
                return false, reason
            end
        end
    end
    if not hit then
        return false, "not_supported"
    end
    return true
end

-- Tip, pipe and cover act on one tool: the selected one if it can, else the first that can.
local function firstTarget(vehicle, capability, fn)
    if vehicle == nil then
        return false, "no_vehicle"
    end
    if #vehicle.tools == 0 then
        return false, "no_tool"
    end
    local chosen = nil
    for index = 1, #vehicle.tools do
        local tool = vehicle.tools[index]
        if tool[capability] and (chosen == nil or tool.selected) then
            chosen = tool
        end
    end
    if chosen == nil then
        return false, "not_supported"
    end
    fn(chosen)
    return true
end

function FakePorts.new()
    local world = setmetatable({
        nowMs = 0,
        paused = false,
        timeScale = 1,
        context = "foot",
        current = nil,
        vehicles = {},
        order = {},
        jobs = {},
        fields = {},
        fieldScans = {},
        rules = { plough = true, lime = true, weeds = true },
        animals = {},
        mods = { "FS25_Taca" },
        calls = {},
        pending = {},
        mouse = { dx = 0, dy = 0 },
        cursor = false,
        lookEnabled = true,
        zoomEnabled = true,
        menuOpen = false,
        log = {},
        console = {},
        saveListeners = {},
        settings = {},
        save = nil,
        diag = {},
        sounds = {},
        draw = {},
        day = 1,
        minute = 480,
        foldDelayMs = 0,
        blocked = {},
        supports = { save = false, showField = false, sendWorker = false },
        enterTarget = nil,
        saves = 0,
        walk = { forward = 0, run = false },
        -- The companion's side of the bridge: its session file, the command file it writes,
        -- the pipe it hosts, and what the mod has sent (pipe lines) and written (files).
        bridge = {
            session = nil,
            command = nil,
            pipeHosted = true,
            pipeOpen = false,
            lines = {},
            files = {},
            dir = "fake/modSettings/FS25_Taca/bridge/",
        },
    }, World)

    local ports = {}

    ports.clock = {
        nowMs = function()
            return world.nowMs
        end,
    }

    ports.game = {
        isPaused = function()
            return world.paused
        end,
        setPaused = function(paused)
            world:record("game.setPaused", paused)
            world.paused = paused
            return true
        end,
        timeScale = function()
            return world.timeScale
        end,
        stepTimeScale = function(delta)
            world:record("game.stepTimeScale", delta)
            -- GameAdapter.TIME_STEPS
            local steps = { 1, 2, 5, 15, 30, 60, 120 }
            local at = 1
            for index = 1, #steps do
                if steps[index] == world.timeScale then
                    at = index
                end
            end
            at = math.max(1, math.min(#steps, at + delta))
            world.timeScale = steps[at]
            return true
        end,
        canSave = function()
            return world.supports.save
        end,
        save = function()
            world:record("game.save")
            if not world.supports.save then
                return false, "not_supported"
            end
            if world.blocked.save then
                return false, "busy"
            end
            world.saves = world.saves + 1
            return true
        end,
        day = function()
            return world.day, world.minute
        end,
        loadedMods = function()
            return copy(world.mods)
        end,
        context = function()
            return world.menuOpen and "menu" or world.context
        end,
        info = function()
            return {
                modVersion = "0.0.0-test",
                gameVersion = "fake",
                hooks = {},
                actions = {},
                specializations = {},
            }
        end,
        log = function(line)
            world.log[#world.log + 1] = line
        end,
        registerConsole = function(name, help, fn)
            world:record("game.registerConsole", name)
            world.console[name] = { help = help, fn = fn }
            return true
        end,
    }

    ports.vehicle = {
        snapshot = function()
            local vehicle = world:vehicle()
            if vehicle == nil then
                return nil
            end
            return copy(vehicle)
        end,
        setMotor = function(on)
            world:record("vehicle.setMotor", on)
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            vehicle.motorOn = on
            return true
        end,
        setSteer = function(axis)
            world:record("vehicle.setSteer", axis)
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            vehicle.steer = axis
            return true
        end,
        setTargetSpeed = function(kph, direction)
            world:record("vehicle.setTargetSpeed", kph, direction)
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            vehicle.targetKph = kph
            vehicle.targetDirection = direction
            vehicle.speedKph = kph
            if direction ~= 0 then
                vehicle.direction = direction
            end
            return true
        end,
        stop = function()
            world:record("vehicle.stop")
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            vehicle.targetKph = 0
            vehicle.targetDirection = 0
            vehicle.speedKph = 0
            vehicle.cruiseOn = false
            return true
        end,
        setLights = function(on)
            world:record("vehicle.setLights", on)
            world:vehicle().lightsOn = on
            return true
        end,
        setBeacon = function(on)
            world:record("vehicle.setBeacon", on)
            world:vehicle().beaconOn = on
            return true
        end,
        changeDirection = function()
            world:record("vehicle.changeDirection")
            local vehicle = world:vehicle()
            vehicle.direction = -vehicle.direction
            return true
        end,
        nextCamera = function()
            world:record("vehicle.nextCamera")
            return true
        end,
        lookBehind = function(on)
            world:record("vehicle.lookBehind", on)
            return true
        end,
        setToolAxes = function(x, y, pairIndex)
            world:record("vehicle.setToolAxes", x, y, pairIndex)
            return true
        end,
        toolAxisPairs = function()
            local vehicle = world:vehicle()
            if vehicle == nil or not vehicle.hasToolAxes then
                return 0
            end
            return vehicle.toolAxisPairs or 2
        end,
    }

    ports.tool = {
        setLowered = function(toolId, lowered)
            world:record("tool.setLowered", toolId, lowered)
            return eachTarget(world:vehicle(), toolId, "canLower", function(tool)
                if world.blocked.lower then
                    return false, "blocked"
                end
                tool.lowered = lowered
            end)
        end,
        setUnfolded = function(toolId, unfolded)
            world:record("tool.setUnfolded", toolId, unfolded)
            return eachTarget(world:vehicle(), toolId, "canFold", function(tool)
                if world.blocked.fold then
                    return false, "blocked"
                end
                if world.foldDelayMs > 0 then
                    tool.folding = true
                    world.pending[#world.pending + 1] = {
                        atMs = world.nowMs + world.foldDelayMs,
                        apply = function()
                            tool.unfolded = unfolded
                            tool.folding = false
                        end,
                    }
                else
                    tool.unfolded = unfolded
                end
            end)
        end,
        setOn = function(toolId, on)
            world:record("tool.setOn", toolId, on)
            return eachTarget(world:vehicle(), toolId, "canPower", function(tool)
                if on and world.blocked.power then
                    return false, world.blocked.power
                end
                tool.on = on
            end)
        end,
        attachNearest = function()
            world:record("tool.attachNearest")
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            if vehicle.attachTarget == nil then
                return false, "nothing_in_range"
            end
            local def = vehicle.attachTarget
            vehicle.attachTarget = nil
            world:addTool(vehicle.id, def)
            return true
        end,
        detachSelected = function()
            world:record("tool.detachSelected")
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            local tool, index = selectedTool(vehicle)
            if tool == nil then
                return false, "no_tool"
            end
            table.remove(vehicle.tools, index)
            if vehicle.tools[1] then
                vehicle.tools[1].selected = true
            end
            return true
        end,
        toggleTip = function()
            world:record("tool.toggleTip")
            return firstTarget(world:vehicle(), "canTip", function(tool)
                tool.tipping = not tool.tipping
            end)
        end,
        togglePipe = function()
            world:record("tool.togglePipe")
            return firstTarget(world:vehicle(), "hasPipe", function(tool)
                tool.pipeOut = not tool.pipeOut
            end)
        end,
        toggleCover = function()
            world:record("tool.toggleCover")
            return firstTarget(world:vehicle(), "hasCover", function(tool)
                tool.coverOpen = not tool.coverOpen
            end)
        end,
        selectNext = function()
            world:record("tool.selectNext")
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            local tool, index = selectedTool(vehicle)
            if tool == nil then
                return false, "no_tool"
            end
            tool.selected = false
            vehicle.tools[(index % #vehicle.tools) + 1].selected = true
            return true
        end,
    }

    ports.assist = {
        setWorker = function(on)
            world:record("assist.setWorker", on)
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            if on then
                if not vehicle.canStartWorker then
                    return false, "not_ready"
                end
                world.nextJobId = (world.nextJobId or 0) + 1
                world:addJob({
                    jobId = world.nextJobId,
                    vehicleId = vehicle.id,
                    vehicleName = vehicle.name,
                    kind = "fieldwork",
                })
                return true
            end
            for index = 1, #world.jobs do
                if world.jobs[index].vehicleId == vehicle.id then
                    world:stopJob(world.jobs[index].jobId, "stopped_by_user")
                    return true
                end
            end
            return false, "no_worker"
        end,
        setSteer = function(on)
            world:record("assist.setSteer", on)
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            if not vehicle.assistAvailable then
                return false, "assist_unavailable"
            end
            vehicle.assistActive = on
            return true
        end,
        toggleLines = function()
            world:record("assist.toggleLines")
            local vehicle = world:vehicle()
            if vehicle == nil then
                return false, "no_vehicle"
            end
            if not vehicle.assistAvailable then
                return false, "assist_unavailable"
            end
            vehicle.assistLines = not vehicle.assistLines
            return true
        end,
    }

    ports.fleet = {
        list = function()
            local list = {}
            for index = 1, #world.order do
                local vehicle = world.vehicles[world.order[index]]
                local tools = {}
                for toolIndex = 1, #vehicle.tools do
                    tools[toolIndex] = vehicle.tools[toolIndex].kind
                end
                list[#list + 1] = {
                    id = vehicle.id,
                    name = vehicle.name,
                    kind = vehicle.kind,
                    workerActive = vehicle.workerActive,
                    isCurrent = (vehicle.id == world.current),
                    fuelPct = vehicle.fuelPct,
                    damagePct = vehicle.damagePct,
                    fills = copy(vehicle.fills),
                    tools = tools,
                }
            end
            return list
        end,
        enter = function(vehicleId)
            world:record("fleet.enter", vehicleId)
            if world.vehicles[vehicleId] == nil then
                return false, "not_found"
            end
            if world.vehicles[vehicleId].notOwned then
                return false, "not_owned"
            end
            world:enter(vehicleId)
            return true
        end,
        leave = function()
            world:record("fleet.leave")
            if world.current == nil then
                return false, "no_vehicle"
            end
            world:leave()
            return true
        end,
    }

    ports.player = {
        snapshot = function()
            if world.context ~= "foot" then
                return nil
            end
            return { enterTarget = copy(world.enterTarget) }
        end,
        setWalk = function(forward, run)
            world:record("player.setWalk", forward, run)
            if world.context ~= "foot" then
                -- as the real adapter: off foot the call is refused and any walk is dropped
                world.walk.forward = 0
                world.walk.run = false
                return false, "wrong_context"
            end
            world.walk.forward = forward
            world.walk.run = run
            return true
        end,
        enterNearest = function()
            world:record("player.enterNearest")
            if world.context ~= "foot" then
                return false, "wrong_context"
            end
            if world.enterTarget == nil then
                return false, "nothing_in_range"
            end
            world:enter(world.enterTarget.id)
            return true
        end,
    }

    ports.camera = {
        setLookEnabled = function(enabled)
            world:record("camera.setLookEnabled", enabled)
            world.lookEnabled = enabled
            return true
        end,
        setZoomEnabled = function(enabled)
            world:record("camera.setZoomEnabled", enabled)
            world.zoomEnabled = enabled
            return true
        end,
    }

    ports.input = {
        mouseDelta = function()
            return world.mouse.dx, world.mouse.dy
        end,
        setCursor = function(shown)
            world:record("input.setCursor", shown)
            world.cursor = shown
            return true
        end,
    }

    ports.ai = {
        activeJobs = function()
            return copy(world.jobs)
        end,
        stopJob = function(jobId)
            world:record("ai.stopJob", jobId)
            if world:stopJob(jobId, "stopped_by_user") then
                return true
            end
            return false, "no_job"
        end,
        canSendToField = function()
            return world.supports.sendWorker
        end,
        sendToField = function(vehicleId, fieldId)
            world:record("ai.sendToField", vehicleId, fieldId)
            if not world.supports.sendWorker then
                return false, "not_supported"
            end
            local vehicle = world.vehicles[vehicleId]
            if vehicle == nil then
                return false, "not_found"
            end
            world.nextJobId = (world.nextJobId or 0) + 1
            world:addJob({
                jobId = world.nextJobId,
                vehicleId = vehicleId,
                vehicleName = vehicle.name,
                kind = "fieldwork",
                fieldName = tostring(fieldId),
            })
            return true
        end,
        subscribe = function(listener)
            world.aiListener = listener
            return true
        end,
        unsubscribe = function()
            world.aiListener = nil
            return true
        end,
    }

    ports.fields = {
        list = function()
            return copy(world.fields)
        end,
        scan = function(fieldId)
            world:record("fields.scan", fieldId)
            return copy(world.fieldScans[fieldId])
        end,
        rules = function()
            return copy(world.rules)
        end,
        canShowOnMap = function()
            return world.supports.showField
        end,
        showOnMap = function(fieldId)
            world:record("fields.showOnMap", fieldId)
            if not world.supports.showField then
                return false, "not_supported"
            end
            for index = 1, #world.fields do
                if world.fields[index].id == fieldId then
                    return true
                end
            end
            return false, "no_field"
        end,
    }

    ports.animals = {
        list = function()
            return copy(world.animals)
        end,
    }

    ports.storage = {
        loadSettings = function()
            return copy(world.settings)
        end,
        saveSettings = function(values)
            world:record("storage.saveSettings")
            world.settings = copy(values)
            return true
        end,
        loadSave = function()
            return copy(world.save)
        end,
        saveSave = function(values)
            world:record("storage.saveSave")
            world.save = copy(values)
            return true
        end,
        writeDiag = function(name, text)
            world:record("storage.writeDiag", name)
            world.diag[name] = text
            return true
        end,
        settingsPath = function()
            return "fake/modSettings/FS25_Taca/"
        end,
        onGameSave = function(fn)
            world.saveListeners[#world.saveListeners + 1] = fn
            return true
        end,
    }

    ports.bridge = {
        dir = function()
            return world.bridge.dir
        end,
        readSession = function()
            world:record("bridge.readSession")
            return copy(world.bridge.session)
        end,
        readCommand = function()
            world:record("bridge.readCommand")
            local command = world.bridge.command
            world.bridge.command = nil
            return copy(command)
        end,
        clearCommand = function()
            world.bridge.command = nil
            return true
        end,
        openPipe = function()
            world:record("bridge.openPipe")
            world.bridge.pipeOpen = world.bridge.pipeHosted
            if not world.bridge.pipeOpen then
                return false, "failed"
            end
            return true
        end,
        closePipe = function()
            world.bridge.pipeOpen = false
            return true
        end,
        writePipe = function(line)
            world:record("bridge.writePipe")
            if not world.bridge.pipeOpen then
                return false, "failed"
            end
            world.bridge.lines[#world.bridge.lines + 1] = line
            return true
        end,
        writeFile = function(name, text)
            world:record("bridge.writeFile", name)
            world.bridge.files[name] = text
            return true
        end,
    }

    ports.sound = {
        play = function(cueId)
            world:record("sound.play", cueId)
            world.sounds[#world.sounds + 1] = cueId
            return true
        end,
    }

    -- Draw calls are collected per frame; a spec clears `world.draw` before drawing.
    ports.render = {
        rect = function(x, y, w, h, colour)
            world.draw[#world.draw + 1] =
                { op = "rect", x = x, y = y, w = w, h = h, colour = colour }
        end,
        frame = function(x, y, w, h, thickness, colour)
            world.draw[#world.draw + 1] =
                { op = "frame", x = x, y = y, w = w, h = h, thickness = thickness, colour = colour }
        end,
        icon = function(iconId, x, y, size, colour)
            world.draw[#world.draw + 1] =
                { op = "icon", icon = iconId, x = x, y = y, size = size, colour = colour }
        end,
        text = function(x, y, sizePx, text, colour, align, bold)
            world.draw[#world.draw + 1] = {
                op = "text",
                x = x,
                y = y,
                size = sizePx,
                text = text,
                colour = colour,
                align = align or "left",
                bold = bold or false,
            }
        end,
        -- Half the size per character (not per byte: "ó" is one character); bold text is
        -- 10% wider, as the real font is.
        textWidth = function(sizePx, text, bold)
            local _, characters = string.gsub(text, "[^\128-\191]", "")
            return characters * sizePx * (bold and 0.55 or 0.5)
        end,
        screen = function()
            return 1920, 1080
        end,
    }

    return ports, world
end

return FakePorts
