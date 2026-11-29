-- Wires the whole mod together: models, commands, control loops and views on top of `ports`.
-- Pure given ports, so the same App runs in the game and, with the fake ports, in specs
-- (ARCHITECTURE §14). The engine side calls only new, start, stop, update, draw, pointer, input.

local App = {}
App.__index = App

App.SAVE_VERSION = 1

-- Spikes answered from documentation only. They are listed in the self-test block until a
-- person has run the in-game check in docs/spikes/ (PRD D18).
App.PENDING_CHECKS = { "S1", "S2", "S3", "S4", "S5", "S6", "S7", "S8", "S9", "S10", "S11", "S12" }

-- How often the slower readings are refreshed, in milliseconds (D13). Worker stops arrive
-- as events (BRD-9); these only keep the lists and gauges current.
local EVERY = { jobs = 1000, vehicles = 2000, animals = 10000, fields = 30000 }

-- Commands after which "the vehicle the player is in" is the one to remember.
local ENTERS = {
    ["fleet.enter"] = true,
    ["fleet.next"] = true,
    ["fleet.prev"] = true,
    ["foot.enter"] = true,
}

function App.new(ports, options)
    local self = setmetatable({}, App)
    self.ports = ports
    self.version = (options and options.version) or "0.0.0"
    self.started = false
    self.stopped = false
    self.state = nil
    self.updated = false
    self.resumeShown = false
    self.dueMs = {}
    self.vehicles = {}
    self.openOverlay = nil

    local registry = Taca.CommandRegistry.new()
    local modes = Taca.ModeMachine.new()
    local services = {
        ports = ports,
        registry = registry,
        sequencer = Taca.Sequencer.new(registry),
        modes = modes,
        speed = Taca.SpeedSetpoint.new(),
        pace = Taca.WalkPace.new(),
        toolAxes = Taca.ToolAxes.new(),
        steering = Taca.SteeringModel.new(),
        settings = Taca.Settings.new(ports.storage),
        attention = Taca.AttentionModel.new(),
        jobs = Taca.JobsModel.new(),
        fleet = Taca.FleetModel.new(),
        activity = Taca.ActivityLog.new(),
        scanner = Taca.FieldScanner.new(),
        toasts = Taca.Toasts.new(),
        flags = {},
    }
    services.overlays = Taca.Overlays.new(services)
    services.state = function()
        return Taca.StateBuilder.build(services)
    end
    services.dispatch = function(id, args, source)
        return self:dispatch(id, args, source)
    end
    -- The fleet as last read from the game (every 2 s): the screens draw from this, since
    -- asking the game for every vehicle on every frame is slow on a large farm.
    services.vehicles = function()
        return self.vehicles
    end
    -- What each scanned field needs next, most urgent first.
    services.advice = function()
        return Taca.FieldAdvice.fromScans(services.scanner:results(), ports.fields.rules())
    end
    services.boardCounts = function()
        return Taca.BoardModel.counts({
            attention = services.attention:items(),
            jobs = services.jobs:list(),
            advice = services.advice(),
        })
    end
    -- The hint bar's line, for "Read this" (SPK-2). Only asked for once the app has started.
    services.hint = function()
        return self.hintBar:current()
    end
    services.bridge = Taca.Bridge.new(services, { version = self.version })
    services.speech = Taca.Speech.new(services)
    services.voice = Taca.Voice.new(services)
    -- An outcome line on the hint bar, which is also spoken. Only used once the app has
    -- started.
    services.showLine = function(line)
        self.hintBar:show(line)
    end
    self.services = services
    return self
end

-- Every command from every source passes through here, so the activity log sees them all.
function App:dispatch(id, args, source)
    local services = self.services
    local before = services.state()
    local result = services.registry:dispatch(id, before, args or {}, source or "code")
    local about = before
    if result.ok and ENTERS[id] then
        -- The vehicle worth remembering is the one just entered, not the one left.
        about = services.state()
    end
    local vehicle = about.vehicle
    local name = vehicle ~= nil and services.fleet:displayName(vehicle) or nil
    local entry = Taca.ActivityLog.fromResult(result, about, name)
    if entry ~= nil then
        services.activity:add(entry, self.ports.game.day())
    end
    return result
end

function App:applySettings()
    local services = self.services
    local settings = services.settings
    Taca.Log.setLevel(settings:get("diag.logLevel"))
    -- CFG-5: the mod's own language, whatever the game's is.
    Taca.Strings.setLanguage(settings:get("ui.language"))
    services.registry:setMinInterval(settings:get("input.minIntervalMs"))
    services.speed:setStep(settings:get("speed.stepKph"))
    services.modes:setLookReturnMs(settings:get("look.returnSec") * 1000)
    local fill = settings:get("board.fillLowPct")
    local animal = settings:get("board.animalLowPct")
    services.attention:setThresholds({
        fuelLowPct = settings:get("board.fuelLowPct"),
        seedLowPct = fill,
        sprayLowPct = fill,
        fertiliserLowPct = fill,
        grainFullPct = settings:get("board.grainFullPct"),
        animalFoodLowPct = animal,
        animalWaterLowPct = animal,
        damageHighPct = settings:get("board.damagePct"),
    })
