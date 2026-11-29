-- English: work sequence steps and outcomes (ACT-7, CMD-5). A failed sequence names its step
-- in plain words, so step labels read as actions of at most 4 words.

Taca.Strings.add("en", {
    ["seq.step.unfold"] = { label = "Unfold the tool", speak = "Unfolding the tool" },
    ["seq.step.lower"] = { label = "Lower the tool", speak = "Lowering the tool" },
    ["seq.step.power"] = { label = "Turn the tool on", speak = "Turning the tool on" },
    ["seq.step.speed"] = { label = "Set work speed", speak = "Setting the work speed" },
    ["seq.step.assist"] = { label = "Auto steer on", speak = "Turning steering help on" },
    ["seq.step.assistoff"] = { label = "Auto steer off", speak = "Turning steering help off" },
    ["seq.step.stop"] = { label = "Stop the vehicle", speak = "Stopping the vehicle" },
    ["seq.step.poweroff"] = { label = "Turn the tool off", speak = "Turning the tool off" },
    ["seq.step.raise"] = { label = "Raise the tool", speak = "Raising the tool" },
    ["seq.step.fold"] = { label = "Fold the tool", speak = "Folding the tool" },
    ["seq.done.start"] = { label = "Ready to work", speak = "Ready to work" },
    ["seq.done.stop"] = { label = "Work stopped", speak = "Work has stopped" },
    ["seq.failed"] = { label = "Stopped at: {step}", speak = "Work stopped at: {step}" },
})
