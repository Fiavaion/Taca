-- Game-wide commands (PRD §4.1 "Game"), the overlays (ACT-1, BRD-1) and the speech commands
-- (SPK-2, SPK-3).

local GameCommands = {}

local function overlayToggle(reg, services, id, icon, name)
    reg:register({
        id = id,
        group = "game",
        icon = icon,
        string = "cmd." .. id,
        context = "any",
        run = function(state)
            return services.overlays:toggle(name, {}, state)
        end,
    })
end

local function timeStep(delta)
    return function(_, _, ports)
        local before = ports.game.timeScale()
        local ok, reason = ports.game.stepTimeScale(delta)
        if not ok then
            return false, reason
        end
        if ports.game.timeScale() == before then
            return false, "already"
        end
        return true
    end
end

-- Speech needs the player's setting and a running companion program; with either missing
-- these answer "disabled".
local function speech(reg, services, id, icon, method)
    reg:register({
        id = id,
        group = "speech",
        icon = icon,
        string = "cmd." .. id,
        context = "any",
        canRun = function()
            if not services.speech:enabled() then
                return false, "disabled"
            end
            return true
        end,
        run = function()
            return services.speech[method](services.speech)
        end,
    })
end

function GameCommands.register(reg, services)
    overlayToggle(reg, services, "game.wheel", "wheel", "wheel")
    overlayToggle(reg, services, "game.board", "board", "board")
    overlayToggle(reg, services, "game.settings", "settings", "settings")
    overlayToggle(reg, services, "game.actions", "actions", "actions")

    reg:register({
        id = "overlay.close",
        group = "game",
        icon = "close",
        string = "cmd.overlay.close",
        context = "any",
        run = function()
            return services.overlays:close()
        end,
    })

    -- ACT-5: the second ring is one click away while the wheel is open.
    reg:register({
        id = "wheel.more",
        group = "game",
        icon = "more",
        string = "cmd.wheel.more",
        context = "any",
        canRun = function(state)
            if state.overlay ~= "wheel" then
                return false, "not_supported"
            end
            return true
        end,
        run = function()
            local view = services.overlays:view()
            if view == nil or type(view.nextRing) ~= "function" then
                return false, "not_supported"
            end
            view:nextRing()
            return true
        end,
    })

    reg:register({
        id = "game.pause",
        group = "game",
        icon = "pause",
        string = "cmd.game.pause",
        context = "any",
        run = function(state, args, ports)
            local current = state.paused == true
            local want = Taca.StateBuilder.wanted(args, current)
            if want == current then
                return false, "already"
            end
            local ok, reason = ports.game.setPaused(want)
            if not ok then
                return false, reason
            end
            if ports.game.isPaused() ~= want then
                return false, "failed"
            end
            return true
        end,
    })

    reg:register({
        id = "game.time.faster",
        group = "game",
        icon = "time_faster",
        string = "cmd.game.time.faster",
        context = "any",
        run = timeStep(1),
    })

    reg:register({
        id = "game.time.slower",
        group = "game",
        icon = "time_slower",
        string = "cmd.game.time.slower",
        context = "any",
        run = timeStep(-1),
    })

    reg:register({
        id = "game.save",
        group = "game",
        icon = "save",
        string = "cmd.game.save",
        context = "any",
        canRun = Taca.StateBuilder.supported("save"),
        run = function(_, _, ports)
            return ports.game.save()
        end,
    })

    speech(reg, services, "speech.again", "speech_again", "again")
    speech(reg, services, "speech.read", "speech_read", "read")

    -- Voice commands need the listener in the companion program, which this build does not
    -- have: the command keeps its place and answers "disabled".
    local function noListener()
        return false, "disabled"
    end
    reg:register({
        id = "voice.listen",
        group = "speech",
        icon = "voice_listen",
        string = "cmd.voice.listen",
        context = "any",
        canRun = noListener,
        run = noListener,
    })
end

Taca.GameCommands = GameCommands