end

local function registerViews(self)
    local services = self.services
    local overlays = services.overlays
    overlays:register("wheel", Taca.ActionWheel.new(services))
    overlays:register("board", Taca.FarmBoard.new(services))
    overlays:register("picker", Taca.VehiclePicker.new(services))
    overlays:register("resume", Taca.ResumeCard.new(services))
    overlays:register("settings", Taca.SettingsView.new(services))
    overlays:register("actions", Taca.ActionsView.new(services))
    overlays:register("choice", Taca.VoiceChoice.new(services))
    self.listenBadge = Taca.ListenBadge.new(services)
    self.indicator = Taca.ModeIndicator.new(services)
    self.toastView = Taca.ToastView.new(services)
    self.hintBar = Taca.HintBar.new(services)
    self.debug = Taca.DebugOverlay.new(services)
    Taca.ToastView.attach(services)
end

-- BRD-8: anything that changes without the player acting raises a toast.
local function wireEvents(self)
    local services = self.services
    local ports = self.ports
    local hintBar = self.hintBar

    local speech = services.speech
    services.registry:onResult(function(result)
        hintBar:onResult(result)
        speech:onResult(result)
    end)
    -- SPK-1: what is shown is also said, in the same words.
    hintBar:onShow(function(line)
        speech:say("result", line.stringId, line.args)
    end)
    services.toasts:onShow(function(toast)
        speech:say("toast", toast.stringId, toast.args, toast.urgent)
    end)
    services.sequencer:onFinish(function(info)
        hintBar:onSequenceFinish(info)
    end)
    services.attention:onNew(function(item)
        services.toasts:push({
            key = item.key,
            icon = item.icon,
            stringId = item.stringId,
            args = item.args,
            urgent = item.kind == "worker",
        }, ports.clock.nowMs())
    end)
    services.attention:onNotice(function(notice)
        services.toasts:push(notice, ports.clock.nowMs())
    end)
    ports.ai.subscribe({
        started = function(card)
            services.jobs:started(card, ports.clock.nowMs())
            services.attention:workerStarted(card)
        end,
        stopped = function(info)
            services.jobs:stopped(info.jobId)
            services.attention:workerStopped(info, ports.clock.nowMs())
        end,
    })
    -- The port has no way to take a listener back, so a stopped app ignores the call.
    ports.storage.onGameSave(function()
        if self.started then
            self:save()
        end
    end)
    services.settings:onChange(function()
        self:applySettings()
    end)
end

-- FLT-6, CTL-9: organisation, recent activity and the mouse mode come back with the save.
local function restoreSave(self)
    local data = self.ports.storage.loadSave()
    if type(data) ~= "table" then
        return
    end
    local services = self.services
    services.fleet:restore(data.fleet)
    services.activity:restore(data.activity)
    services.modes:restore(data.modes)
end

function App:save()
    local services = self.services
    return self.ports.storage.saveSave({
        version = App.SAVE_VERSION,
        fleet = services.fleet:serialize(),
        activity = services.activity:serialize(),
        modes = services.modes:serialize(),
    })
end

-- CMP-1: one clear warning per clashing mod; Taca never tries to co-drive.
local function warnConflicts(self)
    local found = Taca.Conflicts.check(self.ports.game.loadedMods())
    local names = {}
    for index = 1, #found do
        local conflict = found[index]
        names[index] = conflict.mod
        Taca.Log.warn("conflicting mod loaded: %s", conflict.mod)
        self.services.toasts:push({
            key = "conflict:" .. conflict.mod,
            icon = "attention",
            stringId = conflict.stringId,
            args = { mod = conflict.mod },
            urgent = true,
        }, self.ports.clock.nowMs())
    end
    return names
end

local function countStrings()
    local count = 0
    for _ in pairs(Taca.Strings.TABLES[Taca.Strings.language()] or {}) do
        count = count + 1
    end
    return count
end

-- DIA-1: the block a person (or the next session) reads first in log.txt.
function App:selfTest(conflicts)
    local info = self.ports.game.info()
    info.modVersion = info.modVersion or self.version
    info.descVersion = Taca.DESC_VERSION
    info.commandCount = #self.services.registry:list()
    info.stringCount = countStrings()
    info.language = Taca.Strings.language()
    info.settingsPath = self.ports.storage.settingsPath()
    info.failures = Taca.Safe.failures()
    info.conflicts = conflicts
    info.openItems = App.PENDING_CHECKS
    return Taca.SelfTest.build(info)
