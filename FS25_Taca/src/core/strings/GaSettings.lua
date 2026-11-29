-- Gaeilge: leathanach na socruithe (CFG-1). Labels are at most 4 words (D12).

Taca.Strings.add("ga", {
    ["settings.title"] = { label = "Socruithe Taca", speak = "Socruithe Taca" },
    ["settings.restore"] = {
        label = "Athshocraigh gach rud",
        speak = "Cuir gach socrú ar ais mar a bhí ar dtús",
    },
    ["settings.on"] = { label = "Ar siúl", speak = "Ar siúl" },
    ["settings.off"] = { label = "As", speak = "As" },
    -- groups
    ["settings.group.steer"] = { label = "Stiúradh", speak = "Socruithe stiúrtha" },
    ["settings.group.speed"] = {
        label = "Luas agus féachaint",
        speak = "Socruithe luais agus féachana",
    },
    ["settings.group.input"] = { label = "Cliceanna", speak = "Socruithe cliceála" },
    ["settings.group.board"] = { label = "Clár Feirme", speak = "Socruithe an chláir feirme" },
    ["settings.group.display"] = { label = "Scáileán", speak = "Socruithe scáileáin" },
    ["settings.group.speech"] = { label = "Caint", speak = "Socruithe cainte" },
    -- settings
    ["settings.steer.sensitivity"] = {
        label = "Luas stiúrtha",
        speak = "Cé chomh tapa a chasann an luch an roth",
    },
    ["settings.steer.deadZone"] = {
        label = "Neamhaird ar mhionbhogadh",
        speak = "Déan neamhaird de bhogadh beag na luiche",
    },
    ["settings.steer.speedReduce"] = {
        label = "Níos séimhe faoi luas",
        speak = "Stiúir níos séimhe faoi luas",
    },
    ["settings.steer.autoCentre"] = {
        label = "Filleann an roth",
        speak = "Lig don roth filleadh ar an lár",
    },
    ["settings.speed.stepKph"] = {
        label = "Céim luais",
        speak = "An méid a athraíonn gach cliceáil luais",
    },
    ["settings.look.returnSec"] = {
        label = "Filleadh ón bhféachaint",
        speak = "Cá fhad go bhfilleann an fhéachaint",
    },
    ["settings.look.slowPct"] = {
        label = "Moilliú le linn féachana",
        speak = "An méid moillithe agus tú ag féachaint",
    },
    ["settings.input.minIntervalMs"] = {
        label = "Moill chliceála",
        speak = "Moill idir cliceanna a dhéantar arís",
    },
    ["settings.input.smartClick"] = {
        label = "Cliceáil chliste",
        speak = "Lig do chliceáil amháin an rud a moladh a dhéanamh",
    },
    ["settings.board.pause"] = {
        label = "Sos ar an gclár",
        speak = "Cuir an cluiche ar sos ar an gclár feirme",
    },
    ["settings.board.fuelLowPct"] = {
        label = "Breosla íseal ag",
        speak = "Tabhair rabhadh nuair atá an breosla íseal",
    },
    ["settings.board.fillLowPct"] = {
        label = "Uirlis beagnach folamh ag",
        speak = "Tabhair rabhadh nuair atá uirlis beagnach folamh",
    },
    ["settings.board.grainFullPct"] = {
        label = "Grán lán ag",
        speak = "Tabhair rabhadh nuair atá an grán beagnach lán",
    },
    ["settings.board.animalLowPct"] = {
        label = "Soláthar ainmhithe íseal ag",
        speak = "Tabhair rabhadh nuair atá soláthairtí na n-ainmhithe íseal",
    },
    ["settings.board.damagePct"] = {
        label = "Rabhadh damáiste ag",
        speak = "Tabhair rabhadh nuair atá damáiste ar fheithicil",
    },
    ["settings.toast.sound"] = {
        label = "Fuaim le foláirimh",
        speak = "Seinn fuaim le haghaidh foláireamh",
    },
    ["settings.ui.scalePct"] = {
        label = "Méid scáileáin",
        speak = "Méid Taca ar an scáileán",
    },
    ["settings.ui.language"] = { label = "Teanga", speak = "Teanga" },
    ["settings.diag.logLevel"] = {
        label = "Mionsonraí loga",
        speak = "An méid a scríobhtar sa loga",
    },
    ["settings.speech.enabled"] = { label = "Labhair os ard", speak = "Léigh rudaí os ard" },
    ["settings.speech.ratePct"] = {
        label = "Luas cainte",
        speak = "Cé chomh tapa is a labhraítear",
    },
    ["settings.speech.volumePct"] = {
        label = "Airde cainte",
        speak = "Cé chomh hard is a labhraítear",
    },
    ["settings.voice.enabled"] = { label = "Orduithe gutha", speak = "Éist le horduithe gutha" },
    ["settings.voice.saveClips"] = {
        label = "Coinnigh gearrthóga gutha",
        speak = "Coinnigh taifeadtaí d'orduithe gutha",
    },
    -- choice labels
    ["settings.steer.deadZone.1"] = { label = "Dada", speak = "Dada" },
    ["settings.steer.deadZone.2"] = { label = "Bídeach", speak = "Bídeach" },
    ["settings.steer.deadZone.3"] = { label = "Beag", speak = "Beag" },
    ["settings.steer.deadZone.4"] = { label = "Meánach", speak = "Meánach" },
    ["settings.steer.deadZone.5"] = { label = "Mór", speak = "Mór" },
    ["settings.steer.speedReduce.1"] = { label = "As", speak = "As" },
    ["settings.steer.speedReduce.2"] = { label = "Beagán", speak = "Beagán" },
    ["settings.steer.speedReduce.3"] = { label = "Roinnt", speak = "Roinnt" },
    ["settings.steer.speedReduce.4"] = { label = "Go leor", speak = "Go leor" },
    ["settings.steer.autoCentre.1"] = { label = "As", speak = "As" },
    ["settings.steer.autoCentre.2"] = { label = "Mall", speak = "Mall" },
    ["settings.steer.autoCentre.3"] = { label = "Meánach", speak = "Meánach" },
    ["settings.steer.autoCentre.4"] = { label = "Tapa", speak = "Tapa" },
    ["settings.look.returnSec.1"] = { label = "As", speak = "As" },
    ["settings.look.returnSec.2"] = { label = "2 shoicind", speak = "2 shoicind" },
    ["settings.look.returnSec.3"] = { label = "4 shoicind", speak = "4 shoicind" },
    ["settings.look.returnSec.4"] = { label = "6 shoicind", speak = "6 shoicind" },
    ["settings.look.returnSec.5"] = { label = "10 soicind", speak = "10 soicind" },
    ["settings.input.minIntervalMs.1"] = { label = "As", speak = "As" },
    ["settings.input.minIntervalMs.2"] = { label = "Gearr", speak = "Gearr" },
    ["settings.input.minIntervalMs.3"] = { label = "Gnáth", speak = "Gnáth" },
    ["settings.input.minIntervalMs.4"] = { label = "Fada", speak = "Fada" },
    ["settings.input.minIntervalMs.5"] = { label = "Is faide", speak = "Is faide" },
    ["settings.ui.language.1"] = { label = "English", speak = "English" },
    ["settings.ui.language.2"] = { label = "Gaeilge", speak = "Gaeilge" },
    ["settings.diag.logLevel.1"] = { label = "Earráidí amháin", speak = "Earráidí amháin" },
    ["settings.diag.logLevel.2"] = { label = "Rabhaidh", speak = "Rabhaidh" },
    ["settings.diag.logLevel.3"] = { label = "Eolas", speak = "Eolas" },
    ["settings.diag.logLevel.4"] = { label = "Gach rud", speak = "Gach rud" },
})
