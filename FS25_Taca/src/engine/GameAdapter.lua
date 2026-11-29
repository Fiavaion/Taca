-- Port groups `clock` and `game`: time, pause, time scale, save, the in-game day, other mods,
-- context, diagnostics and console commands. Nothing here spends money, sells, deletes or
-- resets (D14); `save` would only ever be the game's normal save.

local GameAdapter = {}

-- shell-ui.md: Time scale. The steps the game cycles through, as Farmhand found in game
-- (MIT, (c) 2026 FlowKits, scripts/Commands.lua TIME_STEPS).
GameAdapter.TIME_STEPS = { 1, 2, 5, 15, 30, 60, 120 }

local function nearestStep(value)
    local steps = GameAdapter.TIME_STEPS
    local best = 1
    for index = 2, #steps do
        if math.abs(steps[index] - value) < math.abs(steps[best] - value) then
            best = index
        end
    end
    return best
end

local function isNumber(value)
    return type(value) == "number" and value == value
end

-- Console arguments arrive as separate strings; nil ends them (shell-ui.md: Console commands).
local function joinArgs(...)
    local parts = {}
    for index = 1, select("#", ...) do
        local part = select(index, ...)
        if part == nil then
            break
        end
        parts[#parts + 1] = tostring(part)
    end
    return table.concat(parts, " ")
end

function GameAdapter.new(engine)
    local self = {
        paused = false,
        pauseTarget = {},
        pauseListening = false,
        startSec = nil,
        elapsedMs = 0,
        lastMs = 0,
        commands = {},
    }

    local clock = {}

    -- shell-ui.md: Real-time clock (getTimeSec). Real time, so it keeps counting while the game is
    -- paused. Without it the clock falls back to summed frame times, which stop in a pause.
    function clock.nowMs()
        local nowMs = self.elapsedMs
        if type(getTimeSec) == "function" then
            local ok, sec = Taca.Safe.call("clock.getTimeSec", getTimeSec)
            if ok and isNumber(sec) then
                if self.startSec == nil then
                    self.startSec = sec
                end
                nowMs = (sec - self.startSec) * 1000
            end
        end
        if nowMs < self.lastMs then
            nowMs = self.lastMs
        end
        self.lastMs = nowMs
        return nowMs
    end

    local game = {}

    -- shell-ui.md: Pause listeners (the game tells every listener when the pause changes)
    function game.isPaused()
        return self.paused
    end

    -- shell-ui.md: Pause (manual), PARTIAL: guarded
    function game.setPaused(paused)
        paused = paused == true
        if paused == self.paused then
            return false, "already"
        end
        local ok, reason = engine:call(g_currentMission, "setManualPause", paused)
        if not ok then
            return false, reason
        end
        return true
    end

    -- shell-ui.md: Time scale (read missionInfo.timeScale)
    function game.timeScale()
        local mission = g_currentMission
        local info = mission ~= nil and mission.missionInfo or nil
        local value = info ~= nil and info.timeScale or nil
        if isNumber(value) then
            return value
        end
        return nil
    end

    -- shell-ui.md: Time scale (write g_currentMission:setTimeScale, PARTIAL: guarded)
    function game.stepTimeScale(delta)
        local current = game.timeScale()
        if current == nil then
            return false, "not_supported"
        end
        local at = nearestStep(current)
        local target = math.max(1, math.min(#GameAdapter.TIME_STEPS, at + (delta or 0)))
        if target == at and GameAdapter.TIME_STEPS[at] == current then
            return false, "already"
        end
        local ok, reason =
            engine:call(g_currentMission, "setTimeScale", GameAdapter.TIME_STEPS[target])
        if not ok then
            return false, reason
        end
        return true
    end

    -- shell-ui.md: Saving the game. No reference triggers the game's save, so Taca cannot
    -- save until the in-game check names the call. `canSave` lets the screens say so up front.
    function game.canSave()
        return false
    end

    function game.save()
        return false, "not_supported"
    end

    -- state.md: Game time (currentMonotonicDay, currentHour, currentMinute)
    function game.day()
        local mission = g_currentMission
        local environment = mission ~= nil and mission.environment or nil
        if environment == nil then
            return nil, nil
        end
        local day = environment.currentMonotonicDay
        local hour = environment.currentHour
        local minute = environment.currentMinute
        if not (isNumber(day) and isNumber(hour) and isNumber(minute)) then
            return nil, nil
        end
        return day, hour * 60 + minute
    end

    -- shell-ui.md: Detecting other mods (g_modIsLoaded[modName] is true for a loaded mod)
    function game.loadedMods()
        local names = {}
        if type(g_modIsLoaded) == "table" then
            for name, loaded in pairs(g_modIsLoaded) do
                if loaded == true and type(name) == "string" then
                    names[#names + 1] = name
                end
            end
        end
        table.sort(names)
        return names
    end

    -- shell-ui.md: g_gui:getIsGuiVisible; Engine:controlledVehicle
    function game.context()
        local ok, visible = engine:call(g_gui, "getIsGuiVisible")
        if ok and visible == true then
            return "menu"
        end
        if engine:controlledVehicle() ~= nil then
            return "vehicle"
        end
        return "foot"
    end

    -- No game version global was found on disk (shell-ui.md: Game version), so it is nil
    -- and the self-test block prints "unknown".
    function game.info()
        return {
            modVersion = Taca.MOD_VERSION,
            gameVersion = nil,
            hooks = engine.hooks:names(),
            actions = Taca.Util.copy(engine.registered.actions),
            specializations = Taca.Util.copy(engine.registered.specializations),
        }
    end

    -- shell-ui.md: print
    function game.log(line)
        print(line)
    end

    -- shell-ui.md: Console commands. The game calls target[methodName](target, args...).
    function game.registerConsole(name, help, fn)
        if type(name) ~= "string" or type(fn) ~= "function" then
            return false, "failed"
        end
        if self.commands[name] then
            return false, "already"
        end
        if type(addConsoleCommand) ~= "function" then
            return false, "not_supported"
        end
        local target = {}
        function target.run(_, ...)
            local ok, text = Taca.Safe.call("console." .. name, fn, joinArgs(...))
            if ok and text ~= nil then
                return tostring(text)
            end
            return nil
        end
        local ok = Taca.Safe.call("console.add", addConsoleCommand, name, help or "", "run", target)
        if not ok then
            return false, "engine_error"
        end
        self.commands[name] = true
        return true
    end

    local lifecycle = {}

    -- shell-ui.md: Pause listeners (callback(target, isPaused))
    function lifecycle.start()
        local ok = engine:call(
            g_currentMission,
            "addPauseListeners",
            self.pauseTarget,
            function(_, isPaused)
                self.paused = isPaused == true
            end
        )
        self.pauseListening = ok == true
    end

    function lifecycle.update(dtMs)
        if isNumber(dtMs) and dtMs > 0 then
            self.elapsedMs = self.elapsedMs + dtMs
        end
    end

    -- shell-ui.md: Console commands (removeConsoleCommand); Pause listeners (removePauseListeners)
    function lifecycle.stop()
        for name in pairs(self.commands) do
            if type(removeConsoleCommand) == "function" then
                Taca.Safe.call("console.remove", removeConsoleCommand, name)
            end
            self.commands[name] = nil
        end
        if self.pauseListening then
            engine:call(g_currentMission, "removePauseListeners", self.pauseTarget)
            self.pauseListening = false
        end
    end

    return { clock = clock, game = game }, lifecycle
end

Taca.GameAdapter = GameAdapter
