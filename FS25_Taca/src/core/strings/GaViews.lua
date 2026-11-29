-- Gaeilge: na radhairc lánscáileáin (Clár Feirme, roghnóir feithiclí, eagarthóir clibeanna,
-- socruithe). Labels are at most 4 words (D12).

Taca.Strings.add("ga", {
    -- shared
    ["ui.done"] = { label = "Déanta", speak = "Déanta" },
    ["ui.yes"] = { label = "Tá", speak = "Tá" },
    ["ui.no"] = { label = "Níl", speak = "Níl" },
    -- farm board
    ["board.title"] = { label = "Clár Feirme", speak = "Clár Feirme" },
    ["board.scanning"] = {
        label = "Páirceanna á seiceáil: {done} de {total}",
        speak = "Ag seiceáil na bpáirceanna. {done} de {total} déanta.",
    },
    -- vehicle picker
    ["picker.title"] = { label = "Feithiclí", speak = "Roghnaigh feithicil" },
    ["actions.title"] = { label = "Gach gníomh", speak = "Roghnaigh gníomh" },
    ["picker.empty"] = { label = "Gan feithiclí", speak = "Níl aon fheithicil agat le roghnú." },
    ["picker.fuel"] = { label = "Breosla {pct}%", speak = "Tá an breosla ag {pct} faoin gcéad." },
    ["picker.working"] = {
        label = "Oibrí ag tiomáint",
        speak = "Tá oibrí ag tiomáint na feithicle seo.",
    },
    ["picker.here"] = { label = "Tá tú anseo", speak = "Tá tú san fheithicil seo." },
    -- tag editor
    ["tag.icon"] = { label = "Deilbhín", speak = "Roghnaigh deilbhín" },
    ["tag.shape"] = { label = "Cruth", speak = "Roghnaigh cruth" },
    ["tag.colour"] = { label = "Dath", speak = "Roghnaigh dath" },
    ["tag.first"] = { label = "Tuairisc", speak = "Roghnaigh focal tuairisce don ainm" },
    ["tag.second"] = { label = "Ainm", speak = "Roghnaigh príomhfhocal an ainm" },
    ["tag.crew"] = { label = "Meitheal", speak = "Roghnaigh meitheal" },
    ["tag.none"] = { label = "Dada", speak = "Dada" },
    ["tag.clear"] = { label = "Bain an chlib", speak = "Bain an chlib den fheithicil seo" },
    ["tag.preview"] = {
        label = "Ainm: {name}",
        speak = "{name} a thabharfar ar an bhfeithicil seo.",
    },
    -- settings
    ["settings.less"] = { label = "Níos lú", speak = "Níos lú" },
    ["settings.more"] = { label = "Níos mó", speak = "Níos mó" },
    ["settings.pageMore"] = {
        label = "Tuilleadh socruithe",
        speak = "Taispeáin tuilleadh socruithe",
    },
    ["settings.restore.confirm"] = {
        label = "Athshocraigh gach socrú?",
        speak = "Ar mhaith leat gach socrú a athshocrú?",
    },
})
