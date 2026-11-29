-- English: the Farm Board. A card label is at most 6 words (BRD-5) once {vehicle} and
-- {animals} hold a 2-word name and {field} a field number.

Taca.Strings.add("en", {
    -- columns
    ["board.attention"] = { label = "Needs attention", speak = "These things need your attention" },
    ["board.attention.empty"] = { label = "All good", speak = "All good. Nothing needs you." },
    ["board.jobs"] = { label = "Working now", speak = "These workers are busy now" },
    ["board.jobs.empty"] = { label = "Nobody working", speak = "No workers are busy right now." },
    ["board.next"] = { label = "Next up", speak = "These jobs are next" },
    ["board.next.empty"] = { label = "Nothing to do", speak = "There is nothing to do right now." },
    ["board.goto"] = { label = "Go there", speak = "Go there" },

    -- a worker stopped with a problem
    ["attn.worker.out_of_fill"] = {
        label = "{vehicle}: needs refill",
        speak = "{vehicle} has run out of seed, spray or fertiliser.",
    },
    ["attn.worker.out_of_fuel"] = {
        label = "{vehicle}: out of fuel",
        speak = "{vehicle} has run out of fuel.",
    },
    ["attn.worker.tank_full"] = {
        label = "{vehicle}: tank full",
        speak = "The tank on {vehicle} is full.",
    },
    ["attn.worker.blocked"] = {
        label = "{vehicle}: blocked",
        speak = "{vehicle} is blocked and cannot move.",
    },
    ["attn.worker.out_of_money"] = {
        label = "{vehicle}: no money",
        speak = "{vehicle} stopped because there is no money to pay the worker.",
    },
    ["attn.worker.field_not_ready"] = {
        label = "{vehicle}: field not ready",
        speak = "{vehicle} stopped because the field is not ready for this job.",
    },
    ["attn.worker.vehicle_broken"] = {
        label = "{vehicle}: broken",
        speak = "{vehicle} is broken.",
    },
    ["attn.worker.unknown"] = {
        label = "{vehicle}: stopped",
        speak = "The worker on {vehicle} stopped.",
    },

    -- levels
    ["attn.fuel"] = { label = "{vehicle}: fuel low", speak = "{vehicle} is low on fuel." },
    ["attn.fill.seed"] = { label = "{vehicle}: seed low", speak = "{vehicle} is low on seed." },
    ["attn.fill.spray"] = { label = "{vehicle}: spray low", speak = "{vehicle} is low on spray." },
    ["attn.fill.fertiliser"] = {
        label = "{vehicle}: fertiliser low",
        speak = "{vehicle} is low on fertiliser.",
    },
    ["attn.full"] = {
        label = "{vehicle}: grain full",
        speak = "The grain tank on {vehicle} is full.",
    },
    ["attn.damage"] = { label = "{vehicle}: badly worn", speak = "{vehicle} is badly worn." },
    ["attn.food"] = { label = "{animals}: food low", speak = "The {animals} are low on food." },
    ["attn.water"] = { label = "{animals}: water low", speak = "The {animals} are low on water." },

    -- quiet notices (not cards)
    ["notice.worker.finished"] = {
        label = "{vehicle}: job done",
        speak = "{vehicle} has finished its job.",
    },
    ["notice.worker.stopped"] = {
        label = "{vehicle}: stopped",
        speak = "You stopped the worker on {vehicle}.",
    },

    -- working now
    ["job.fieldwork"] = { label = "{vehicle}: working", speak = "{vehicle} is working in a field." },
    ["job.fieldwork.field"] = {
        label = "{vehicle}: field {field}",
        speak = "{vehicle} is working on field {field}.",
    },
    ["job.goto"] = { label = "{vehicle}: driving", speak = "{vehicle} is driving to a place." },
    ["job.deliver"] = { label = "{vehicle}: delivering", speak = "{vehicle} is delivering goods." },
    ["job.conveyor"] = { label = "{vehicle}: moving goods", speak = "{vehicle} is moving goods." },
    ["job.other"] = { label = "{vehicle}: working", speak = "{vehicle} is working." },

    -- next up
    ["field.harvest"] = {
        label = "Field {field}: harvest",
        speak = "Field {field} is ready to harvest.",
    },
    ["field.mow"] = {
        label = "Field {field}: cut grass",
        speak = "Field {field} has grass to cut.",
    },
    ["field.plough"] = { label = "Field {field}: plough", speak = "Field {field} needs ploughing." },
    ["field.cultivate"] = {
        label = "Field {field}: cultivate",
        speak = "Field {field} needs cultivating.",
    },
    ["field.lime"] = { label = "Field {field}: spread lime", speak = "Field {field} needs lime." },
    ["field.sow"] = { label = "Field {field}: sow", speak = "Field {field} is ready to sow." },
    ["field.fertilise"] = {
        label = "Field {field}: fertilise",
        speak = "Field {field} can be fertilised.",
    },
    ["field.weed"] = { label = "Field {field}: kill weeds", speak = "Field {field} has weeds." },
    ["field.withered"] = {
        label = "Field {field}: crop lost",
        speak = "The crop on field {field} died. Cultivate it to start again.",
    },
    ["field.growing"] = { label = "Field {field}: growing", speak = "Field {field} is growing." },
    ["field.wait"] = { label = "Field {field}: wait", speak = "Field {field} needs nothing yet." },
})
