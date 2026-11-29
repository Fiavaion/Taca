-- The mod's end of the bridge, protocol 1 (docs/PROTOCOL.md): notices a companion program,
-- sends it state and events, and runs the commands it asks for through the registry (BRG-1,
-- BRG-2). With no companion it costs one file check every two seconds and does nothing else
-- (BRG-5).

local Bridge = {}
Bridge.__index = Bridge

Bridge.PROTOCOL = 1
Bridge.RECENT = 16
Bridge.STATE_FILE = "state.json"
Bridge.COMMANDS_FILE = "commands.json"

-- PROTOCOL.md §8, in milliseconds.
local EVERY = { session = 2000, state = 250, command = 100, pipe = 5000 }
local PRESENT_MS = 6000

local SOURCES = { bridge = true, voice = true }

local function text(value)
    if type(value) == "string" and value ~= "" then
        return value
    end
    return nil
end

local function argValue(arg)
    if type(arg) ~= "table" or text(arg.key) == nil or type(arg.value) ~= "string" then
        return nil
    end
    if arg.type == "s" then
        return arg.value
    elseif arg.type == "n" then
        -- "nan", "inf" and "1e999" all parse; none is a number a command can use.
        local number = tonumber(arg.value)
        if number ~= nil and number == number and math.abs(number) ~= math.huge then
            return number
        end
        return nil
    elseif arg.type == "b" and (arg.value == "true" or arg.value == "false") then
        return arg.value == "true"
    end
    return nil
end

-- Turns what the port read from command.xml (attribute strings) into a command. `valid` is
-- false when the file has no name or an argument that cannot be read; `id` and `req` are
-- kept either way so the repeat check and the ack still work.
function Bridge.parseCommand(raw)
    local command = {
        id = text(raw.id),
        req = text(raw.req),
        name = text(raw.name),
        source = SOURCES[raw.source] and raw.source or "bridge",
        args = {},
        valid = text(raw.name) ~= nil,
    }
    for _, arg in ipairs(raw.args or {}) do
        local value = argValue(arg)
        if value == nil then
            command.valid = false
        else
            command.args[arg.key] = value
        end
    end
    return command
end

-- `options.version` is the mod version sent in `hello` and `state`.
function Bridge.new(services, options)
    local self = setmetatable({}, Bridge)
    self.services = services
    self.port = services.ports.bridge
    self.version = (options and options.version) or "0.0.0"
    self.present = false
    self.session = nil
    self.changedMs = nil
    self.pipeOpen = false
    self.dueMs = {}
    self.seq = 0
    self.recent = {}
    self.frames = 0
    self.nowMs = 0
    self.startMs = nil
    self.lastCommandId = nil
    self.language = nil
    self.warnedProtocol = false
    return self
end

function Bridge:isPresent()
    return self.present
end

-- One word for the debug overlay: "off" with no companion, else how frames reach it.
function Bridge:status()
    if not self.present then
        return "off"
    end
    return self.pipeOpen and "pipe" or "files"
end

-- Keeps each rhythm when a frame comes a little late, and never runs twice to catch up.
local function isDue(self, name, nowMs)
    local at = self.dueMs[name]
    if at ~= nil and nowMs < at then
        return false
    end
    local every = EVERY[name]
    if at == nil or nowMs - at >= every then
        at = nowMs
    end
    self.dueMs[name] = at + every
    return true
end

-- One line to the pipe. A refused write means the companion went away: the port has closed
-- the handle and the pipe is tried again after the usual wait.
local function send(self, frame)
    if not self.pipeOpen then
        return
    end
    if not self.port.writePipe(Taca.Json.encodeLine(frame)) then
        self.pipeOpen = false
        self.dueMs.pipe = self.nowMs + EVERY.pipe
    end
end

local function openPipe(self)
    self.pipeOpen = self.port.openPipe() == true
    if self.pipeOpen then
        send(self, {
            event = "hello",
            protocol = Bridge.PROTOCOL,
            mod = "FS25_Taca",
            modVersion = self.version,
        })
    end
end

local function closePipe(self)
    if self.pipeOpen then
        self.port.closePipe()
        self.pipeOpen = false
    end
end

-- What can be said for a command, as a JSON array (empty for a command voice cannot run).
local function phrasesOf(id)
    local list = Taca.Json.array()
    for index, phrase in ipairs(Taca.Phrases.of(id)) do
        list[index] = phrase
    end
    return list
end

-- The whole registry in the current language. Sent rarely: what can run *now* is `state.can`.
local function sendCommands(self)
    local items = Taca.Json.array()
    for _, def in ipairs(self.services.registry:list()) do
        items[#items + 1] = {
            id = def.id,
            label = Taca.Strings.label(def.string),
            speak = Taca.Strings.speak(def.string),
            icon = def.icon,
            phrases = phrasesOf(def.id),
        }
    end
    self.language = Taca.Strings.language()
    local frame = {
        event = "commands",
        language = self.language,
        voiceLanguage = Taca.Phrases.LANGUAGE,
        items = items,
    }
    send(self, frame)
    self.port.writeFile(Bridge.COMMANDS_FILE, Taca.Json.encode(frame))
end

-- A companion appeared, or a new one took the old one's place.
local function arrive(self, nowMs)
    local fresh = not self.present
    self.present = true
    self.lastCommandId = nil
    closePipe(self)
    if fresh then
        -- A command left over from an earlier session must not run now.
        self.port.clearCommand()
    end
    openPipe(self)
    self.dueMs.pipe = nowMs + EVERY.pipe
    self.dueMs.state = nil
    self.dueMs.command = nil
    sendCommands(self)
    Taca.Log.info("bridge: companion present")
