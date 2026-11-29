-- English: the full-screen views (Farm Board, vehicle picker, tag editor, settings). Labels
-- are at most 4 words, plain and everyday (D12).

Taca.Strings.add("en", {
    -- shared
    ["ui.done"] = { label = "Done", speak = "Done" },
    ["ui.yes"] = { label = "Yes", speak = "Yes" },
    ["ui.no"] = { label = "No", speak = "No" },
    -- farm board
    ["board.title"] = { label = "Farm Board", speak = "Farm Board" },
    ["board.scanning"] = {
        label = "Checking fields {done} of {total}",
        speak = "Checking fields. {done} of {total} done.",
    },
    -- vehicle picker
    ["picker.title"] = { label = "Vehicles", speak = "Choose a vehicle" },
    ["actions.title"] = { label = "All actions", speak = "Choose an action" },
    ["picker.empty"] = { label = "No vehicles", speak = "You have no vehicles to choose." },
    ["picker.fuel"] = { label = "Fuel {pct}%", speak = "Fuel is at {pct} percent." },
    ["picker.working"] = { label = "Worker driving", speak = "A worker is driving this vehicle." },
    ["picker.here"] = { label = "You are here", speak = "You are in this vehicle." },
    -- tag editor
    ["tag.icon"] = { label = "Icon", speak = "Choose an icon" },
    ["tag.shape"] = { label = "Shape", speak = "Choose a shape" },
    ["tag.colour"] = { label = "Colour", speak = "Choose a colour" },
    ["tag.first"] = { label = "First word", speak = "Choose the first word of the name" },
    ["tag.second"] = { label = "Second word", speak = "Choose the second word of the name" },
    ["tag.crew"] = { label = "Crew", speak = "Choose a crew" },
    ["tag.none"] = { label = "None", speak = "None" },
    ["tag.clear"] = { label = "Clear tag", speak = "Take the tag off this vehicle" },
    ["tag.preview"] = {
        label = "Called: {name}",
        speak = "This vehicle will be called {name}.",
    },
    -- settings
    ["settings.less"] = { label = "Less", speak = "Less" },
    ["settings.more"] = { label = "More", speak = "More" },
    ["settings.pageMore"] = { label = "More settings", speak = "Show more settings" },
    ["settings.restore.confirm"] = {
        label = "Reset all settings?",
        speak = "Do you want to reset all settings?",
    },
})
