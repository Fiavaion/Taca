-- Voice commands, the mod's part (SPK-4, SPK-5; docs/PROTOCOL.md §6), through the whole App.
-- The companion is played by the spec: it sees `listen` events and answers with the
-- `voice.heard` command, as a file, exactly as the real one does.

local AppHelper = require("spec.app.app_helper")
local decode = require("spec.support.json_decode")

describe("Voice", function()
    local ctx, world, link, sent

    local function farm(options)
        options = options or {}
        ctx = AppHelper.new({
            settings = options.settings or { ["voice.enabled"] = true, ["speech.enabled"] = true },
            setup = function(w)
                AppHelper.tractor(w, "t1")
                AppHelper.seeder(w, "t1")
            end,
        })
        world = ctx.world
        link = world.bridge
        sent = 0
        if options.companion ~= false then
            world:companionStart("s1")
            for _ = 1, 5 do
                world:companionBeat()
                ctx:frames(10, 100)
            end
        end
        -- past the resume card and the repeat filter
        if ctx:overlay() ~= nil then
            ctx:press("look")
        end
        ctx:frames(30)
        link.lines = {}
    end

    -- Frames with the companion's heartbeat kept up, so it stays present.
    local function run(ms)
        local spent = 0
        while spent < ms do
            if spent % 1000 == 0 then
                world:companionBeat()
            end
            ctx:frame(100)
            spent = spent + 100
        end
    end

    local function events(name)
        local found = {}
        for _, line in ipairs(link.lines) do
            local frame = decode(line)
            if frame.event == name then
                found[#found + 1] = frame
            end
        end
        return found
    end

    local function last(name)
        local found = events(name)
        return found[#found]
    end

    local function spoken()
        local out = {}
        for index, frame in ipairs(events("say")) do
            out[index] = frame.speak
        end
        return out
    end

    local function listen()
        assert.matches("ok", ctx:run("voice.listen"))
        ctx:frame()
    end

    -- The companion's answer, as the command file it would write.
    local function heard(status, first, second)
        sent = sent + 1
        local args = { { key = "status", type = "s", value = status } }
        for key, value in pairs({ first = first, second = second, heard = "what was said" }) do
            args[#args + 1] = { key = key, type = "s", value = value }
        end
        link.command = {
            id = "v" .. sent,
            req = "q" .. sent,
            name = "voice.heard",
            source = "voice",
            args = args,
        }
        run(200)
    end

    local function voice()
        return ctx.app.services.voice
    end

    local function keysOf(targets)
        local keys = {}
        for index, target in ipairs(targets) do
            keys[index] = target.key
        end
        return keys
    end

    local function badgeShown()
        return ctx:hasText("Listening")
    end

    after_each(function()
        assert.same({}, ctx:badLogLines())
    end)

    describe("listening (SPK-4)", function()
        it("starts with one press: an event, the state frame, a cue and a badge", function()
            farm()
            world.sounds = {}
            listen()
            assert.is_true(voice():isListening())
            assert.same({ event = "listen", seq = last("listen").seq, on = true }, last("listen"))
            assert.same({ "listen" }, world.sounds)
            assert.is_true(badgeShown())
            run(300)
            assert.is_true(last("state").listening)
        end)

        it("shows the badge over a full-screen view too", function()
            farm()
            ctx:press("board")
            listen()
            assert.equals("board", ctx:overlay())
            assert.is_true(badgeShown())
        end)

        it("is cancelled by a second press, which tells the companion", function()
            farm()
            listen()
            ctx:frames(30)
            listen()
            assert.is_false(voice():isListening())
            assert.is_false(last("listen").on)
            assert.is_false(badgeShown())
            run(300)
            assert.is_false(last("state").listening)
            assert.same({}, spoken())
        end)

        it("ends by itself after twelve seconds without an answer, and says so", function()
            farm()
            listen()
            run(11800)
            assert.is_true(voice():isListening())
            run(400)
            assert.is_false(voice():isListening())
            assert.is_true(ctx:hasText("Voice is not working"))
            assert.same({ Taca.Strings.speak("voice.unavailable") }, spoken())
        end)

        it("ends while the game is paused as well", function()
            farm()
            listen()
            world.paused = true
            for _ = 1, 125 do
                world:advance(100)
                world.draw = {}
                ctx.app:draw()
            end
            assert.is_false(voice():isListening())
        end)

        it("ends when the companion goes away", function()
            farm()
            listen()
            world:companionStop()
            for _ = 1, 90 do
                ctx:frame(100)
            end
            assert.is_false(ctx.app.services.bridge:isPresent())
            assert.is_false(voice():isListening())
        end)

        it("is turned off without the setting, and without a companion", function()
            farm({ settings = { ["voice.enabled"] = false } })
            assert.matches("disabled", ctx:run("voice.listen"))
            farm({ companion = false })
            assert.matches("disabled", ctx:run("voice.listen"))
            assert.is_false(voice():isListening())
        end)

        it("tells the companion when the mod unloads mid-recording", function()
            farm()
            listen()
            ctx.app:stop()
            assert.is_false(last("listen").on)
        end)
    end)

    describe("a confident answer", function()
        it("runs the command through the registry, marked as voice", function()
            farm()
            world:enter("t1")
            ctx:frame()
            local results = {}
            ctx.app.services.registry:onResult(function(result)
                results[#results + 1] = result.id .. ":" .. result.source
            end)
            listen()
            heard("run", "vehicle.lights")
            assert.is_true(world.vehicles.t1.lightsOn)
            assert.is_false(voice():isListening())
            -- the command it names finishes inside the answer, so it reports first
            assert.same(
                { "voice.listen:console", "vehicle.lights:voice", "voice.heard:voice" },
                results
            )
            assert.is_true(last("ack").ok)
            assert.same({ Taca.Strings.speak("cmd.vehicle.lights") }, spoken())
            local confirmed = last("confirmed")
            assert.same(
                { event = "confirmed", seq = confirmed.seq, command = "vehicle.lights" },
                confirmed
            )
        end)

        it("is refused in words when the command cannot run here, and nothing runs", function()
            farm()
            listen()
            heard("run", "vehicle.lights")
            assert.is_false(world.vehicles.t1.lightsOn)
            assert.same({ Taca.Strings.speak("reason.wrong_context") }, spoken())
            assert.is_nil(last("confirmed"))
        end)

        it("cannot name anything outside the registry", function()
            farm()
            listen()
            heard("run", "os.exit")
            assert.equals("failed", last("ack").reason)
            assert.same({ Taca.Strings.speak("voice.unavailable") }, spoken())
        end)

        it("cannot name a command that has no phrases, such as Listen itself", function()
            farm()
            for _, id in ipairs({ "voice.listen", "voice.heard", "board.dismiss" }) do
                ctx:frames(30)
                listen()
                heard("run", id)
                assert.equals("failed", last("ack").reason, id)
                assert.is_false(voice():isListening(), id)
            end
            assert.is_nil(last("confirmed"))
        end)

        it("without a command fails, ends listening and says voice is not working", function()
            farm()
            listen()
            heard("run")
            assert.equals("failed", last("ack").reason)
            assert.is_false(voice():isListening())
            assert.same({ Taca.Strings.speak("voice.unavailable") }, spoken())
        end)
    end)

    describe("an unsure answer (SPK-5)", function()
        local function picker()
            farm()
            world:enter("t1")
            ctx:frame()
            listen()
            heard("choose", "vehicle.lights", "vehicle.beacon")
            assert.equals("choice", ctx:overlay())
        end

        it("runs nothing and offers the two commands as large buttons", function()
            picker()
            assert.is_false(world.vehicles.t1.lightsOn)
            assert.is_false(world.vehicles.t1.beaconOn)
            assert.is_nil(last("confirmed"))
            local first = ctx:buttonByKey("o:vehicle.lights")
            local second = ctx:buttonByKey("o:vehicle.beacon")
            assert.equals("Lights", first.text)
            assert.equals("Beacon", second.text)
            for _, target in ipairs({ first, second }) do
                assert.is_true(target.rect.h >= 96)
                assert.is_true(target.rect.w >= 96)
            end
            assert.is_true(first.rect.x + first.rect.w <= second.rect.x)
            assert.is_not_nil(ctx:iconInside("lights", first.rect))
            assert.is_true(ctx:hasText("Which one?"))
            assert.is_true(world.cursor)
        end)

        it("runs the one that is clicked, closes, and tells the companion which", function()
            picker()
            ctx:click("Beacon")
            assert.is_nil(ctx:overlay())
            assert.is_true(world.vehicles.t1.beaconOn)
            assert.is_false(world.vehicles.t1.lightsOn)
            local confirmed = last("confirmed")
            assert.same(
                { event = "confirmed", seq = confirmed.seq, command = "vehicle.beacon" },
                confirmed
            )
        end)

        it("runs nothing when it is closed", function()
            picker()
            ctx:click("Close")
            assert.is_nil(ctx:overlay())
            assert.is_false(world.vehicles.t1.lightsOn)
            assert.is_false(world.vehicles.t1.beaconOn)
            assert.is_nil(last("confirmed"))
        end)

        it("offers only what could run now", function()
            farm()
            listen()
            heard("choose", "vehicle.lights", "game.pause")
            assert.equals("choice", ctx:overlay())
            assert.is_nil(ctx:buttonByKey("o:vehicle.lights"))
            assert.is_not_nil(ctx:buttonByKey("o:game.pause"))
        end)

        it("offers nothing that has no phrases", function()
            farm()
            listen()
            heard("choose", "voice.listen", "game.pause")
            assert.same({ "o:game.pause" }, keysOf(ctx:withPrefix("o:")))
        end)

        it("offers the same command once", function()
            farm()
            listen()
            heard("choose", "game.pause", "game.pause")
            assert.equals(1, #ctx:withPrefix("o:"))
        end)

        it("says it did not catch that when neither could run", function()
            farm()
            listen()
            heard("choose", "vehicle.lights", "no.such.command")
            assert.is_nil(ctx:overlay())
            assert.same({ Taca.Strings.speak("voice.none") }, spoken())
        end)

        for _, pct in ipairs({ 100, 130, 160 }) do
            it("keeps both buttons and Close on screen at " .. pct .. "%", function()
                farm({
                    settings = {
                        ["voice.enabled"] = true,
                        ["speech.enabled"] = true,
                        ["ui.scalePct"] = pct,
                    },
                })
                listen()
                heard("choose", "game.pause", "game.board")
                assert.equals(3, #ctx:targets() - 1)
                for _, target in ipairs(ctx:targets()) do
                    local r = target.rect
                    assert.is_true(r.x >= 0 and r.y >= 0, target.key)
                    assert.is_true(r.x + r.w <= 1920 + 1e-6, target.key)
                    assert.is_true(r.y + r.h <= 1080 + 1e-6, target.key)
                end
            end)
        end
    end)

    describe("no match, and trouble", function()
        it("says it did not catch that", function()
            farm()
            listen()
            heard("none")
            assert.is_false(voice():isListening())
            assert.is_true(ctx:hasText("Did not catch that"))
            assert.same({ Taca.Strings.speak("voice.none") }, spoken())
        end)

        it("says voice is not working when the companion reports an error", function()
            farm()
            listen()
            heard("error")
            assert.same({ Taca.Strings.speak("voice.unavailable") }, spoken())
        end)

        it("refuses a status it does not know, and says voice is not working", function()
            farm()
            listen()
            heard("launch")
            assert.equals("failed", last("ack").reason)
            assert.same({ Taca.Strings.speak("voice.unavailable") }, spoken())
        end)

        it("refuses an answer that comes when nobody is listening, and runs nothing", function()
            farm()
            world:enter("t1")
            ctx:frame()
            heard("run", "vehicle.lights")
            assert.equals("timeout", last("ack").reason)
            assert.is_false(world.vehicles.t1.lightsOn)
        end)

        it("refuses an answer that comes after a cancel, without a word", function()
            farm()
            world:enter("t1")
            ctx:frame()
            listen()
            ctx:frames(30)
            listen()
            heard("run", "vehicle.lights")
            assert.equals("timeout", last("ack").reason)
            assert.is_false(world.vehicles.t1.lightsOn)
            assert.same({}, spoken())
            assert.is_false(ctx:hasText(Taca.Strings.label("reason.timeout")))
        end)

        it("ends quietly when voice is switched off mid-recording", function()
            farm()
            listen()
            ctx.app.services.settings:set("voice.enabled", false)
            run(200)
            assert.is_false(voice():isListening())
            assert.is_false(badgeShown())
            assert.is_false(last("listen").on)
            assert.same({}, spoken())
        end)
    end)

    describe("what can be said", function()
        it("is sent with the command list, in English whatever the screen language", function()
            farm()
            link.lines = {}
            ctx.app.services.settings:set("ui.language", "ga")
            run(300)
            local frame = last("commands")
            assert.equals("ga", frame.language)
            assert.equals("en", frame.voiceLanguage)
            local items = {}
            for _, item in ipairs(frame.items) do
                items[item.id] = item
            end
            assert.equals("Soilse", items["vehicle.lights"].label)
            assert.same({ "lights", "the lights" }, items["vehicle.lights"].phrases)
            assert.same({}, items["fleet.enter"].phrases)
            assert.same({}, items["voice.heard"].phrases)
            Taca.Strings.setLanguage("en")
        end)
    end)
end)
