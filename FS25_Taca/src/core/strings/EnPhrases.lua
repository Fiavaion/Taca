-- What the player can say for each command (SPK-4), in English. The first phrase is the
-- English words on the button. A command that flips a state has no "on" or "off" form: voice commands carry no
-- argument, so "lights off" could only flip the lights, and would turn them on if they were
-- off.

Taca.Phrases.LIST = {
    -- the vehicle
    ["vehicle.engine"] = { "engine", "the engine" },
    ["vehicle.stop"] = { "stop", "stop the tractor", "halt" },
    ["vehicle.speed.up"] = { "faster", "speed up", "go faster" },
    ["vehicle.speed.down"] = { "slower", "slow down", "go slower" },
    ["vehicle.cruise"] = { "hold speed", "cruise control" },
    ["vehicle.lights"] = { "lights", "the lights" },
    ["vehicle.beacon"] = { "beacon", "beacon light" },
    ["vehicle.direction"] = { "reverse", "change direction" },
    ["vehicle.camera"] = { "camera", "next camera" },
    ["vehicle.lookbehind"] = { "look behind", "look back" },
    -- tools
    ["tool.lower"] = { "lower tool", "lower the tool" },
    ["tool.fold"] = { "unfold tool", "unfold the tool" },
    ["tool.power"] = { "tool on", "tool power" },
    ["tool.attach"] = { "attach", "attach tool" },
    ["tool.unload"] = { "unload", "tip it" },
    ["tool.pipe"] = { "pipe", "the pipe" },
    ["tool.cover"] = { "cover", "the cover" },
    ["tool.next"] = { "next tool" },
    -- helpers
    ["assist.worker"] = { "worker", "hire a worker" },
    ["assist.steer"] = { "auto steer", "steering help" },
    ["assist.lines"] = { "guide lines" },
    -- the fleet
    ["fleet.next"] = { "next vehicle" },
    ["fleet.prev"] = { "last vehicle", "previous vehicle" },
    ["fleet.leave"] = { "get out" },
    ["fleet.picker"] = { "vehicles", "choose a vehicle" },
    -- mouse modes and walking
    ["mode.look"] = { "look around" },
    ["mode.tool"] = { "move tool", "move the tool" },
    ["mode.toolaxes"] = { "next part" },
    ["mode.walk"] = { "walk", "start walking" },
    ["walk.faster"] = { "walk faster" },
    ["walk.slower"] = { "walk slower" },
    ["walk.stop"] = { "stop walking" },
    ["foot.enter"] = { "get in" },
    ["smart.click"] = { "do it" },
    -- work
    ["work.start"] = { "start work", "start working" },
    ["work.stop"] = { "stop work", "stop working" },
    -- the game and Taca's screens
    ["game.wheel"] = { "actions", "action wheel" },
    ["game.board"] = { "farm board", "the board" },
    ["game.pause"] = { "pause", "pause the game" },
    ["game.time.faster"] = { "time faster" },
    ["game.time.slower"] = { "time slower" },
    ["game.save"] = { "save game", "save the game" },
    ["game.settings"] = { "settings" },
    ["game.actions"] = { "all actions" },
    ["overlay.close"] = { "close", "close this" },
    -- speech
    ["speech.again"] = { "say again", "say that again" },
    ["speech.read"] = { "read this" },
}
