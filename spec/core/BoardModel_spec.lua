local Load = require("spec.support.load")

describe("BoardModel", function()
    local Board

    local function item(index, urgency)
        return {
            key = "fuel:v" .. index,
            kind = "fuel",
            urgency = urgency or 40,
            icon = "attn_fuel",
            stringId = "attn.fuel",
            args = { vehicle = "Tractor" },
            action = { command = "fleet.enter", args = { id = "v" .. index } },
            sinceMs = index,
        }
    end

    local function items(count)
        local out = {}
        for index = 1, count do
            out[index] = item(index)
        end
        return out
    end

    local function job(index)
        return {
            jobId = index,
            vehicleId = "v" .. index,
            vehicleName = "Fendt 942 Vario",
            kind = "fieldwork",
            fieldName = "7",
            sinceMs = index,
            icon = "job_field",
            stringId = "job.fieldwork.field",
            args = { vehicle = "Fendt 942", field = "7" },
        }
    end

    local function advice(fieldId, action, overrides)
        local out = {
            fieldId = fieldId,
            action = action,
            urgency = 45,
            icon = "field_" .. action,
            stringId = "field." .. action,
            args = { field = tostring(fieldId), crop = nil },
        }
        for key, value in pairs(overrides or {}) do
            out[key] = value
        end
        return out
    end

    local function vehicle(overrides)
        local base = {
            id = "v1",
            name = "Fendt 942 Vario",
            workerActive = false,
            isCurrent = false,
            fills = {},
            tools = {},
            kind = "tractor",
        }
        for key, value in pairs(overrides or {}) do
            base[key] = value
        end
        return base
    end

    local function column(board, id)
        for _, col in ipairs(board.columns) do
            if col.id == id then
                return col
            end
        end
        return nil
    end

    local function keys(col)
        local out = {}
        for index, card in ipairs(col.cards) do
            out[index] = card.key
        end
        return out
    end

    before_each(function()
        Load.core()
        Board = Taca.BoardModel
    end)

    describe("columns", function()
        it("always has the three columns in order, even with no input", function()
            local board = Board.build({})
            assert.equals(3, #board.columns)
            assert.same(
                { "attention", "jobs", "next" },
                { board.columns[1].id, board.columns[2].id, board.columns[3].id }
            )
            assert.equals("board.attention", board.columns[1].titleId)
            assert.equals("board.attention.empty", board.columns[1].emptyId)
            assert.equals("board.jobs", board.columns[2].titleId)
            assert.equals("board.jobs.empty", board.columns[2].emptyId)
            assert.equals("board.next", board.columns[3].titleId)
            assert.equals("board.next.empty", board.columns[3].emptyId)
            for _, col in ipairs(board.columns) do
                assert.same({}, col.cards)
                assert.equals(1, col.page)
                assert.equals(1, col.pageCount)
                assert.is_false(col.hasMore)
            end
        end)
    end)

    describe("limit of five cards (BRD-5)", function()
        local cases = { { 0, 0, 1 }, { 5, 5, 1 }, { 6, 5, 2 }, { 23, 5, 5 } }
        for _, case in ipairs(cases) do
            local inputCount, shown, pages = case[1], case[2], case[3]
            it(
                "shows at most five cards in every column for " .. inputCount .. " inputs",
                function()
                    local jobsList, adviceList = {}, {}
                    for index = 1, inputCount do
                        jobsList[index] = job(index)
                        adviceList[index] = advice(index, "harvest")
                    end
                    local board = Board.build({
                        attention = items(inputCount),
                        jobs = jobsList,
                        advice = adviceList,
                        vehicles = {},
                    })
                    for _, col in ipairs(board.columns) do
                        assert.equals(shown, #col.cards, col.id)
                        assert.equals(pages, col.pageCount, col.id)
                        assert.equals(pages > 1, col.hasMore, col.id)
                        assert.is_true(#col.cards <= Board.PAGE_SIZE)
                    end
                end
            )
        end

        it("pages through 23 cards five at a time, the last page holding three", function()
            local last = Board.build({ attention = items(23), pages = { attention = 5 } })
            local col = column(last, "attention")
            assert.equals(3, #col.cards)
            assert.same({ "fuel:v21", "fuel:v22", "fuel:v23" }, keys(col))
            local second = column(
                Board.build({ attention = items(23), pages = { attention = 2 } }),
                "attention"
            )
            assert.same({ "fuel:v6", "fuel:v7", "fuel:v8", "fuel:v9", "fuel:v10" }, keys(second))
        end)

        describe("a smaller page for a larger UI scale", function()
            local function pageSizeBoard(pageSize, total, page)
                return Board.build({
                    attention = items(total),
                    pageSize = pageSize,
                    pages = { attention = page },
                })
            end

            it("shows that many cards and pages by it", function()
                local first = column(pageSizeBoard(2, 7, 1), "attention")
                assert.same({ "fuel:v1", "fuel:v2" }, keys(first))
                assert.equals(4, first.pageCount)
                assert.is_true(first.hasMore)
                local last = column(pageSizeBoard(2, 7, 4), "attention")
                assert.same({ "fuel:v7" }, keys(last))
            end)

            it("reaches every card exactly once by paging", function()
                for _, pageSize in ipairs({ 1, 2, 3, 4, 5 }) do
                    local seen = {}
                    local board = pageSizeBoard(pageSize, 23, 1)
                    local pageCount = column(board, "attention").pageCount
                    for page = 1, pageCount do
                        local col = column(pageSizeBoard(pageSize, 23, page), "attention")
                        assert.is_true(#col.cards <= pageSize)
                        for _, key in ipairs(keys(col)) do
                            seen[#seen + 1] = key
                        end
                    end
                    assert.equals(23, #seen)
                    assert.equals("fuel:v23", seen[23])
                end
            end)

            it("never shows more than five, and ignores a size that is not a number", function()
                assert.equals(5, #column(pageSizeBoard(9, 23, 1), "attention").cards)
                assert.equals(5, #column(pageSizeBoard("big", 23, 1), "attention").cards)
                assert.equals(1, #column(pageSizeBoard(0, 23, 1), "attention").cards)
                assert.equals(2, #column(pageSizeBoard(2.9, 23, 1), "attention").cards)
            end)

            it("defaults to five", function()
                assert.equals(5, #column(pageSizeBoard(nil, 23, 1), "attention").cards)
            end)
        end)

        it("pages each column on its own", function()
            local jobsList = {}
            for index = 1, 12 do
                jobsList[index] = job(index)
            end
            local board = Board.build({
                attention = items(7),
                jobs = jobsList,
                pages = { attention = 1, jobs = 3, next = 1 },
            })
            assert.equals(1, column(board, "attention").page)
            assert.equals(3, column(board, "jobs").page)
            assert.same({ "job:11", "job:12" }, keys(column(board, "jobs")))
        end)

        it("clamps a page that is out of range, or not a usable number", function()
            local function pageFor(requested)
                local board =
                    Board.build({ attention = items(12), pages = { attention = requested } })
                return column(board, "attention").page
            end
            assert.equals(1, pageFor(0))
            assert.equals(1, pageFor(-4))
            assert.equals(3, pageFor(4))
            assert.equals(3, pageFor(99))
            assert.equals(2, pageFor(2.9))
            assert.equals(1, pageFor("two"))
            assert.equals(1, pageFor(nil))
        end)

        it("clamps the page of an empty column to 1", function()
            local board = Board.build({ pages = { attention = 7 } })
            assert.equals(1, column(board, "attention").page)
        end)
    end)

    describe("nextPage", function()
        it("moves to the next page and wraps to the first after the last", function()
            local board = Board.build({ attention = items(12) })
            assert.equals(2, Board.nextPage(board, "attention"))
            board = Board.build({ attention = items(12), pages = { attention = 2 } })
            assert.equals(3, Board.nextPage(board, "attention"))
            board = Board.build({ attention = items(12), pages = { attention = 3 } })
            assert.equals(1, Board.nextPage(board, "attention"))
        end)

        it("stays on page 1 when there is only one page", function()
            local board = Board.build({ attention = items(3) })
            assert.equals(1, Board.nextPage(board, "attention"))
            assert.equals(1, Board.nextPage(board, "jobs"))
        end)

        it("does not change the board, and gives nil for an unknown column", function()
            local board = Board.build({ attention = items(12) })
            assert.equals(2, Board.nextPage(board, "attention"))
            assert.equals(1, column(board, "attention").page)
            assert.is_nil(Board.nextPage(board, "nope"))
        end)
    end)

    describe("needs attention", function()
        it("builds a card from an item with a go-there button", function()
            local board = Board.build({ attention = { item(1, 40) } })
            local card = column(board, "attention").cards[1]
            assert.same({
                key = "fuel:v1",
                icon = "attn_fuel",
                stringId = "attn.fuel",
                args = { vehicle = "Tractor" },
                urgent = false,
                primary = { stringId = "board.goto", command = "fleet.enter", args = { id = "v1" } },
            }, card)
        end)

        it("marks a card urgent from urgency 70 up", function()
            local board = Board.build({ attention = { item(1, 69), item(2, 70), item(3, 100) } })
            local cards = column(board, "attention").cards
            assert.is_false(cards[1].urgent)
            assert.is_true(cards[2].urgent)
            assert.is_true(cards[3].urgent)
        end)

        it("gives an animal item a hide button instead", function()
            local animal = {
                key = "food:b1",
                kind = "food",
                urgency = 60,
                icon = "attn_food",
                stringId = "attn.food",
                args = { animals = "Cow barn" },
                action = { command = "board.dismiss", args = { key = "food:b1" } },
                sinceMs = 0,
            }
            local card = column(Board.build({ attention = { animal } }), "attention").cards[1]
            assert.same({
                stringId = "cmd.board.dismiss",
                command = "board.dismiss",
                args = { key = "food:b1" },
            }, card.primary)
            assert.is_nil(card.secondary)
        end)

        it("keeps the order it was given, even against urgency (D11)", function()
            local board = Board.build({ attention = { item(1, 40), item(2, 100), item(3, 70) } })
            assert.same({ "fuel:v1", "fuel:v2", "fuel:v3" }, keys(column(board, "attention")))
        end)

        it("copies, so changing the board does not change the item", function()
            local source = item(1)
            local card = column(Board.build({ attention = { source } }), "attention").cards[1]
            card.args.vehicle = "Changed"
            card.primary.args.id = "x"
            assert.equals("Tractor", source.args.vehicle)
            assert.equals("v1", source.action.args.id)
        end)

        it("works with the real attention model", function()
            local model = Taca.AttentionModel.new()
            model:workerStopped({
                jobId = 1,
                vehicleId = "v1",
                vehicleName = "Fendt 942 Vario",
                reasonClass = "out_of_fill",
            }, 0)
            model:observeAnimals({ { id = "b", name = "Cow barn", foodPct = 1 } }, 0)
            local board = Board.build({ attention = model:items() })
            local cards = column(board, "attention").cards
            assert.equals("attn.worker.out_of_fill", cards[1].stringId)
            assert.is_true(cards[1].urgent)
            assert.equals("board.goto", cards[1].primary.stringId)
            assert.equals("cmd.board.dismiss", cards[2].primary.stringId)
        end)
    end)

    describe("working now", function()
        it("builds a card with go-there and stop buttons", function()
            local board = Board.build({ jobs = { job(7) } })
            assert.same({
                key = "job:7",
                icon = "job_field",
                stringId = "job.fieldwork.field",
                args = { vehicle = "Fendt 942", field = "7" },
                urgent = false,
                primary = { stringId = "board.goto", command = "fleet.enter", args = { id = "v7" } },
                secondary = {
                    stringId = "cmd.worker.stop",
                    command = "worker.stop",
                    args = { jobId = 7 },
                },
            }, column(board, "jobs").cards[1])
        end)

        it("keeps the order it was given", function()
            local board = Board.build({ jobs = { job(3), job(1), job(2) } })
            assert.same({ "job:3", "job:1", "job:2" }, keys(column(board, "jobs")))
        end)

        it("works with the real jobs model", function()
            local model = Taca.JobsModel.new()
            model:started(
                { jobId = 5, vehicleId = "a", vehicleName = "Claas Lexion", kind = "goto" },
                0
            )
            local card = column(Board.build({ jobs = model:list() }), "jobs").cards[1]
            assert.equals("job.goto", card.stringId)
            assert.equals("worker.stop", card.secondary.command)
        end)
    end)

    describe("next up", function()
        -- Built for a game that can show a field on the map, unless a spec says otherwise.
        local function nextCards(adviceList, vehicles, favourites, canShowField)
            local board = Board.build({
                advice = adviceList,
                vehicles = vehicles or {},
                favourites = favourites,
                canShowField = canShowField ~= false,
            })
            return column(board, "next").cards
        end

        it("has no button when no vehicle is suitable and the field cannot be shown", function()
            local cards = nextCards(
                { advice(4, "sow") },
                { vehicle({ tools = { "plough" } }) },
                nil,
                false
            )
            assert.same({
                key = "field:4",
                icon = "field_sow",
                stringId = "field.sow",
                args = { field = "4" },
                urgent = false,
            }, cards[1])
        end)

        it("leaves out fields that only need to wait", function()
            local cards = nextCards({
                advice(1, "wait", { urgency = 0, stringId = "field.growing" }),
                advice(2, "harvest"),
                advice(3, "wait", { urgency = 0 }),
            })
            assert.same({ "field:2" }, { cards[1].key })
            assert.equals(1, #cards)
        end)

        it("offers to show the field when no vehicle is suitable", function()
            local cards = nextCards({ advice(4, "sow") }, { vehicle({ tools = { "plough" } }) })
            assert.same({
                key = "field:4",
                icon = "field_sow",
                stringId = "field.sow",
                args = { field = "4" },
                urgent = false,
                primary = {
                    stringId = "cmd.field.show",
                    command = "field.show",
                    args = { fieldId = 4 },
                },
            }, cards[1])
        end)

        it("offers to go to a parked vehicle with the right tool, naming it", function()
            local cards = nextCards(
                { advice(4, "sow") },
                { vehicle({ id = "t1", name = "Fendt 942 Vario", tools = { "seeder" } }) }
            )
            assert.same({
                stringId = "board.goto",
                command = "fleet.enter",
                args = { id = "t1" },
            }, cards[1].primary)
            assert.equals("Fendt 942", cards[1].args.vehicle)
            assert.equals("4", cards[1].args.field)
        end)

        it("never picks a vehicle that already has a worker", function()
            local cards = nextCards(
                { advice(4, "sow") },
                { vehicle({ id = "t1", tools = { "seeder" }, workerActive = true }) }
            )
            assert.equals("field.show", cards[1].primary.command)
            assert.is_nil(cards[1].args.vehicle)
        end)

        it("picks a vehicle by the tool each step needs", function()
            local vehicles = {
                vehicle({ id = "a", name = "A", tools = { "header" } }),
                vehicle({ id = "b", name = "B", tools = { "plough" } }),
                vehicle({ id = "c", name = "C", tools = { "cultivator" } }),
                vehicle({ id = "d", name = "D", tools = { "spreader" } }),
                vehicle({ id = "e", name = "E", tools = { "seeder" } }),
                vehicle({ id = "f", name = "F", tools = { "sprayer" } }),
            }
            local expected = {
                harvest = "a",
                plough = "b",
                cultivate = "c",
                lime = "d",
                sow = "e",
                fertilise = "d",
                weed = "f",
            }
            for action, id in pairs(expected) do
                local cards = nextCards({ advice(1, action) }, vehicles)
                assert.equals(id, cards[1].primary.args.id, action)
            end
        end)

        it("accepts a harvester for a harvest, even with no header listed", function()
            local cards = nextCards(
                { advice(1, "harvest"), advice(2, "sow") },
                { vehicle({ id = "h", kind = "harvester", tools = {} }) }
            )
            assert.equals("h", cards[1].primary.args.id)
            assert.equals("field.show", cards[2].primary.command)
        end)

        it("matches any one of several tools, and any tool on a vehicle with many", function()
            local cards = nextCards(
                { advice(1, "fertilise") },
                { vehicle({ id = "s", tools = { "seeder", "sprayer" } }) }
            )
            assert.equals("s", cards[1].primary.args.id)
        end)

        it("prefers a favourite, then name, then id", function()
            local vehicles = {
                vehicle({ id = "3", name = "Zetor", tools = { "seeder" } }),
                vehicle({ id = "2", name = "Fendt", tools = { "seeder" } }),
                vehicle({ id = "1", name = "Fendt", tools = { "seeder" } }),
                vehicle({ id = "4", name = "Claas", tools = { "seeder" } }),
            }
            local function pick(favourites)
                return nextCards({ advice(1, "sow") }, vehicles, favourites)[1].primary.args.id
            end
            assert.equals("4", pick(nil))
            assert.equals("3", pick({ ["3"] = true }))
            assert.equals("1", pick({ ["1"] = true, ["2"] = true }))
            local sameName = { vehicles[2], vehicles[3] }
            local cards = nextCards({ advice(1, "sow") }, sameName)
            assert.equals("1", cards[1].primary.args.id)
        end)

        it("picks the same vehicle whatever order the vehicles arrive in", function()
            local list = {
                vehicle({ id = "b", name = "Same", tools = { "seeder" } }),
                vehicle({ id = "a", name = "Same", tools = { "seeder" } }),
                vehicle({ id = "c", name = "Same", tools = { "seeder" } }),
            }
            local reversed = { list[3], list[2], list[1] }
            assert.equals("a", nextCards({ advice(1, "sow") }, list)[1].primary.args.id)
            assert.equals("a", nextCards({ advice(1, "sow") }, reversed)[1].primary.args.id)
        end)

        it("ignores a favourite that is not suitable", function()
            local vehicles = {
                vehicle({ id = "fav", name = "Zed", tools = { "plough" } }),
                vehicle({ id = "ok", name = "Abe", tools = { "seeder" } }),
            }
            local cards = nextCards({ advice(1, "sow") }, vehicles, { fav = true })
            assert.equals("ok", cards[1].primary.args.id)
        end)

        it("copes with a vehicle that has no tools list", function()
            local cards = nextCards({ advice(1, "sow") }, { vehicle({ tools = false }) })
            assert.equals("field.show", cards[1].primary.command)
        end)

        it("copes with an action nobody has a tool for", function()
            local cards = nextCards({ advice(1, "dance") }, { vehicle({ tools = { "seeder" } }) })
            assert.equals("field.show", cards[1].primary.command)
        end)

        it("keeps the order of the advice and pages after waits are removed", function()
            local list = {}
            for index = 1, 12 do
                list[index] = advice(index, index % 3 == 0 and "wait" or "harvest")
            end
            local board = Board.build({ advice = list, pages = { next = 2 } })
            local col = column(board, "next")
            assert.equals(2, col.pageCount)
            assert.same({ "field:8", "field:10", "field:11" }, keys(col))
        end)

        it("works with the real advice and sort", function()
            local snapshots = {
                { id = 1, name = "1", stage = "growing", ground = "other", canFertilise = false },
                { id = 2, name = "2", stage = "ready", crop = "Wheat", ground = "other" },
                { id = 3, name = "3", stage = "harvested", ground = "cultivated" },
            }
            local list = {}
            for index, snapshot in ipairs(snapshots) do
                list[index] = Taca.FieldAdvice.suggest(snapshot, { lime = true })
            end
            local cards = nextCards(Taca.FieldAdvice.sort(list), {})
            assert.same({ "field:2", "field:3" }, { cards[1].key, cards[2].key })
        end)
    end)

    describe("strings", function()
        local function belongsToBoard(id)
            return id:find("^board%.")
                or id:find("^attn%.")
                or id:find("^notice%.")
                or id:find("^job%.")
                or id:find("^field%.")
                or id == "cmd.board.dismiss"
        end

        it("gives every board string a label and a speak variant", function()
            local seen = 0
            for id, entry in pairs(Taca.Strings.TABLES.en) do
                if belongsToBoard(id) then
                    seen = seen + 1
                    assert.is_string(entry.label, id)
                    assert.is_string(entry.speak, id)
                    assert.is_true(#entry.label > 0, id)
                    assert.is_true(#entry.speak > 0, id)
                end
            end
            assert.is_true(seen > 40)
        end)

        it("keeps every label within six words with a two-word name filled in", function()
            local args =
                { vehicle = "Fendt 942", field = "12", animals = "Cow barn", crop = "Wheat" }
            for id, entry in pairs(Taca.Strings.TABLES.en) do
                if belongsToBoard(id) then
                    local words = Taca.Util.wordCount(Taca.Strings.label(id, args))
                    assert.is_true(words <= 6, id .. " has " .. words .. " words")
                end
            end
        end)

        it("has no unfilled placeholders left after the models' arguments are filled", function()
            local args =
                { vehicle = "Fendt 942", field = "12", animals = "Cow barn", done = 3, total = 9 }
            for id, entry in pairs(Taca.Strings.TABLES.en) do
                if belongsToBoard(id) then
                    assert.is_nil(Taca.Strings.label(id, args):find("{", 1, true), id)
                    assert.is_nil(Taca.Strings.speak(id, args):find("{", 1, true), id)
                end
            end
        end)

        it("only uses placeholders the models actually supply", function()
            for id, entry in pairs(Taca.Strings.TABLES.en) do
                if belongsToBoard(id) then
                    for _, text in ipairs({ entry.label, entry.speak }) do
                        for name in text:gmatch("{(%w+)}") do
                            local known = name == "vehicle" or name == "field" or name == "animals"
                            -- The scan progress line is filled by the board view itself.
                            local progress = id == "board.scanning"
                                and (name == "done" or name == "total")
                            assert.is_true(known or progress, id .. " uses {" .. name .. "}")
                        end
                    end
                end
            end
        end)

        it("has every string id the board and its action buttons use", function()
            local ids = {
                "board.attention",
                "board.attention.empty",
                "board.jobs",
                "board.jobs.empty",
                "board.next",
                "board.next.empty",
                "board.goto",
                "cmd.board.dismiss",
                "cmd.worker.stop",
                "cmd.field.show",
            }
            for _, id in ipairs(ids) do
                assert.is_true(Taca.Strings.has(id), id)
            end
            local board = Board.build({
                attention = items(2),
                jobs = { job(1) },
                advice = { advice(1, "sow") },
                canShowField = true,
            })
            for _, col in ipairs(board.columns) do
                assert.is_true(Taca.Strings.has(col.titleId), col.titleId)
                assert.is_true(Taca.Strings.has(col.emptyId), col.emptyId)
                for _, card in ipairs(col.cards) do
                    assert.is_true(Taca.Strings.has(card.stringId), card.stringId)
                    assert.is_true(Taca.Strings.has(card.primary.stringId), card.primary.stringId)
                    if card.secondary then
                        assert.is_true(Taca.Strings.has(card.secondary.stringId))
                    end
                end
            end
        end)

        it("fills a worker card with the vehicle name and the reason", function()
            local label = Taca.Strings.label("attn.worker.out_of_fill", { vehicle = "Fendt 942" })
            assert.equals("Fendt 942: needs refill", label)
            assert.equals(
                "Field 7: harvest",
                Taca.Strings.label("field.harvest", { field = "7", crop = "Wheat" })
            )
        end)
    end)

    describe("counts (SPK-1)", function()
        it("counts every card of each column, over all pages", function()
            local advice = {
                { fieldId = 1, action = "harvest" },
                { fieldId = 2, action = "wait" },
                { fieldId = 3, action = "plough" },
            }
            assert.same(
                { attention = 7, working = 1, next = 2 },
                Taca.BoardModel.counts({ attention = items(7), jobs = { job(1) }, advice = advice })
            )
        end)

        it("is three zeros for an empty farm", function()
            assert.same({ attention = 0, working = 0, next = 0 }, Taca.BoardModel.counts({}))
        end)
    end)
end)
