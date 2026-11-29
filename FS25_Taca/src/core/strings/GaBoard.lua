-- Gaeilge: an Clár Feirme. A card label is at most 6 words (BRD-5) once {vehicle} and
-- {animals} hold a 2-word name and {field} a field number.

Taca.Strings.add("ga", {
    -- columns
    ["board.attention"] = {
        label = "Aird ag teastáil",
        speak = "Teastaíonn d'aird ó na rudaí seo",
    },
    ["board.attention.empty"] = {
        label = "Gach rud go breá",
        speak = "Gach rud go breá. Níl aon rud ag teastáil uait.",
    },
    ["board.jobs"] = { label = "Ag obair anois", speak = "Tá na hoibrithe seo gnóthach anois" },
    ["board.jobs.empty"] = {
        label = "Gan aon oibrí",
        speak = "Níl aon oibrí gnóthach faoi láthair.",
    },
    ["board.next"] = { label = "Le déanamh", speak = "Seo iad na chéad jabanna eile" },
    ["board.next.empty"] = {
        label = "Faic le déanamh",
        speak = "Níl aon rud le déanamh faoi láthair.",
    },
    ["board.goto"] = { label = "Téigh ann", speak = "Téigh ann" },

    -- a worker stopped with a problem
    ["attn.worker.out_of_fill"] = {
        label = "{vehicle}: athlíonadh de dhíth",
        speak = "Níl síol, sprae ná leasachán fágtha ag {vehicle}.",
    },
    ["attn.worker.out_of_fuel"] = {
        label = "{vehicle}: gan bhreosla",
        speak = "Níl breosla fágtha ag {vehicle}.",
    },
    ["attn.worker.tank_full"] = {
        label = "{vehicle}: umar lán",
        speak = "Tá an t-umar ar {vehicle} lán.",
    },
    ["attn.worker.blocked"] = {
        label = "{vehicle}: bac air",
        speak = "Tá bac ar {vehicle} agus ní féidir leis bogadh.",
    },
    ["attn.worker.out_of_money"] = {
        label = "{vehicle}: gan airgead",
        speak = "Stad {vehicle} mar níl airgead ann chun an t-oibrí a íoc.",
    },
    ["attn.worker.field_not_ready"] = {
        label = "{vehicle}: páirc gan réiteach",
        speak = "Stad {vehicle} mar níl an pháirc réidh don obair seo.",
    },
    ["attn.worker.vehicle_broken"] = {
        label = "{vehicle}: briste",
        speak = "Tá {vehicle} briste.",
    },
    ["attn.worker.unknown"] = {
        label = "{vehicle}: stadta",
        speak = "Stad an t-oibrí ar {vehicle}.",
    },

    -- levels
    ["attn.fuel"] = {
        label = "{vehicle}: breosla íseal",
        speak = "Tá an breosla íseal ar {vehicle}.",
    },
    ["attn.fill.seed"] = {
        label = "{vehicle}: síol íseal",
        speak = "Tá an síol ag éirí gann ar {vehicle}.",
    },
    ["attn.fill.spray"] = {
        label = "{vehicle}: sprae íseal",
        speak = "Tá an sprae ag éirí gann ar {vehicle}.",
    },
    ["attn.fill.fertiliser"] = {
        label = "{vehicle}: leasachán íseal",
        speak = "Tá an leasachán ag éirí gann ar {vehicle}.",
    },
    ["attn.full"] = {
        label = "{vehicle}: grán lán",
        speak = "Tá an t-umar gráin ar {vehicle} lán.",
    },
    ["attn.damage"] = { label = "{vehicle}: an-chaite", speak = "Tá {vehicle} an-chaite." },
    ["attn.food"] = {
        label = "{animals}: bia íseal",
        speak = "{animals}: tá an bia ag éirí gann.",
    },
    ["attn.water"] = {
        label = "{animals}: uisce íseal",
        speak = "{animals}: tá an t-uisce ag éirí gann.",
    },

    -- quiet notices (not cards)
    ["notice.worker.finished"] = {
        label = "{vehicle}: jab déanta",
        speak = "Tá a jab críochnaithe ag {vehicle}.",
    },
    ["notice.worker.stopped"] = {
        label = "{vehicle}: stadta",
        speak = "Stad tú an t-oibrí ar {vehicle}.",
    },

    -- working now
    ["job.fieldwork"] = {
        label = "{vehicle}: ag obair",
        speak = "Tá {vehicle} ag obair i bpáirc.",
    },
    ["job.fieldwork.field"] = {
        label = "{vehicle}: páirc {field}",
        speak = "Tá {vehicle} ag obair i bpáirc {field}.",
    },
    ["job.goto"] = {
        label = "{vehicle}: ag tiomáint",
        speak = "Tá {vehicle} ag tiomáint go háit.",
    },
    ["job.deliver"] = {
        label = "{vehicle}: ag seachadadh",
        speak = "Tá {vehicle} ag seachadadh earraí.",
    },
    ["job.conveyor"] = {
        label = "{vehicle}: ag bogadh earraí",
        speak = "Tá {vehicle} ag bogadh earraí.",
    },
    ["job.other"] = { label = "{vehicle}: ag obair", speak = "Tá {vehicle} ag obair." },

    -- next up
    ["field.harvest"] = {
        label = "Páirc {field}: fómhar",
        speak = "Tá páirc {field} réidh le baint.",
    },
    ["field.mow"] = {
        label = "Páirc {field}: bain féar",
        speak = "Tá féar le baint i bpáirc {field}.",
    },
    ["field.plough"] = {
        label = "Páirc {field}: treabh",
        speak = "Tá treabhadh de dhíth ar pháirc {field}.",
    },
    ["field.cultivate"] = {
        label = "Páirc {field}: saothraigh",
        speak = "Tá saothrú de dhíth ar pháirc {field}.",
    },
    ["field.lime"] = {
        label = "Páirc {field}: scaip aol",
        speak = "Tá aol de dhíth ar pháirc {field}.",
    },
    ["field.sow"] = {
        label = "Páirc {field}: cuir síol",
        speak = "Tá páirc {field} réidh le cur.",
    },
    ["field.fertilise"] = {
        label = "Páirc {field}: leasaigh",
        speak = "Is féidir páirc {field} a leasú.",
    },
    ["field.weed"] = {
        label = "Páirc {field}: maraigh fiailí",
        speak = "Tá fiailí i bpáirc {field}.",
    },
    ["field.withered"] = {
        label = "Páirc {field}: barr caillte",
        speak = "Fuair an barr i bpáirc {field} bás. Saothraigh í chun tosú arís.",
    },
    ["field.growing"] = { label = "Páirc {field}: ag fás", speak = "Tá páirc {field} ag fás." },
    ["field.wait"] = {
        label = "Páirc {field}: fan",
        speak = "Níl aon rud de dhíth ar pháirc {field} fós.",
    },
})
