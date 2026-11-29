-- Gaeilge: clibeanna, meithleacha, an loga gníomhaíochta, an cárta fáilte agus rabhaidh faoi
-- mhodanna contrártha. Labels are at most 4 words (D12). A nickname reads noun first in
-- Irish ("Tarracóir Mór"): see `nick.order`.

Taca.Strings.add("ga", {
    -- nickname words: the describing word, then the naming word
    ["nick.order"] = { label = "{second} {first}", speak = "{second} {first}" },
    ["nick.first.1"] = { label = "Mór", speak = "Mór" },
    ["nick.first.2"] = { label = "Beag", speak = "Beag" },
    ["nick.first.3"] = { label = "Dearg", speak = "Dearg" },
    ["nick.first.4"] = { label = "Gorm", speak = "Gorm" },
    ["nick.first.5"] = { label = "Glas", speak = "Glas" },
    ["nick.first.6"] = { label = "Aosta", speak = "Aosta" },
    ["nick.first.7"] = { label = "Nua", speak = "Nua" },
    ["nick.first.8"] = { label = "Tapa", speak = "Tapa" },
    ["nick.first.9"] = { label = "Príomha", speak = "Príomha" },
    ["nick.first.10"] = { label = "Páirce", speak = "Páirce" },
    ["nick.first.11"] = { label = "Clóis", speak = "Clóis" },
    ["nick.first.12"] = { label = "Againne", speak = "Againne" },
    ["nick.second.1"] = { label = "Tarracóir", speak = "Tarracóir" },
    ["nick.second.2"] = { label = "Buainteoir", speak = "Buainteoir" },
    ["nick.second.3"] = { label = "Leantóir", speak = "Leantóir" },
    ["nick.second.4"] = { label = "Síoladóir", speak = "Síoladóir" },
    ["nick.second.5"] = { label = "Spraeire", speak = "Spraeire" },
    ["nick.second.6"] = { label = "Céachta", speak = "Céachta" },
    ["nick.second.7"] = { label = "Lódaire", speak = "Lódaire" },
    ["nick.second.8"] = { label = "Leoraí", speak = "Leoraí" },
    ["nick.second.9"] = { label = "Lomaire", speak = "Lomaire" },
    ["nick.second.10"] = { label = "Burlaire", speak = "Burlaire" },
    ["nick.second.11"] = { label = "Uimhir 1", speak = "Uimhir a haon" },
    ["nick.second.12"] = { label = "Uimhir 2", speak = "Uimhir a dó" },
    ["nick.second.13"] = { label = "Uimhir 3", speak = "Uimhir a trí" },
    ["nick.second.14"] = { label = "Cúntóir", speak = "Cúntóir" },
    -- crews
    ["crew.name.1"] = { label = "Meitheal fómhair", speak = "Meitheal fómhair" },
    ["crew.name.2"] = { label = "Meitheal curaíochta", speak = "Meitheal curaíochta" },
    ["crew.name.3"] = { label = "Meitheal féir", speak = "Meitheal féir" },
    ["crew.name.4"] = { label = "Meitheal clóis", speak = "Meitheal clóis" },
    ["crew.name.5"] = { label = "Meitheal A", speak = "Meitheal A" },
    ["crew.name.6"] = { label = "Meitheal B", speak = "Meitheal B" },
    -- badge shapes and colours
    ["shape.circle"] = { label = "Ciorcal", speak = "Ciorcal" },
    ["shape.square"] = { label = "Cearnóg", speak = "Cearnóg" },
    ["shape.triangle"] = { label = "Triantán", speak = "Triantán" },
    ["shape.diamond"] = { label = "Diamant", speak = "Diamant" },
    ["shape.star"] = { label = "Réalta", speak = "Réalta" },
    ["shape.cross"] = { label = "Cros", speak = "Cros" },
    ["colour.pink"] = { label = "Bándearg", speak = "Bándearg" },
    ["colour.blue"] = { label = "Gorm", speak = "Gorm" },
    ["colour.green"] = { label = "Glas", speak = "Glas" },
    ["colour.yellow"] = { label = "Buí", speak = "Buí" },
    ["colour.orange"] = { label = "Oráiste", speak = "Oráiste" },
    ["colour.purple"] = { label = "Corcra", speak = "Corcra" },
    -- tag icons
    ["tagicon.tag_tractor"] = { label = "Tarracóir", speak = "Tarracóir" },
    ["tagicon.tag_harvester"] = { label = "Buainteoir", speak = "Buainteoir" },
    ["tagicon.tag_trailer"] = { label = "Leantóir", speak = "Leantóir" },
    ["tagicon.tag_seeder"] = { label = "Síoladóir", speak = "Síoladóir" },
    ["tagicon.tag_sprayer"] = { label = "Spraeire", speak = "Spraeire" },
    ["tagicon.tag_plough"] = { label = "Céachta", speak = "Céachta" },
    ["tagicon.tag_loader"] = { label = "Lódaire", speak = "Lódaire" },
    ["tagicon.tag_truck"] = { label = "Leoraí", speak = "Leoraí" },
    ["tagicon.tag_mower"] = { label = "Lomaire", speak = "Lomaire" },
    ["tagicon.tag_baler"] = { label = "Burlaire", speak = "Burlaire" },
    ["tagicon.tag_car"] = { label = "Carr", speak = "Carr" },
    ["tagicon.tag_star"] = { label = "Réalta", speak = "Réalta" },
    -- fleet
    ["fleet.favourite"] = { label = "Ceanán", speak = "Ceanán" },
    ["fleet.crew.next"] = {
        label = "Ar aghaidh sa mheitheal",
        speak = "An chéad fheithicil eile sa mheitheal",
    },
    ["fleet.tag.title"] = {
        label = "Clibeáil",
        speak = "Roghnaigh clib don fheithicil seo",
    },
    -- activity log
    ["act.entered"] = { label = "Thiomáin tú {vehicle}", speak = "Thiomáin tú {vehicle}" },
    ["act.work.start"] = {
        label = "Obair tosaithe: {vehicle}",
        speak = "Thosaigh tú ag obair le {vehicle}",
    },
    ["act.work.stop"] = {
        label = "Obair stadta: {vehicle}",
        speak = "Stad tú den obair le {vehicle}",
    },
    ["act.worker.start"] = {
        label = "Oibrí tosaithe: {vehicle}",
        speak = "Chuir tú oibrí ag obair le {vehicle}",
    },
    ["act.worker.stop"] = {
        label = "Oibrí stadta: {vehicle}",
        speak = "Stad tú an t-oibrí ar {vehicle}",
    },
    ["act.attach"] = {
        label = "Uirlis athraithe: {vehicle}",
        speak = "Cheangail nó scaoil tú uirlis ar {vehicle}",
    },
    ["act.saved"] = { label = "Cluiche sábháilte", speak = "Shábháil tú an cluiche" },
    -- resume card
    ["resume.title"] = { label = "Fáilte ar ais", speak = "Fáilte ar ais" },
    ["resume.vehicle"] = {
        label = "An uair dheireanach: {vehicle}",
        speak = "{vehicle} an fheithicil dheireanach a thiomáin tú",
    },
    ["resume.novehicle"] = {
        label = "Gan feithicil fós",
        speak = "Níor thiomáin tú feithicil fós",
    },
    ["resume.go"] = { label = "Tabhair ann mé", speak = "Tabhair chuig an bhfeithicil sin mé" },
    -- mod conflicts
    ["conflict.title"] = {
        label = "Mod contrártha aimsithe",
        speak = "Tá mod eile ag teacht salach ar Taca",
    },
    ["conflict.mousesteering"] = {
        label = "Múch Mouse Steering",
        speak = "Tá Mouse Steering ag teacht salach ar Taca. Múch é i liosta na mod, le do thoil.",
    },
    ["conflict.vehiclecontroladdon"] = {
        label = "Múch an mod VCA",
        speak = "Tá Vehicle Control Addon ag teacht salach ar Taca. Múch é i liosta na mod, le do thoil.",
    },
    ["conflict.mousedriving"] = {
        label = "Múch Mouse Driving",
        speak = "Tá Mouse Driving ag teacht salach ar Taca. Múch é i liosta na mod, le do thoil.",
    },
    -- overlay
    ["cmd.overlay.close"] = { label = "Dún", speak = "Dún" },
})