end

-- One App serves one loaded save: the mod listener builds a new one for the next load.
function App:start()
    if self.started or self.stopped then
        return
    end
    self.started = true
    local services = self.services
    services.settings:load()
    self:applySettings()
    Taca.Commands.registerAll(services.registry, services)
    registerViews(self)
    self.driveLoop = Taca.DriveLoop.new(services)
    self.footLoop = Taca.FootLoop.new(services)
    self.router = Taca.InputRouter.new(services)
    wireEvents(self)
    restoreSave(self)
    Taca.ConsoleCommands.register(self)
    Taca.SelfTest.write(self:selfTest(warnConflicts(self)))
end

function App:stop()
    if not self.started then
        return
    end
    self.started = false
    self.stopped = true
    local services = self.services
    services.sequencer:cancel()
    services.overlays:close()
    self.ports.ai.unsubscribe()
    services.voice:stop()
    services.bridge:stop()
    -- Hand the camera and mouse wheel back, whatever mode the player was in.
    self.driveLoop:leave()
end

local function isDue(self, name, nowMs)
    local at = self.dueMs[name]
    if at ~= nil and nowMs < at then
        return false
    end
    self.dueMs[name] = nowMs + EVERY[name]
    return true
end

-- FLT-5: once per load, a short card saying where the player left off.
local function showResume(self, state, cards)
    self.resumeShown = true
    local services = self.services
    local lastId = services.activity:lastVehicleId()
    local last = nil
    for _, card in ipairs(services.fleet:pickerCards(cards)) do
        if card.id == lastId then
            last = card
        end
    end
    local model = Taca.ResumeModel.build({
        lastVehicle = last,
        activities = services.activity:last(3),
        attention = services.attention:top(3),
    })
    if model ~= nil then
        services.overlays:open("resume", { model = model }, state)
    end
end

-- The slow work, shared by `update` and by `draw` while the game is paused (a paused game
-- stops calling `update`, and the board must still fill in and its toasts still expire).
function App:tick(state)
    local services = self.services
    local ports = self.ports
    local nowMs = state.nowMs

    -- The game's own menu opened on top: the screen, the cursor and every click are its.
    if ports.game.context() == "menu" then
        services.overlays:yieldToMenu()
    end

    -- A screen that has just opened draws from a fresh reading of the fleet, not one that
    -- may be two seconds old.
    local overlay = services.overlays:current()
    if overlay ~= nil and overlay ~= self.openOverlay then
        self.dueMs.vehicles = nil
    end
    self.openOverlay = overlay

    if isDue(self, "jobs", nowMs) then
        services.jobs:sync(ports.ai.activeJobs(), nowMs)
    end
    if isDue(self, "vehicles", nowMs) then
        local cards = ports.fleet.list()
        self.vehicles = cards
        services.attention:observeVehicles(cards, nowMs)
        if not self.resumeShown then
            showResume(self, state, cards)
        end
    end
    if isDue(self, "animals", nowMs) then
        services.attention:observeAnimals(ports.animals.list(), nowMs)
    end
    if isDue(self, "fields", nowMs) then
        services.scanner:setFields(ports.fields.list())
    end
    services.scanner:update(nowMs, function(field)
        return ports.fields.scan(field.id)
    end)
    services.toasts:update(nowMs)
    services.bridge:update(state)
    services.voice:update(nowMs)
end

function App:update(dtMs)
    if not self.started then
        return
    end
    local services = self.services
    local state = services.state()
    self.state = state
    self.updated = true
    services.sequencer:update(state)
    self.driveLoop:update(dtMs, state)
    self.footLoop:update(state)
    services.overlays:update(dtMs, state)
    self.hintBar:update(dtMs, state)
    services.speech:update()
    self:tick(state)
end

function App:draw()
    if not self.started then
        return
    end
    local state = self.state
    if not self.updated or state == nil then
        state = self.services.state()
        self.state = state
        self:tick(state)
    end
    self.updated = false
    self.indicator:draw(state)
    self.hintBar:draw(state)
    self.services.overlays:draw(state)
    -- After the overlay, so an urgent notice is never painted over (BRD-8).
    self.toastView:draw(state)
    self.listenBadge:draw()
    self.debug:draw(state)
end

function App:pointer(xPx, yPx)
    if not self.started then
        return
    end
    self.router:setPointer(xPx, yPx)
    self.services.speech:pointer(xPx, yPx)
    self.services.overlays:pointer(xPx, yPx)
end

function App:input(name)
    if not self.started then
        return false
    end
    return self.router:handle(name, self.services.state())
end

Taca.App = App
