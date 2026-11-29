-- English: the settings page (CFG-1). Labels are at most 4 words (D12).

Taca.Strings.add("en", {
    ["settings.title"] = { label = "Taca settings", speak = "Taca settings" },
    ["settings.restore"] = {
        label = "Restore defaults",
        speak = "Put every setting back to how it started",
    },
    ["settings.on"] = { label = "On", speak = "On" },
    ["settings.off"] = { label = "Off", speak = "Off" },
    -- groups
    ["settings.group.steer"] = { label = "Steering", speak = "Steering settings" },
    ["settings.group.speed"] = { label = "Speed and look", speak = "Speed and looking settings" },
    ["settings.group.input"] = { label = "Clicks", speak = "Click settings" },
    ["settings.group.board"] = { label = "Farm Board", speak = "Farm Board settings" },
    ["settings.group.display"] = { label = "Screen", speak = "Screen settings" },
    ["settings.group.speech"] = { label = "Speech", speak = "Speech settings" },
    -- settings
    ["settings.steer.sensitivity"] = {
        label = "Steering speed",
        speak = "How fast the mouse turns the wheel",
    },
    ["settings.steer.deadZone"] = {
        label = "Ignore small moves",
        speak = "Ignore small mouse moves",
    },
    ["settings.steer.speedReduce"] = {
        label = "Softer when fast",
        speak = "Steer more gently at speed",
    },
    ["settings.steer.autoCentre"] = {
        label = "Wheel centres itself",
        speak = "Let the wheel return to centre",
    },
    ["settings.speed.stepKph"] = {
        label = "Speed step",
        speak = "How much each speed click changes",
    },
    ["settings.look.returnSec"] = {
        label = "Look returns after",
        speak = "How long before looking returns",
    },
    ["settings.look.slowPct"] = {
        label = "Slow when looking",
        speak = "How much to slow down when looking",
    },
    ["settings.input.minIntervalMs"] = {
        label = "Click delay",
        speak = "Delay between repeated clicks",
    },
    ["settings.input.smartClick"] = {
        label = "Smart click",
        speak = "Let one click do the suggested action",
    },
    ["settings.board.pause"] = {
        label = "Pause on board",
        speak = "Pause the game on the farm board",
    },
    ["settings.board.fuelLowPct"] = { label = "Fuel low at", speak = "Warn when fuel is low" },
    ["settings.board.fillLowPct"] = {
        label = "Tool fill low at",
        speak = "Warn when a tool is nearly empty",
    },
    ["settings.board.grainFullPct"] = {
        label = "Grain full at",
        speak = "Warn when grain is nearly full",
    },
    ["settings.board.animalLowPct"] = {
        label = "Animal supply low at",
        speak = "Warn when animal supplies are low",
    },
    ["settings.board.damagePct"] = {
        label = "Damage warning at",
        speak = "Warn when a vehicle is damaged",
    },
    ["settings.toast.sound"] = { label = "Sound on alerts", speak = "Play a sound for alerts" },
    ["settings.ui.scalePct"] = { label = "Screen size", speak = "Size of Taca on screen" },
    ["settings.ui.language"] = { label = "Language", speak = "Language" },
    ["settings.diag.logLevel"] = { label = "Log detail", speak = "How much to write in the log" },
    ["settings.speech.enabled"] = { label = "Speak aloud", speak = "Read things aloud" },
    ["settings.speech.ratePct"] = { label = "Speech speed", speak = "How fast to speak" },
    ["settings.speech.volumePct"] = { label = "Speech volume", speak = "How loud to speak" },
    ["settings.voice.enabled"] = { label = "Voice commands", speak = "Listen for voice commands" },
    ["settings.voice.saveClips"] = {
        label = "Keep voice clips",
        speak = "Keep recordings of voice commands",
    },
    -- choice labels
    ["settings.steer.deadZone.1"] = { label = "None", speak = "None" },
    ["settings.steer.deadZone.2"] = { label = "Tiny", speak = "Tiny" },
    ["settings.steer.deadZone.3"] = { label = "Small", speak = "Small" },
    ["settings.steer.deadZone.4"] = { label = "Medium", speak = "Medium" },
    ["settings.steer.deadZone.5"] = { label = "Large", speak = "Large" },
    ["settings.steer.speedReduce.1"] = { label = "Off", speak = "Off" },
    ["settings.steer.speedReduce.2"] = { label = "A little", speak = "A little" },
    ["settings.steer.speedReduce.3"] = { label = "Some", speak = "Some" },
    ["settings.steer.speedReduce.4"] = { label = "A lot", speak = "A lot" },
    ["settings.steer.autoCentre.1"] = { label = "Off", speak = "Off" },
    ["settings.steer.autoCentre.2"] = { label = "Slow", speak = "Slow" },
    ["settings.steer.autoCentre.3"] = { label = "Medium", speak = "Medium" },
    ["settings.steer.autoCentre.4"] = { label = "Quick", speak = "Quick" },
    ["settings.look.returnSec.1"] = { label = "Off", speak = "Off" },
    ["settings.look.returnSec.2"] = { label = "2 seconds", speak = "2 seconds" },
    ["settings.look.returnSec.3"] = { label = "4 seconds", speak = "4 seconds" },
    ["settings.look.returnSec.4"] = { label = "6 seconds", speak = "6 seconds" },
    ["settings.look.returnSec.5"] = { label = "10 seconds", speak = "10 seconds" },
    ["settings.input.minIntervalMs.1"] = { label = "Off", speak = "Off" },
    ["settings.input.minIntervalMs.2"] = { label = "Short", speak = "Short" },
    ["settings.input.minIntervalMs.3"] = { label = "Normal", speak = "Normal" },
    ["settings.input.minIntervalMs.4"] = { label = "Long", speak = "Long" },
    ["settings.input.minIntervalMs.5"] = { label = "Longest", speak = "Longest" },
    ["settings.ui.language.1"] = { label = "English", speak = "English" },
    ["settings.ui.language.2"] = { label = "Gaeilge", speak = "Gaeilge" },
    ["settings.diag.logLevel.1"] = { label = "Errors only", speak = "Errors only" },
    ["settings.diag.logLevel.2"] = { label = "Warnings", speak = "Warnings" },
    ["settings.diag.logLevel.3"] = { label = "Information", speak = "Information" },
    ["settings.diag.logLevel.4"] = { label = "Everything", speak = "Everything" },
})