end

local function leave(self)
    self.present = false
    closePipe(self)
    Taca.Log.info("bridge: companion gone")
end

-- PROTOCOL.md §3: present while the session's id or beat changed within the last 6 s. The
-- first sighting only sets the baseline, so a file left by a companion that crashed never
-- counts as one that is running.
local function checkSession(self, nowMs)
    local seen = self.port.readSession()
    local last = self.session
    if seen ~= nil then
        self.session = seen
        if last ~= nil and (seen.id ~= last.id or seen.beat ~= last.beat) then
            self.changedMs = nowMs
            if seen.protocol ~= tostring(Bridge.PROTOCOL) and not self.warnedProtocol then
                self.warnedProtocol = true
                Taca.Log.warn(
                    "bridge: the companion speaks protocol %s, the mod %d",
                    tostring(seen.protocol),
                    Bridge.PROTOCOL
                )
            end
            if not self.present or seen.id ~= last.id then
                arrive(self, nowMs)
            end
            return
        end
    end
    if self.present and nowMs - self.changedMs > PRESENT_MS then
        leave(self)
    end
end

-- An event: numbered, kept in `recent`, and sent once on the pipe. Dropped, and false, when
-- no companion is present.
function Bridge:emit(event)
    if not self.present then
        return false
    end
    self.seq = self.seq + 1
    event.seq = self.seq
    self.recent[#self.recent + 1] = event
    if #self.recent > Bridge.RECENT then
        table.remove(self.recent, 1)
    end
    send(self, event)
    return true
end

local function ack(self, command, ok, reason)
    if command.req == nil then
        return
    end
    local event = { event = "ack", req = command.req, ok = ok }
    if not ok then
        event.reason = reason
        event.text = Taca.Strings.label(Taca.Reasons.stringId(reason))
    end
    self:emit(event)
end

-- PROTOCOL.md §5: one command file, read and deleted by the port. It runs through the
-- registry exactly like a click.
local function pollCommand(self)
    local raw = self.port.readCommand()
    if raw == nil then
        return
    end
    local command = Bridge.parseCommand(raw)
    if command.id ~= nil and command.id == self.lastCommandId then
        return
    end
    self.lastCommandId = command.id
    if not command.valid then
        ack(self, command, false, "failed")
        return
    end
    local result = self.services.dispatch(command.name, command.args, command.source)
    ack(self, command, result.ok, result.reason)
end

local function canRunNow(self, state)
    local registry = self.services.registry
    local ids = Taca.Json.array()
    for _, def in ipairs(registry:list()) do
        if registry:canRun(def.id, state) then
            ids[#ids + 1] = def.id
        end
    end
    return ids
end

local function recentEvents(self)
    local list = Taca.Json.array()
    for index = 1, #self.recent do
        list[index] = self.recent[index]
    end
    return list
end

local function sendState(self, state, nowMs)
    local services = self.services
    local settings = services.settings
    self.frames = self.frames + 1
    local frame = {
        event = "state",
        protocol = Bridge.PROTOCOL,
        modVersion = self.version,
        dir = self.port.dir(),
        n = self.frames,
        upMs = nowMs - self.startMs,
        language = Taca.Strings.language(),
        settings = {
            speech = settings:get("speech.enabled"),
            ratePct = settings:get("speech.ratePct"),
            volumePct = settings:get("speech.volumePct"),
            voice = settings:get("voice.enabled"),
            saveClips = settings:get("voice.saveClips"),
        },
        context = services.ports.game.context(),
        mode = state.mode,
        overlay = state.overlay,
        paused = state.paused,
        board = services.boardCounts(),
        listening = services.voice:isListening(),
        can = canRunNow(self, state),
        seq = self.seq,
        recent = recentEvents(self),
    }
    local vehicle = state.vehicle
    if vehicle ~= nil then
        frame.vehicle = {
            id = vehicle.id,
            name = services.fleet:displayName(vehicle),
            speedKph = vehicle.speedKph,
            setKph = services.speed:signedKph(),
            workerActive = vehicle.workerActive,
        }
    end
    send(self, frame)
    self.port.writeFile(Bridge.STATE_FILE, Taca.Json.encode(frame))
end

-- BRG-5: each step is guarded on its own, so a file or a pipe that misbehaves costs that
-- step and one log line while the other steps carry on.
local function step(self, name, fn, ...)
    Taca.Safe.call("bridge." .. name, fn, self, ...)
end

-- Called with the state on every tick, also while the game is paused.
function Bridge:update(state)
    local nowMs = state.nowMs
    self.nowMs = nowMs
    if self.startMs == nil then
        self.startMs = nowMs
    end
    if isDue(self, "session", nowMs) then
        step(self, "session", checkSession, nowMs)
    end
    if not self.present then
        return
    end
    if not self.pipeOpen and isDue(self, "pipe", nowMs) then
        step(self, "pipe", openPipe)
    end
    if isDue(self, "command", nowMs) then
        step(self, "command", pollCommand)
    end
    if Taca.Strings.language() ~= self.language then
        step(self, "commands", sendCommands)
    end
    if isDue(self, "state", nowMs) then
        step(self, "state", sendState, state, nowMs)
    end
end

function Bridge:stop()
    if self.present then
        leave(self)
    end
end

Taca.Bridge = Bridge
