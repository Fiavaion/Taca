-- English: fleet tags, crews, the activity log, the resume card and mod-conflict warnings.
-- Labels are at most 4 words (D12).

Taca.Strings.add("en", {
    -- nickname words, and the order they are read in
    ["nick.order"] = { label = "{first} {second}", speak = "{first} {second}" },
    ["nick.first.1"] = { label = "Big", speak = "Big" },
    ["nick.first.2"] = { label = "Little", speak = "Little" },
    ["nick.first.3"] = { label = "Red", speak = "Red" },
    ["nick.first.4"] = { label = "Blue", speak = "Blue" },
    ["nick.first.5"] = { label = "Green", speak = "Green" },
    ["nick.first.6"] = { label = "Old", speak = "Old" },
    ["nick.first.7"] = { label = "New", speak = "New" },
    ["nick.first.8"] = { label = "Fast", speak = "Fast" },
    ["nick.first.9"] = { label = "Main", speak = "Main" },
    ["nick.first.10"] = { label = "Field", speak = "Field" },
    ["nick.first.11"] = { label = "Yard", speak = "Yard" },
    ["nick.first.12"] = { label = "My", speak = "My" },
    ["nick.second.1"] = { label = "Tractor", speak = "Tractor" },
    ["nick.second.2"] = { label = "Harvester", speak = "Harvester" },
    ["nick.second.3"] = { label = "Trailer", speak = "Trailer" },
    ["nick.second.4"] = { label = "Seeder", speak = "Seeder" },
    ["nick.second.5"] = { label = "Sprayer", speak = "Sprayer" },
    ["nick.second.6"] = { label = "Plough", speak = "Plough" },
    ["nick.second.7"] = { label = "Loader", speak = "Loader" },
    ["nick.second.8"] = { label = "Truck", speak = "Truck" },
    ["nick.second.9"] = { label = "Mower", speak = "Mower" },
    ["nick.second.10"] = { label = "Baler", speak = "Baler" },
    ["nick.second.11"] = { label = "One", speak = "One" },
    ["nick.second.12"] = { label = "Two", speak = "Two" },
    ["nick.second.13"] = { label = "Three", speak = "Three" },
    ["nick.second.14"] = { label = "Helper", speak = "Helper" },
    -- crews
    ["crew.name.1"] = { label = "Harvest crew", speak = "Harvest crew" },
    ["crew.name.2"] = { label = "Seeding crew", speak = "Seeding crew" },
    ["crew.name.3"] = { label = "Hay crew", speak = "Hay crew" },
    ["crew.name.4"] = { label = "Yard crew", speak = "Yard crew" },
    ["crew.name.5"] = { label = "Crew A", speak = "Crew A" },
    ["crew.name.6"] = { label = "Crew B", speak = "Crew B" },
    -- badge shapes and colours
    ["shape.circle"] = { label = "Circle", speak = "Circle" },
    ["shape.square"] = { label = "Square", speak = "Square" },
    ["shape.triangle"] = { label = "Triangle", speak = "Triangle" },
    ["shape.diamond"] = { label = "Diamond", speak = "Diamond" },
    ["shape.star"] = { label = "Star", speak = "Star" },
    ["shape.cross"] = { label = "Cross", speak = "Cross" },
    ["colour.pink"] = { label = "Pink", speak = "Pink" },
    ["colour.blue"] = { label = "Blue", speak = "Blue" },
    ["colour.green"] = { label = "Green", speak = "Green" },
    ["colour.yellow"] = { label = "Yellow", speak = "Yellow" },
    ["colour.orange"] = { label = "Orange", speak = "Orange" },
    ["colour.purple"] = { label = "Purple", speak = "Purple" },
    -- tag icons
    ["tagicon.tag_tractor"] = { label = "Tractor", speak = "Tractor" },
    ["tagicon.tag_harvester"] = { label = "Harvester", speak = "Harvester" },
    ["tagicon.tag_trailer"] = { label = "Trailer", speak = "Trailer" },
    ["tagicon.tag_seeder"] = { label = "Seeder", speak = "Seeder" },
    ["tagicon.tag_sprayer"] = { label = "Sprayer", speak = "Sprayer" },
    ["tagicon.tag_plough"] = { label = "Plough", speak = "Plough" },
    ["tagicon.tag_loader"] = { label = "Loader", speak = "Loader" },
    ["tagicon.tag_truck"] = { label = "Truck", speak = "Truck" },
    ["tagicon.tag_mower"] = { label = "Mower", speak = "Mower" },
    ["tagicon.tag_baler"] = { label = "Baler", speak = "Baler" },
    ["tagicon.tag_car"] = { label = "Car", speak = "Car" },
    ["tagicon.tag_star"] = { label = "Star", speak = "Star" },
    -- fleet
    ["fleet.favourite"] = { label = "Favourite", speak = "Favourite" },
    ["fleet.crew.next"] = { label = "Next in crew", speak = "Next vehicle in the crew" },
    ["fleet.tag.title"] = { label = "Tag this vehicle", speak = "Choose a tag for this vehicle" },
    -- activity log
    ["act.entered"] = { label = "Drove {vehicle}", speak = "You drove {vehicle}" },
    ["act.work.start"] = {
        label = "Started work in {vehicle}",
        speak = "You started work in {vehicle}",
    },
    ["act.work.stop"] = {
        label = "Stopped work in {vehicle}",
        speak = "You stopped work in {vehicle}",
    },
    ["act.worker.start"] = {
        label = "Started worker, {vehicle}",
        speak = "You started a worker in {vehicle}",
    },
    ["act.worker.stop"] = {
        label = "Stopped worker, {vehicle}",
        speak = "You stopped the worker in {vehicle}",
    },
    ["act.attach"] = {
        label = "Changed tool on {vehicle}",
        speak = "You attached or detached a tool on {vehicle}",
    },
    ["act.saved"] = { label = "Saved the game", speak = "You saved the game" },
    -- resume card
    ["resume.title"] = { label = "Welcome back", speak = "Welcome back" },
    ["resume.vehicle"] = { label = "Last drove {vehicle}", speak = "You last drove {vehicle}" },
    ["resume.novehicle"] = { label = "No vehicle yet", speak = "You have not driven a vehicle yet" },
    ["resume.go"] = { label = "Take me there", speak = "Take me to that vehicle" },
    -- mod conflicts
    ["conflict.title"] = { label = "Clashing mod found", speak = "Another mod clashes with Taca" },
    ["conflict.mousesteering"] = {
        label = "Turn off Mouse Steering",
        speak = "Mouse Steering clashes with Taca. Please turn it off in the mod list.",
    },
    ["conflict.vehiclecontroladdon"] = {
        label = "Turn off VCA mod",
        speak = "Vehicle Control Addon clashes with Taca. Please turn it off in the mod list.",
    },
    ["conflict.mousedriving"] = {
        label = "Turn off Mouse Driving",
        speak = "Mouse Driving clashes with Taca. Please turn it off in the mod list.",
    },
    -- overlay
    ["cmd.overlay.close"] = { label = "Close", speak = "Close" },
})
