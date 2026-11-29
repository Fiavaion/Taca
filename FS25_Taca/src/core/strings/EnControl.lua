-- English: mouse modes, pace on foot and speed read-outs (CTL-6, CTL-7).

Taca.Strings.add("en", {
    ["mode.drive"] = { label = "Drive", speak = "Drive mode. The mouse steers." },
    ["mode.look"] = { label = "Look", speak = "Look mode. The mouse moves the view." },
    ["mode.tool"] = { label = "Tool", speak = "Tool mode. The mouse moves the tool." },
    ["mode.walk"] = { label = "Walk", speak = "Walk mode. The mouse turns you." },
    ["pace.back"] = { label = "Back", speak = "Walking backwards." },
    ["pace.stop"] = { label = "Stop", speak = "Standing still." },
    ["pace.walk"] = { label = "Walk", speak = "Walking." },
    ["pace.run"] = { label = "Run", speak = "Running." },
    ["speed.stopped"] = { label = "Stopped", speak = "Stopped." },
    ["speed.forward"] = { label = "{kph} km/h", speak = "{kph} kilometres per hour." },
    ["speed.reverse"] = {
        label = "Back {kph} km/h",
        speak = "Reversing at {kph} kilometres per hour.",
    },
})
