-- Gaeilge: céimeanna agus torthaí na sraitheanna oibre (ACT-7, CMD-5). Step labels read as
-- actions of at most 4 words.

Taca.Strings.add("ga", {
    ["seq.step.unfold"] = { label = "Oscail an uirlis", speak = "Ag oscailt na huirlise" },
    ["seq.step.lower"] = { label = "Ísligh an uirlis", speak = "Ag ísliú na huirlise" },
    ["seq.step.power"] = { label = "Uirlis ar siúl", speak = "Ag cur na huirlise ar siúl" },
    ["seq.step.speed"] = { label = "Socraigh luas oibre", speak = "Ag socrú an luais oibre" },
    ["seq.step.assist"] = {
        label = "Uathstiúradh ar siúl",
        speak = "Ag cur an chúnaimh stiúrtha ar siúl",
    },
    ["seq.step.assistoff"] = {
        label = "Uathstiúradh as",
        speak = "Ag múchadh an chúnaimh stiúrtha",
    },
    ["seq.step.stop"] = { label = "Stad an fheithicil", speak = "Ag stad na feithicle" },
    ["seq.step.poweroff"] = { label = "Múch an uirlis", speak = "Ag múchadh na huirlise" },
    ["seq.step.raise"] = { label = "Ardaigh an uirlis", speak = "Ag ardú na huirlise" },
    ["seq.step.fold"] = { label = "Fill an uirlis", speak = "Ag filleadh na huirlise" },
    ["seq.done.start"] = { label = "Réidh chun oibre", speak = "Réidh chun oibre" },
    ["seq.done.stop"] = { label = "Obair stadta", speak = "Tá an obair stadta" },
    ["seq.failed"] = { label = "Stadadh ag: {step}", speak = "Stad an obair ag: {step}" },
})
