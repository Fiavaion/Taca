-- English: the always-on screen pieces (mode indicator, hint bar). Plain everyday words (D12).

Taca.Strings.add("en", {
    ["hud.worker"] = { label = "Worker driving", speak = "A worker is driving" },
    ["hud.assist"] = { label = "Auto steer on", speak = "Auto steer is on" },
    ["hud.sequence"] = {
        label = "{step} (step {index} of {count})",
        speak = "{step}. Step {index} of {count}",
    },
    ["hud.hint"] = { label = "Click: {action}", speak = "Click to {action}" },
})
