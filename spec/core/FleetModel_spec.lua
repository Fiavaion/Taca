local Load = require("spec.support.load")

describe("FleetModel", function()
    local fleet, logLines

    local function card(id, name, extra)
        local out = { id = id, name = name }
        for key, value in pairs(extra or {}) do
            out[key] = value
        end
        return out
    end

    local function ids(cards)
        local out = {}
        for index = 1, #cards do
            out[index] = cards[index].id
        end
        return out
    end

    before_each(function()
        Load.core()
        logLines = Load.captureLog("debug")
        fleet = Taca.FleetModel.new()
    end)

    describe("pick-lists (FLT-1)", function()
        it("offers the fixed shapes and colours", function()
            assert.same(
                { "circle", "square", "triangle", "diamond", "star", "cross" },
                Taca.FleetModel.SHAPES
            )
            assert.same(
                { "orange", "blue", "green", "pink", "yellow", "purple" },
                Taca.FleetModel.COLOURS
            )
        end)

        it("offers 12 icons, 12 first words, 14 second words and 6 crew names", function()
            assert.equals(12, #Taca.FleetModel.ICONS)
            assert.equals(12, #Taca.FleetModel.NICK_FIRST)
            assert.equals(14, #Taca.FleetModel.NICK_SECOND)
            assert.equals(6, #Taca.FleetModel.CREW_NAMES)
        end)

        it("has a string for every pick-list entry", function()
            local function has(id)
                assert.is_true(Taca.Strings.has(id), id)
                assert.is_true(Taca.Strings.speak(id) ~= id, id)
            end
            for _, icon in ipairs(Taca.FleetModel.ICONS) do
                has("tagicon." .. icon)
            end
            for _, shape in ipairs(Taca.FleetModel.SHAPES) do
                has("shape." .. shape)
            end
            for _, colour in ipairs(Taca.FleetModel.COLOURS) do
                has("colour." .. colour)
            end
            for index = 1, #Taca.FleetModel.NICK_FIRST do
                has("nick.first." .. index)
            end
            for index = 1, #Taca.FleetModel.NICK_SECOND do
                has("nick.second." .. index)
            end
            for index = 1, #Taca.FleetModel.CREW_NAMES do
                has("crew.name." .. index)
            end
        end)

        it("keeps the nickname strings equal to the pick-lists", function()
            for index, word in ipairs(Taca.FleetModel.NICK_FIRST) do
                assert.equals(word, Taca.Strings.label("nick.first." .. index))
            end
            for index, word in ipairs(Taca.FleetModel.NICK_SECOND) do
                assert.equals(word, Taca.Strings.label("nick.second." .. index))
            end
            for index, word in ipairs(Taca.FleetModel.CREW_NAMES) do
                assert.equals(word, Taca.Strings.label("crew.name." .. index))
            end
        end)
    end)

    describe("strings", function()
        it("has text for the fleet, activity, resume and overlay ids", function()
            local ids = {
                "fleet.favourite",
                "fleet.crew.next",
                "fleet.tag.title",
                "act.entered",
                "act.work.start",
                "act.work.stop",
                "act.worker.start",
                "act.worker.stop",
                "act.attach",
                "act.saved",
                "cmd.overlay.close",
            }
            for _, id in ipairs(ids) do
                assert.is_true(Taca.Strings.has(id), id)
            end
            assert.equals("Favourite", Taca.Strings.label("fleet.favourite"))
            assert.equals("Next in crew", Taca.Strings.label("fleet.crew.next"))
            assert.equals("Close", Taca.Strings.label("cmd.overlay.close"))
            assert.equals("Welcome back", Taca.Strings.label("resume.title"))
            assert.equals("Take me there", Taca.Strings.label("resume.go"))
        end)

        it("keeps fleet labels to four words or fewer and gives each a speak text", function()
            local prefixes = {
                "nick%.",
                "crew%.",
                "shape%.",
                "colour%.",
                "tagicon%.",
                "act%.",
                "resume%.",
                "conflict%.",
                "fleet%.",
            }
            local checked = 0
            for id, entry in pairs(Taca.Strings.TABLES.en) do
                for _, prefix in ipairs(prefixes) do
                    if string.find(id, "^" .. prefix) then
                        checked = checked + 1
                        assert.is_true(Taca.Util.wordCount(entry.label) <= 4, id)
                        assert.is_true(#entry.speak > 0, id)
                    end
                end
            end
            assert.is_true(checked > 60)
        end)
    end)

    describe("tags", function()
        it("stores a full tag and returns a copy", function()
            local tag = {
                icon = "tag_harvester",
                shape = "star",
                colour = "orange",
                nickFirst = 3,
                nickSecond = 2,
            }
            assert.is_true(fleet:setTag("v1", tag))
            local read = fleet:tag("v1")
            assert.same(tag, read)
            read.icon = "tag_car"
            assert.equals("tag_harvester", fleet:tag("v1").icon)
        end)

        it("returns nil for an untagged vehicle", function()
            assert.is_nil(fleet:tag("v1"))
        end)

        it("accepts a partial tag", function()
            assert.is_true(fleet:setTag("v1", { shape = "circle" }))
            assert.same({ shape = "circle" }, fleet:tag("v1"))
        end)

        it("allows a nickname with no first word", function()
            assert.is_true(fleet:setTag("v1", { nickFirst = 0, nickSecond = 4 }))
            assert.same({ nickFirst = 0, nickSecond = 4 }, fleet:tag("v1"))
        end)

        it("replaces the whole tag", function()
            fleet:setTag("v1", { icon = "tag_car", shape = "cross" })
            fleet:setTag("v1", { colour = "pink" })
            assert.same({ colour = "pink" }, fleet:tag("v1"))
        end)

        it("refuses values that are not in the pick-lists", function()
            assert.same({ false, "not_found" }, { fleet:setTag("v1", { icon = "tag_boat" }) })
            assert.same({ false, "not_found" }, { fleet:setTag("v1", { shape = "hexagon" }) })
            assert.same({ false, "not_found" }, { fleet:setTag("v1", { colour = "teal" }) })
            assert.same({ false, "not_found" }, { fleet:setTag("v1", { nickSecond = 15 }) })
            assert.same(
                { false, "not_found" },
                { fleet:setTag("v1", { nickFirst = 13, nickSecond = 1 }) }
            )
            assert.same(
                { false, "not_found" },
                { fleet:setTag("v1", { nickFirst = -1, nickSecond = 1 }) }
            )
            assert.same({ false, "not_found" }, { fleet:setTag("v1", { nickSecond = 1.5 }) })
            assert.same({ false, "not_found" }, { fleet:setTag("v1", { nickSecond = "2" }) })
            assert.is_nil(fleet:tag("v1"))
        end)

        it("refuses a first word with no second word", function()
            assert.same({ false, "not_found" }, { fleet:setTag("v1", { nickFirst = 2 }) })
        end)

        it("refuses a bad id or a tag that is not a table", function()
            assert.same({ false, "not_found" }, { fleet:setTag(nil, { icon = "tag_car" }) })
            assert.same({ false, "not_found" }, { fleet:setTag("", { icon = "tag_car" }) })
            assert.same({ false, "not_found" }, { fleet:setTag("v1", "tag_car") })
            assert.same({ false, "not_found" }, { fleet:setTag("v1", nil) })
        end)

        it("keeps the old tag when a new one is refused", function()
            fleet:setTag("v1", { icon = "tag_car" })
            fleet:setTag("v1", { icon = "nope" })
            assert.equals("tag_car", fleet:tag("v1").icon)
        end)

        it("treats an empty tag as clearing it", function()
            fleet:setTag("v1", { icon = "tag_car" })
            assert.is_true(fleet:setTag("v1", {}))
            assert.is_nil(fleet:tag("v1"))
        end)

        it("clears a tag, and clearing an untagged vehicle is harmless", function()
            fleet:setTag("v1", { icon = "tag_car" })
            fleet:clearTag("v1")
            fleet:clearTag("v2")
            assert.is_nil(fleet:tag("v1"))
        end)
    end)

    describe("displayName", function()
        it("shortens the game's name to two words when untagged", function()
            assert.equals("Fendt 942", fleet:displayName(card("v1", "Fendt 942 Vario")))
            assert.equals("Claas", fleet:displayName(card("v1", "Claas")))
        end)

        it("copes with a missing or odd name", function()
            assert.equals("", fleet:displayName(card("v1", nil)))
            assert.equals("", fleet:displayName(card("v1", 42)))
            assert.equals("", fleet:displayName(nil))
        end)

        it("uses the nickname words when there is one", function()
            fleet:setTag("v1", { nickFirst = 1, nickSecond = 1 })
            assert.equals("Big Tractor", fleet:displayName(card("v1", "Fendt 942 Vario")))
        end)

        it("uses just the second word when there is no first word", function()
            fleet:setTag("v1", { nickFirst = 0, nickSecond = 13 })
            assert.equals("Three", fleet:displayName(card("v1", "Fendt 942 Vario")))
        end)

        it("ignores a tag that has no nickname", function()
            fleet:setTag("v1", { icon = "tag_car" })
            assert.equals("Fendt 942", fleet:displayName(card("v1", "Fendt 942 Vario")))
        end)

        it("follows the language of the string table", function()
            Taca.Strings.add("ga", {
                ["nick.first.1"] = { label = "Mor", speak = "Mor" },
                ["nick.second.1"] = { label = "Tarracoir", speak = "Tarracoir" },
            })
            fleet:setTag("v1", { nickFirst = 1, nickSecond = 1 })
            Taca.Strings.setLanguage("ga")
            assert.equals("Mor Tarracoir", fleet:displayName(card("v1", "Fendt")))
        end)
    end)

    describe("favourites (FLT-2)", function()
        it("sets, reads and toggles", function()
            assert.is_false(fleet:isFavourite("v1"))
            fleet:setFavourite("v1", true)
            assert.is_true(fleet:isFavourite("v1"))
            fleet:setFavourite("v1", false)
            assert.is_false(fleet:isFavourite("v1"))
            assert.is_true(fleet:toggleFavourite("v1"))
            assert.is_false(fleet:toggleFavourite("v1"))
        end)

        it("returns a copy of the set", function()
            fleet:setFavourite("v1", true)
            fleet:setFavourite("v2", true)
            local favs = fleet:favourites()
            assert.same({ v1 = true, v2 = true }, favs)
            favs.v3 = true
            assert.is_false(fleet:isFavourite("v3"))
        end)

        it("ignores a bad id", function()
            assert.is_false(fleet:setFavourite(nil, true))
            assert.is_false(fleet:toggleFavourite(7))
            assert.same({}, fleet:favourites())
        end)
    end)

    describe("crews (FLT-3)", function()
        it("creates crews with increasing ids from a name index", function()
            assert.equals(1, fleet:createCrew(1))
            assert.equals(2, fleet:createCrew(5))
            local crews = fleet:crews()
            assert.same({ id = 1, nameIndex = 1, members = {} }, crews[1])
            assert.same({ id = 2, nameIndex = 5, members = {} }, crews[2])
        end)

        it("refuses a name that is not in the list", function()
            assert.same({ nil, "not_found" }, { fleet:createCrew(0) })
            assert.same({ nil, "not_found" }, { fleet:createCrew(7) })
            assert.same({ nil, "not_found" }, { fleet:createCrew(1.5) })
            assert.same({ nil, "not_found" }, { fleet:createCrew("1") })
            assert.same({}, fleet:crews())
        end)

        it("never reuses an id after a delete", function()
            local first = fleet:createCrew(1)
            fleet:deleteCrew(first)
            assert.equals(2, fleet:createCrew(1))
        end)

        it("adds vehicles in order and finds a vehicle's crew", function()
            local crew = fleet:createCrew(2)
            assert.is_true(fleet:addToCrew(crew, "v2"))
            assert.is_true(fleet:addToCrew(crew, "v1"))
            assert.same({ id = crew, nameIndex = 2, members = { "v2", "v1" } }, fleet:crewOf("v1"))
            assert.is_nil(fleet:crewOf("v9"))
        end)

        it("moves a vehicle that is added to a second crew", function()
            local a = fleet:createCrew(1)
            local b = fleet:createCrew(2)
            fleet:addToCrew(a, "v1")
            fleet:addToCrew(a, "v2")
            fleet:addToCrew(b, "v1")
            assert.same({ "v2" }, fleet:crews()[1].members)
            assert.same({ "v1" }, fleet:crews()[2].members)
            assert.equals(b, fleet:crewOf("v1").id)
        end)

        it("does not list a vehicle twice when it is added to the same crew again", function()
            local a = fleet:createCrew(1)
            fleet:addToCrew(a, "v1")
            fleet:addToCrew(a, "v1")
            assert.same({ "v1" }, fleet:crewOf("v1").members)
        end)

        it("refuses an unknown crew or a bad vehicle id", function()
            assert.same({ false, "not_found" }, { fleet:addToCrew(9, "v1") })
            local a = fleet:createCrew(1)
            assert.same({ false, "not_found" }, { fleet:addToCrew(a, nil) })
            assert.same({ false, "not_found" }, { fleet:addToCrew(a, "") })
        end)

        it("removes a vehicle from its crew", function()
            local a = fleet:createCrew(1)
            fleet:addToCrew(a, "v1")
            assert.is_true(fleet:removeFromCrew("v1"))
            assert.is_nil(fleet:crewOf("v1"))
            assert.same({ false, "not_found" }, { fleet:removeFromCrew("v1") })
            assert.equals(1, #fleet:crews())
        end)

        it("deletes a crew and frees its vehicles, leaving tags and favourites alone", function()
            local a = fleet:createCrew(1)
            fleet:addToCrew(a, "v1")
            fleet:setTag("v1", { icon = "tag_car" })
            fleet:setFavourite("v1", true)
            assert.is_true(fleet:deleteCrew(a))
            assert.is_nil(fleet:crewOf("v1"))
            assert.same({}, fleet:crews())
            assert.equals("tag_car", fleet:tag("v1").icon)
            assert.is_true(fleet:isFavourite("v1"))
            assert.same({ false, "not_found" }, { fleet:deleteCrew(a) })
        end)

        it("returns copies and sorts crews by id", function()
            local a = fleet:createCrew(3)
            fleet:createCrew(1)
            fleet:addToCrew(a, "v1")
            fleet:crewOf("v1").members[1] = "x"
            fleet:crews()[1].members[1] = "y"
            assert.same({ "v1" }, fleet:crewOf("v1").members)
            assert.same({ 1, 2 }, { fleet:crews()[1].id, fleet:crews()[2].id })
        end)
    end)

    describe("order (FLT-2, FLT-4)", function()
        it("puts favourites first, then crews by crew id, then the rest", function()
            local one = fleet:createCrew(1)
            local two = fleet:createCrew(2)
            fleet:addToCrew(two, "c")
            fleet:addToCrew(one, "d")
            fleet:addToCrew(one, "b")
            fleet:setFavourite("f", true)
            local cards = {
                card("r", "Rest"),
                card("c", "Crew two"),
                card("f", "Zebra fav"),
                card("d", "Dee"),
                card("b", "Bee"),
            }
            assert.same({ "f", "b", "d", "c", "r" }, ids(fleet:order(cards)))
        end)

        it("keeps a favourite in the favourites group even when it is in a crew", function()
            local one = fleet:createCrew(1)
            fleet:addToCrew(one, "a")
            fleet:setFavourite("a", true)
            local cards = { card("z", "Zed"), card("a", "Alpha") }
            assert.same({ "a", "z" }, ids(fleet:order(cards)))
        end)

        it("sorts by display name ignoring case, then by id for ties", function()
            local cards = {
                card("3", "alpha Beta"),
                card("2", "Alpha Beta"),
                card("1", "ALPHA beta"),
                card("4", "Able One"),
                card("5", "zulu Two"),
            }
            assert.same({ "4", "1", "2", "3", "5" }, ids(fleet:order(cards)))
        end)

        it("sorts by the nickname, not the game name", function()
            fleet:setTag("a", { nickFirst = 0, nickSecond = 8 })
            local cards = { card("a", "Aaa Aaa"), card("b", "Bbb Bbb"), card("c", "Truck Zzz") }
            assert.same({ "b", "a", "c" }, ids(fleet:order(cards)))
        end)

        it("does not change the input list or its cards", function()
            local cards = { card("b", "Bee"), card("a", "Alpha") }
            fleet:order(cards)
            assert.same({ "b", "a" }, ids(cards))
        end)

        it("returns an empty list for no cards and skips cards without an id", function()
            assert.same({}, fleet:order({}))
            assert.same(
                { "a" },
                ids(fleet:order({ card(nil, "No id"), card("a", "Alpha"), "junk" }))
            )
        end)

        it("gives the same order every time", function()
            local cards = {}
            for index = 1, 30 do
                cards[index] = card("id" .. index, "Name " .. (index % 4))
            end
            local first = ids(fleet:order(cards))
            for _ = 1, 5 do
                assert.same(first, ids(fleet:order(cards)))
            end
        end)
    end)

    describe("cycle (FLT-2)", function()
        local cards

        before_each(function()
            cards = { card("a", "Alpha"), card("b", "Bravo"), card("c", "Charlie") }
        end)

        it("moves forward and back through the ordered list", function()
            assert.equals("b", fleet:cycle("a", 1, cards))
            assert.equals("c", fleet:cycle("b", 1, cards))
            assert.equals("a", fleet:cycle("b", -1, cards))
        end)

        it("wraps at both ends", function()
            assert.equals("a", fleet:cycle("c", 1, cards))
            assert.equals("c", fleet:cycle("a", -1, cards))
        end)

        it("follows favourites first", function()
            fleet:setFavourite("c", true)
            assert.equals("a", fleet:cycle("c", 1, cards))
            assert.equals("c", fleet:cycle("a", -1, cards))
        end)

        it(
            "starts at the first, or the last when going back, when the current id is nil or unknown",
            function()
                assert.equals("a", fleet:cycle(nil, 1, cards))
                assert.equals("c", fleet:cycle(nil, -1, cards))
                assert.equals("a", fleet:cycle("gone", 1, cards))
                assert.equals("c", fleet:cycle("gone", -1, cards))
            end
        )

        it("skips vehicles with a worker while another is free", function()
            cards[2].workerActive = true
            assert.equals("c", fleet:cycle("a", 1, cards))
            assert.equals("a", fleet:cycle("c", -1, cards))
        end)

        it("skips workers when starting from an unknown vehicle", function()
            cards[1].workerActive = true
            assert.equals("b", fleet:cycle(nil, 1, cards))
            cards[3].workerActive = true
            assert.equals("b", fleet:cycle("gone", -1, cards))
        end)

        it("does not count the current vehicle as the free one", function()
            cards[2].workerActive = true
            cards[3].workerActive = true
            assert.equals("b", fleet:cycle("a", 1, cards))
            assert.equals("c", fleet:cycle("a", -1, cards))
        end)

        it("steps through everything when every vehicle has a worker", function()
            for index = 1, 3 do
                cards[index].workerActive = true
            end
            assert.equals("b", fleet:cycle("a", 1, cards))
            assert.equals("a", fleet:cycle("b", -1, cards))
            assert.equals("a", fleet:cycle(nil, 1, cards))
        end)

        it("returns nil when there is nowhere else to go", function()
            assert.is_nil(fleet:cycle("a", 1, {}))
            assert.is_nil(fleet:cycle("a", 1, { card("a", "Alpha") }))
            assert.equals("a", fleet:cycle("gone", 1, { card("a", "Alpha") }))
        end)

        it("treats a missing direction as forward", function()
            assert.equals("b", fleet:cycle("a", nil, cards))
        end)
    end)

    describe("nextInCrew (FLT-3)", function()
        local cards, crew

        before_each(function()
            crew = fleet:createCrew(1)
            fleet:addToCrew(crew, "t1")
            fleet:addToCrew(crew, "t2")
            fleet:addToCrew(crew, "t3")
            cards =
                { card("t1", "One"), card("t2", "Two"), card("t3", "Three"), card("x", "Other") }
        end)

        it("goes to the next member and wraps", function()
            assert.equals("t2", fleet:nextInCrew("t1", cards))
            assert.equals("t3", fleet:nextInCrew("t2", cards))
            assert.equals("t1", fleet:nextInCrew("t3", cards))
        end)

        it("skips members that are not in the cards", function()
            table.remove(cards, 2)
            assert.equals("t3", fleet:nextInCrew("t1", cards))
        end)

        it("is nil when not in a crew", function()
            assert.is_nil(fleet:nextInCrew("x", cards))
            assert.is_nil(fleet:nextInCrew(nil, cards))
        end)

        it("is nil when alone in the crew or no other member is present", function()
            fleet:removeFromCrew("t2")
            fleet:removeFromCrew("t3")
            assert.is_nil(fleet:nextInCrew("t1", cards))
            fleet:addToCrew(crew, "t2")
            table.remove(cards, 2)
            assert.is_nil(fleet:nextInCrew("t1", cards))
        end)
    end)

    describe("pickerCards (FLT-4)", function()
        it("describes each vehicle in picker order", function()
            fleet:setTag("b", {
                icon = "tag_loader",
                shape = "star",
                colour = "blue",
                nickFirst = 2,
                nickSecond = 7,
            })
            fleet:setFavourite("b", true)
            local crew = fleet:createCrew(3)
            fleet:addToCrew(crew, "a")
            local cards = {
                card(
                    "a",
                    "Alpha Beta Gamma",
                    { workerActive = true, fuelPct = 40, fills = { { id = "wheat", pct = 50 } } }
                ),
                card("b", "Bravo", { isCurrent = true, fuelPct = 90 }),
                card("c", "Charlie"),
            }
            local picker = fleet:pickerCards(cards)
            assert.same({ "b", "a", "c" }, ids(picker))
            assert.same({
                id = "b",
                name = "Little Loader",
                icon = "tag_loader",
                shape = "star",
                colour = "blue",
                favourite = true,
                crewNameId = nil,
                workerActive = nil,
                isCurrent = true,
                fuelPct = 90,
                fills = nil,
            }, picker[1])
            assert.equals("crew.name.3", picker[2].crewNameId)
            assert.equals("Alpha Beta", picker[2].name)
            assert.is_true(picker[2].workerActive)
            assert.equals(40, picker[2].fuelPct)
            assert.equals(50, picker[2].fills[1].pct)
        end)

        it("defaults the icon and leaves shape and colour empty when untagged", function()
            local picker = fleet:pickerCards({ card("a", "Alpha") })
            assert.equals("tag_tractor", picker[1].icon)
            assert.is_nil(picker[1].shape)
            assert.is_nil(picker[1].colour)
            assert.is_false(picker[1].favourite)
            assert.is_nil(picker[1].crewNameId)
        end)

        it("shows a favourite and its crew mates together after the favourites", function()
            local crew = fleet:createCrew(1)
            fleet:addToCrew(crew, "h")
            fleet:addToCrew(crew, "t")
            fleet:setFavourite("z", true)
            local cards =
                { card("a", "Aaa"), card("t", "Trailer"), card("h", "Harvester"), card("z", "Zzz") }
            assert.same({ "z", "h", "t", "a" }, ids(fleet:pickerCards(cards)))
        end)
    end)

    describe("serialize and restore (FLT-6)", function()
        local function build()
            fleet:setTag("v2", {
                icon = "tag_star",
                shape = "diamond",
                colour = "purple",
                nickFirst = 4,
                nickSecond = 14,
            })
            fleet:setTag("v1", { icon = "tag_car" })
            fleet:setFavourite("v2", true)
            fleet:setFavourite("v1", true)
            local a = fleet:createCrew(2)
            local b = fleet:createCrew(6)
            fleet:addToCrew(a, "v3")
            fleet:addToCrew(a, "v2")
            fleet:addToCrew(b, "v4")
        end

        it("round-trips tags, favourites and crews", function()
            build()
            local saved = fleet:serialize()
            local again = Taca.FleetModel.new()
            again:restore(saved)
            assert.same(saved, again:serialize())
            assert.same(fleet:tag("v2"), again:tag("v2"))
            assert.is_true(again:isFavourite("v1"))
            assert.same({ "v3", "v2" }, again:crewOf("v2").members)
            assert.equals(6, again:crewOf("v4").nameIndex)
        end)

        it(
            "keeps the tag after a save and reload, as the nickname the player chose (M4)",
            function()
                fleet:setTag("uid-1", {
                    icon = "tag_tractor",
                    shape = "square",
                    colour = "green",
                    nickFirst = 6,
                    nickSecond = 1,
                })
                local reloaded = Taca.FleetModel.new()
                reloaded:restore(fleet:serialize())
                assert.equals("Old Tractor", reloaded:displayName(card("uid-1", "Fendt 942 Vario")))
                assert.equals("square", reloaded:tag("uid-1").shape)
            end
        )

        it("writes only plain data in a fixed order", function()
            build()
            local saved = fleet:serialize()
            assert.same({ "v1", "v2" }, { saved.tags[1].id, saved.tags[2].id })
            assert.same({ "v1", "v2" }, saved.favourites)
            assert.equals(1, saved.crews[1].id)
            local function plain(value)
                local kind = type(value)
                if kind == "table" then
                    for key, inner in pairs(value) do
                        assert.is_true(type(key) == "string" or type(key) == "number")
                        plain(inner)
                    end
                else
                    assert.is_true(kind == "string" or kind == "number" or kind == "boolean")
                end
            end
            plain(saved)
        end)

        it("does not share tables with the live model", function()
            build()
            local saved = fleet:serialize()
            saved.crews[1].members[1] = "changed"
            saved.tags[1].icon = "changed"
            assert.same({ "v3", "v2" }, fleet:crewOf("v3").members)
            assert.equals("tag_car", fleet:tag("v1").icon)
        end)

        it("continues crew ids after the highest restored one", function()
            build()
            local again = Taca.FleetModel.new()
            again:restore(fleet:serialize())
            assert.equals(3, again:createCrew(1))
        end)

        it("keeps unknown vehicle ids", function()
            fleet:setTag("not-in-game", { icon = "tag_car" })
            fleet:setFavourite("also-gone", true)
            local again = Taca.FleetModel.new()
            again:restore(fleet:serialize())
            assert.equals("tag_car", again:tag("not-in-game").icon)
            assert.is_true(again:isFavourite("also-gone"))
        end)

        it("replaces earlier state", function()
            build()
            fleet:restore({})
            assert.same({ tags = {}, favourites = {}, crews = {} }, fleet:serialize())
            assert.equals(1, fleet:createCrew(1))
        end)

        it("restores from nothing or the wrong type without throwing", function()
            for _, junk in ipairs({ "text", 5, true }) do
                fleet:restore(junk)
                assert.same({ tags = {}, favourites = {}, crews = {} }, fleet:serialize())
            end
            fleet:restore(nil)
            assert.same({ tags = {}, favourites = {}, crews = {} }, fleet:serialize())
            assert.equals(0, #logLines)
        end)

        it("ignores sections of the wrong type", function()
            fleet:restore({ tags = "x", favourites = 4, crews = true })
            assert.same({ tags = {}, favourites = {}, crews = {} }, fleet:serialize())
        end)

        it("drops invalid entries and warns once", function()
            fleet:restore({
                tags = {
                    { id = "ok", icon = "tag_car" },
                    { id = "bad-shape", shape = "hexagon" },
                    { id = "bad-colour", colour = "teal" },
                    { id = "lonely-first", nickFirst = 3 },
                    { id = "empty" },
                    { icon = "tag_car" },
                    "junk",
                    42,
                },
                favourites = { "fav", 7, "", false },
                crews = {
                    { id = 1, nameIndex = 1, members = { "a", "b", 5, "" } },
                    { id = 1, nameIndex = 2, members = { "c" } },
                    { id = 2, nameIndex = 9, members = {} },
                    { id = 0, nameIndex = 1, members = {} },
                    { id = 3, nameIndex = 2, members = { "a", "d" } },
                    { id = 4, nameIndex = 3, members = "nope" },
                    "junk",
                },
            })
            local saved = fleet:serialize()
            assert.equals(1, #saved.tags)
            assert.equals("ok", saved.tags[1].id)
            assert.same({ "fav" }, saved.favourites)
            assert.equals(3, #saved.crews)
            assert.same({ "a", "b" }, saved.crews[1].members)
            assert.same({ "d" }, saved.crews[2].members)
            assert.same({}, saved.crews[3].members)
            assert.equals(1, #logLines)
            assert.is_truthy(logLines[1]:find("%[Taca%] WARN FleetModel"))
        end)

        it("does not warn when everything is valid", function()
            build()
            fleet:restore(fleet:serialize())
            assert.equals(0, #logLines)
        end)
    end)
end)

describe("FleetModel and Theme agree on badges", function()
    before_each(function()
        Load.core()
    end)

    it("uses exactly the theme's badge shapes and contrast-checked colours (FLT-1, D12)", function()
        assert.same(Taca.Theme.BADGE_SHAPES, Taca.FleetModel.SHAPES)
        for _, name in ipairs(Taca.FleetModel.COLOURS) do
            assert.is_table(Taca.Theme.BADGE_COLOURS[name], name)
        end
        assert.equals(#Taca.Util.sortedKeys(Taca.Theme.BADGE_COLOURS), #Taca.FleetModel.COLOURS)
    end)
end)
