local Load = require("spec.support.load")

describe("AttentionModel", function()
    local model, logLines
    -- pairs() skips nil values, so a card field is set to nil by passing this marker
    local NIL = {}

    local function vehicle(overrides)
        local card = {
            id = "v1",
            name = "Fendt 942 Vario",
            workerActive = false,
            isCurrent = false,
            fuelPct = 80,
            damagePct = 0,
            fills = {},
            tools = {},
            kind = "tractor",
        }
        for key, value in pairs(overrides or {}) do
            if value == NIL then
                card[key] = nil
            else
                card[key] = value
            end
        end
        return card
    end

    local function keys(items)
        local out = {}
        for index, item in ipairs(items) do
            out[index] = item.key
        end
        return out
    end

    local function find(key)
        for _, item in ipairs(model:items()) do
            if item.key == key then
                return item
            end
        end
        return nil
    end

    before_each(function()
        Load.core()
        logLines = Load.captureLog("debug")
        model = Taca.AttentionModel.new()
    end)

    describe("worker stops (M3)", function()
        it("names the vehicle and the reason when a seeder runs empty", function()
            model:workerStopped({
                jobId = 7,
                vehicleId = "v1",
                vehicleName = "Fendt 942 Vario",
                reasonClass = "out_of_fill",
            }, 1000)
            local items = model:items()
            assert.equals(1, #items)
            assert.same({
                key = "worker:v1",
                kind = "worker",
                urgency = 100,
                icon = "attn_worker",
                stringId = "attn.worker.out_of_fill",
                args = { vehicle = "Fendt 942" },
                action = { command = "fleet.enter", args = { id = "v1" } },
                sinceMs = 1000,
            }, items[1])
        end)

        it(
            "makes an item for every error class and treats an unrecognised one as unknown",
            function()
                local classes = {
                    "out_of_fill",
                    "out_of_fuel",
                    "tank_full",
                    "blocked",
                    "out_of_money",
                    "field_not_ready",
                    "vehicle_broken",
                    "unknown",
                }
                for index, class in ipairs(classes) do
                    model:workerStopped({
                        jobId = index,
                        vehicleId = "v" .. index,
                        vehicleName = "Tractor",
                        reasonClass = class,
                    }, 0)
                end
                model:workerStopped({
                    jobId = 9,
                    vehicleId = "v9",
                    vehicleName = "Tractor",
                    reasonClass = "gremlins",
                }, 0)
                assert.equals(9, model:count())
                for index, class in ipairs(classes) do
                    assert.equals("attn.worker." .. class, find("worker:v" .. index).stringId)
                end
                assert.equals("attn.worker.unknown", find("worker:v9").stringId)
            end
        )

        it("shows a finished job as a quiet notice, never as an item", function()
            local notices, news = {}, {}
            model:onNotice(function(notice)
                notices[#notices + 1] = notice
            end)
            model:onNew(function(item)
                news[#news + 1] = item
            end)
            model:workerStopped({
                jobId = 7,
                vehicleId = "v1",
                vehicleName = "Fendt 942 Vario",
                reasonClass = "finished",
            }, 1000)
            assert.equals(0, model:count())
            assert.equals(0, #news)
            assert.same({
                {
                    key = "notice:v1",
                    icon = "attn_done",
                    stringId = "notice.worker.finished",
                    args = { vehicle = "Fendt 942" },
                },
            }, notices)
        end)

        it("treats a stop by the player as a quiet notice with its own text", function()
            local notices = {}
            model:onNotice(function(notice)
                notices[#notices + 1] = notice
            end)
            model:workerStopped({
                jobId = 7,
                vehicleId = "v1",
                vehicleName = "Fendt",
                reasonClass = "stopped_by_user",
            }, 0)
            assert.equals(0, model:count())
            assert.equals("notice.worker.stopped", notices[1].stringId)
        end)

        it("drops an earlier error for that vehicle when its job later finishes", function()
            model:workerStopped(
                { jobId = 7, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "blocked" },
                0
            )
            model:workerStopped(
                { jobId = 8, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "finished" },
                5
            )
            assert.equals(0, model:count())
        end)

        it("clears the item when the worker starts again", function()
            model:workerStopped(
                { jobId = 7, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "blocked" },
                0
            )
            model:workerStopped(
                { jobId = 8, vehicleId = "v2", vehicleName = "Claas", reasonClass = "blocked" },
                0
            )
            model:workerStarted({ jobId = 9, vehicleId = "v1" }, 10)
            assert.same({ "worker:v2" }, keys(model:items()))
        end)

        it("counts a repeated report of the same stop once", function()
            local news = {}
            model:onNew(function(item)
                news[#news + 1] = item
            end)
            local event =
                { jobId = 7, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "blocked" }
            model:workerStopped(event, 100)
            model:workerStopped(event, 900)
            assert.equals(1, #news)
            assert.equals(100, model:items()[1].sinceMs)
        end)

        it("raises a fresh item when the same vehicle stops for a different reason", function()
            local news = {}
            model:onNew(function(item)
                news[#news + 1] = item.stringId
            end)
            model:workerStopped(
                { jobId = 7, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "blocked" },
                100
            )
            model:workerStopped(
                { jobId = 7, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "out_of_fuel" },
                200
            )
            assert.same({ "attn.worker.blocked", "attn.worker.out_of_fuel" }, news)
            assert.equals(1, model:count())
            assert.equals(200, model:items()[1].sinceMs)
        end)

        it("keeps the worker item when the vehicle list no longer mentions the vehicle", function()
            model:workerStopped(
                { jobId = 7, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "blocked" },
                0
            )
            model:observeVehicles({}, 10)
            assert.equals(1, model:count())
        end)

        it("shortens long vehicle names to two words so the card stays within six", function()
            model:workerStopped({
                jobId = 7,
                vehicleId = "v1",
                vehicleName = "Fendt 942 Vario Black Edition",
                reasonClass = "blocked",
            }, 0)
            assert.equals("Fendt 942", model:items()[1].args.vehicle)
        end)
    end)

    describe("vehicle levels", function()
        it("raises a fuel item at the threshold, more urgent while a worker is active", function()
            model:observeVehicles({
                vehicle({ id = "a", fuelPct = 15 }),
                vehicle({ id = "b", fuelPct = 15, workerActive = true }),
                vehicle({ id = "c", fuelPct = 16 }),
            }, 0)
            assert.equals(40, find("fuel:a").urgency)
            assert.equals(70, find("fuel:b").urgency)
            assert.is_nil(find("fuel:c"))
            assert.same({
                key = "fuel:a",
                kind = "fuel",
                urgency = 40,
                icon = "attn_fuel",
                stringId = "attn.fuel",
                args = { vehicle = "Fendt 942" },
                action = { command = "fleet.enter", args = { id = "a" } },
                sinceMs = 0,
            }, find("fuel:a"))
        end)

        it("updates urgency in place when a worker starts, without a new announcement", function()
            local news = 0
            model:onNew(function()
                news = news + 1
            end)
            model:observeVehicles({ vehicle({ fuelPct = 5 }) }, 100)
            model:observeVehicles({ vehicle({ fuelPct = 5, workerActive = true }) }, 900)
            assert.equals(1, news)
            assert.equals(70, find("fuel:v1").urgency)
            assert.equals(100, find("fuel:v1").sinceMs)
        end)

        it("raises seed, spray and fertiliser items at their own thresholds", function()
            model:observeVehicles({
                vehicle({
                    fills = {
                        { kind = "seed", pct = 10, name = "Seeds" },
                        { kind = "spray", pct = 11, name = "Herbicide" },
                        { kind = "fertiliser", pct = 0, name = "Lime" },
                    },
                }),
            }, 0)
            assert.equals("attn.fill.seed", find("fill:v1:seed").stringId)
            assert.equals("attn_fill_seed", find("fill:v1:seed").icon)
            assert.is_nil(find("fill:v1:spray"))
            assert.equals("attn.fill.fertiliser", find("fill:v1:fertiliser").stringId)
            assert.equals("fill", find("fill:v1:seed").kind)
        end)

        it("uses the emptiest tank when a vehicle has two of one kind", function()
            model:observeVehicles({
                vehicle({
                    fills = {
                        { kind = "seed", pct = 90 },
                        { kind = "seed", pct = 4 },
                    },
                }),
            }, 0)
            assert.is_not_nil(find("fill:v1:seed"))
        end)

        it("raises a full item for grain at the threshold and ignores other fills", function()
            model:observeVehicles({
                vehicle({
                    id = "h",
                    kind = "harvester",
                    fills = { { kind = "grain", pct = 90 }, { kind = "other", pct = 100 } },
                }),
                vehicle({ id = "t", fills = { { kind = "grain", pct = 89 } } }),
            }, 0)
            local item = find("full:h")
            assert.equals(80, item.urgency)
            assert.equals("attn.full", item.stringId)
            assert.equals("attn_full", item.icon)
            assert.is_nil(find("full:t"))
            assert.equals(1, model:count())
        end)

        it("raises a damage item at the threshold", function()
            model:observeVehicles({
                vehicle({ id = "a", damagePct = 80 }),
                vehicle({ id = "b", damagePct = 79 }),
            }, 0)
            assert.equals(50, find("damage:a").urgency)
            assert.equals("attn.damage", find("damage:a").stringId)
            assert.is_nil(find("damage:b"))
        end)

        it("ignores values that are nil", function()
            model:observeVehicles({
                vehicle({ fuelPct = NIL, damagePct = NIL, fills = { { kind = "seed" } } }),
            }, 0)
            assert.equals(0, model:count())
        end)

        it("keeps an item when a later reading is nil, instead of flickering", function()
            model:observeVehicles({ vehicle({ fuelPct = 5 }) }, 0)
            model:observeVehicles({ vehicle({ fuelPct = NIL }) }, 10)
            assert.is_not_nil(find("fuel:v1"))
        end)

        it("clears a fill item when the tank is no longer on the vehicle", function()
            model:observeVehicles({ vehicle({ fills = { { kind = "seed", pct = 1 } } }) }, 0)
            assert.is_not_nil(find("fill:v1:seed"))
            model:observeVehicles({ vehicle({ fills = {} }) }, 10)
            assert.equals(0, model:count())
        end)

        it("clears all threshold items of a vehicle that is gone from the list", function()
            model:observeVehicles({
                vehicle({ id = "a", fuelPct = 1, damagePct = 99 }),
                vehicle({ id = "b", fuelPct = 1 }),
            }, 0)
            assert.equals(3, model:count())
            model:observeVehicles({ vehicle({ id = "b", fuelPct = 1 }) }, 10)
            assert.same({ "fuel:b" }, keys(model:items()))
        end)

        it("uses thresholds passed to new and merged by setThresholds", function()
            local custom = Taca.AttentionModel.new({ fuelLowPct = 30 })
            custom:observeVehicles({ vehicle({ fuelPct = 30 }) }, 0)
            assert.equals(1, custom:count())

            model:setThresholds({
                fuelLowPct = 50,
                damageHighPct = 20,
                nonsense = 1,
                grainFullPct = "x",
            })
            model:observeVehicles({ vehicle({ fuelPct = 50, damagePct = 20 }) }, 0)
            assert.equals(2, model:count())
            assert.equals(90, model.thresholds.grainFullPct)
            assert.is_nil(model.thresholds.nonsense)
        end)

        it("does not change the shared defaults", function()
            Taca.AttentionModel.new({ fuelLowPct = 99 })
            assert.equals(15, Taca.AttentionModel.DEFAULT_THRESHOLDS.fuelLowPct)
        end)
    end)

    describe("hysteresis", function()
        it("does not flicker while a low level hovers around the threshold", function()
            local news = 0
            model:onNew(function()
                news = news + 1
            end)
            local readings = { 14, 15, 16, 18, 20, 15, 17, 14 }
            for index, pct in ipairs(readings) do
                model:observeVehicles({ vehicle({ fuelPct = pct }) }, index * 100)
                assert.is_not_nil(find("fuel:v1"), "reading " .. pct)
            end
            assert.equals(1, news)
        end)

        it("clears a low level only past the threshold plus the hysteresis", function()
            model:observeVehicles({ vehicle({ fuelPct = 10 }) }, 0)
            model:observeVehicles({ vehicle({ fuelPct = 20 }) }, 1)
            assert.is_not_nil(find("fuel:v1"))
            model:observeVehicles({ vehicle({ fuelPct = 21 }) }, 2)
            assert.is_nil(find("fuel:v1"))
        end)

        it("does not raise an item that was never raised inside the hysteresis band", function()
            model:observeVehicles({ vehicle({ fuelPct = 18 }) }, 0)
            assert.equals(0, model:count())
        end)

        it("raises again after a clear, as a new item", function()
            local news = 0
            model:onNew(function()
                news = news + 1
            end)
            model:observeVehicles({ vehicle({ fuelPct = 5 }) }, 0)
            model:observeVehicles({ vehicle({ fuelPct = 50 }) }, 1)
            model:observeVehicles({ vehicle({ fuelPct = 5 }) }, 2)
            assert.equals(2, news)
            assert.equals(2, find("fuel:v1").sinceMs)
        end)

        it("applies the same band to a high level (grain) the other way round", function()
            local grain = function(pct)
                return vehicle({ fills = { { kind = "grain", pct = pct } } })
            end
            model:observeVehicles({ grain(90) }, 0)
            model:observeVehicles({ grain(86) }, 1)
            assert.is_not_nil(find("full:v1"))
            model:observeVehicles({ grain(85) }, 2)
            assert.is_not_nil(find("full:v1"))
            model:observeVehicles({ grain(84) }, 3)
            assert.is_nil(find("full:v1"))
        end)

        it("honours a custom hysteresis", function()
            model:setThresholds({ hysteresisPct = 0 })
            model:observeVehicles({ vehicle({ fuelPct = 15 }) }, 0)
            model:observeVehicles({ vehicle({ fuelPct = 16 }) }, 1)
            assert.equals(0, model:count())
        end)
    end)

    describe("animals", function()
        local function barn(overrides)
            local card = { id = "b1", name = "Cow barn", count = 12, foodPct = 80, waterPct = 80 }
            for key, value in pairs(overrides or {}) do
                if value == NIL then
                    card[key] = nil
                else
                    card[key] = value
                end
            end
            return card
        end

        it("raises food and water items whose only action is to hide the card", function()
            model:observeAnimals({ barn({ foodPct = 20, waterPct = 5 }) }, 50)
            assert.same({
                key = "food:b1",
                kind = "food",
                urgency = 60,
                icon = "attn_food",
                stringId = "attn.food",
                args = { animals = "Cow barn" },
                action = { command = "board.dismiss", args = { key = "food:b1" } },
                sinceMs = 50,
            }, find("food:b1"))
            assert.equals("attn.water", find("water:b1").stringId)
            assert.same(
                { command = "board.dismiss", args = { key = "water:b1" } },
                find("water:b1").action
            )
        end)

        it("ignores nil levels and levels above the threshold", function()
            model:observeAnimals({ barn({ foodPct = 21, waterPct = NIL }) }, 0)
            assert.equals(0, model:count())
        end)

        it("uses the same hysteresis band", function()
            model:observeAnimals({ barn({ foodPct = 10 }) }, 0)
            model:observeAnimals({ barn({ foodPct = 25 }) }, 1)
            assert.is_not_nil(find("food:b1"))
            model:observeAnimals({ barn({ foodPct = 26 }) }, 2)
            assert.is_nil(find("food:b1"))
        end)

        it("clears items of a building that is gone, leaving vehicle items alone", function()
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 0)
            model:observeAnimals({ barn({ foodPct = 1 }) }, 0)
            assert.equals(2, model:count())
            model:observeAnimals({}, 5)
            assert.same({ "fuel:v1" }, keys(model:items()))
        end)

        it("does not let a vehicle observe clear animal items", function()
            model:observeAnimals({ barn({ foodPct = 1 }) }, 0)
            model:observeVehicles({}, 5)
            assert.equals(1, model:count())
        end)

        it("shortens a long building name to two words", function()
            model:observeAnimals({ barn({ name = "Big red cow barn", foodPct = 1 }) }, 0)
            assert.equals("Big red", find("food:b1").args.animals)
        end)
    end)

    describe("ordering", function()
        it("sorts by urgency, then oldest first, then key", function()
            model:observeVehicles({ vehicle({ id = "z", fuelPct = 1 }) }, 100)
            model:observeVehicles({
                vehicle({ id = "z", fuelPct = 1 }),
                vehicle({ id = "a", fuelPct = 1 }),
                vehicle({ id = "b", fuelPct = 1 }),
            }, 200)
            model:workerStopped(
                { jobId = 1, vehicleId = "w", vehicleName = "Claas", reasonClass = "blocked" },
                300
            )
            model:observeAnimals({ { id = "c", name = "Hens", foodPct = 1 } }, 150)
            assert.same({ "worker:w", "food:c", "fuel:z", "fuel:a", "fuel:b" }, keys(model:items()))
        end)

        it("breaks a full tie by key, whatever order the cards arrive in", function()
            model:observeVehicles({
                vehicle({ id = "b", fuelPct = 1 }),
                vehicle({ id = "c", fuelPct = 1 }),
                vehicle({ id = "a", fuelPct = 1 }),
            }, 0)
            assert.same({ "fuel:a", "fuel:b", "fuel:c" }, keys(model:items()))
        end)

        it("ranks a full harvester above a worker-active fuel warning and a parked one", function()
            model:observeVehicles({
                vehicle({ id = "p", fuelPct = 1 }),
                vehicle({ id = "w", fuelPct = 1, workerActive = true }),
                vehicle({ id = "h", fills = { { kind = "grain", pct = 100 } } }),
                vehicle({ id = "d", damagePct = 100 }),
            }, 0)
            assert.same({ "full:h", "fuel:w", "damage:d", "fuel:p" }, keys(model:items()))
        end)

        it("returns copies that cannot change the model", function()
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 0)
            local item = model:items()[1]
            item.urgency = 0
            item.args.vehicle = "Changed"
            item.action.args.id = "x"
            local again = model:items()[1]
            assert.equals(40, again.urgency)
            assert.equals("Fendt 942", again.args.vehicle)
            assert.equals("v1", again.action.args.id)
        end)

        it("top returns at most n items and count returns them all", function()
            model:observeVehicles({
                vehicle({ id = "a", fuelPct = 1 }),
                vehicle({ id = "b", fuelPct = 1 }),
                vehicle({ id = "c", fuelPct = 1 }),
            }, 0)
            assert.equals(3, model:count())
            assert.same({ "fuel:a", "fuel:b" }, keys(model:top(2)))
            assert.equals(3, #model:top(10))
            assert.equals(0, #model:top(0))
        end)
    end)

    describe("dismiss", function()
        it("hides the item and reports whether it did", function()
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 0)
            assert.is_true(model:dismiss("fuel:v1"))
            assert.equals(0, model:count())
            assert.is_false(model:dismiss("fuel:v1"))
            assert.is_false(model:dismiss("nothing"))
        end)

        it("stays hidden while the condition holds, however often it is observed", function()
            local news = 0
            model:onNew(function()
                news = news + 1
            end)
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 0)
            model:dismiss("fuel:v1")
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 10)
            model:observeVehicles({ vehicle({ fuelPct = 17 }) }, 20)
            assert.equals(0, model:count())
            assert.equals(1, news)
        end)

        it("comes back, announced again, once the condition has cleared and recurs", function()
            local news = 0
            model:onNew(function()
                news = news + 1
            end)
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 0)
            model:dismiss("fuel:v1")
            model:observeVehicles({ vehicle({ fuelPct = 90 }) }, 10)
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 20)
            assert.equals(1, model:count())
            assert.equals(2, news)
        end)

        it("comes back when the vehicle disappears and returns", function()
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 0)
            model:dismiss("fuel:v1")
            model:observeVehicles({}, 10)
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 20)
            assert.equals(1, model:count())
        end)

        it("hides an animal item through its own board.dismiss action", function()
            model:observeAnimals({ { id = "b", name = "Barn", foodPct = 1 } }, 0)
            local action = model:items()[1].action
            assert.is_true(model:dismiss(action.args.key))
            model:observeAnimals({ { id = "b", name = "Barn", foodPct = 1 } }, 5)
            assert.equals(0, model:count())
        end)

        it("shows a new stop of a vehicle whose earlier stop was dismissed", function()
            model:workerStopped(
                { jobId = 1, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "blocked" },
                0
            )
            model:dismiss("worker:v1")
            model:workerStopped(
                { jobId = 2, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "blocked" },
                50
            )
            assert.equals(1, model:count())
        end)
    end)

    describe("listeners", function()
        it("announces an item once when it appears, not on every observe", function()
            local seen = {}
            model:onNew(function(item)
                seen[#seen + 1] = item.key
            end)
            for tick = 1, 5 do
                model:observeVehicles({ vehicle({ fuelPct = 1 }) }, tick)
            end
            assert.same({ "fuel:v1" }, seen)
        end)

        it("announces several new items in the order the cards and checks arrive", function()
            local seen = {}
            model:onNew(function(item)
                seen[#seen + 1] = item.key
            end)
            model:observeVehicles({
                vehicle({ id = "b", fuelPct = 1, damagePct = 99 }),
                vehicle({ id = "a", fuelPct = 1 }),
            }, 0)
            assert.same({ "fuel:b", "damage:b", "fuel:a" }, seen)
        end)

        it("hands listeners a copy", function()
            local first
            model:onNew(function(item)
                first = item
                item.urgency = 0
            end)
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 0)
            assert.equals(40, model:items()[1].urgency)
            assert.equals("fuel:v1", first.key)
        end)

        it("lets a listener read the finished model", function()
            local countSeen
            model:onNew(function()
                countSeen = model:count()
            end)
            model:observeVehicles({
                vehicle({ id = "a", fuelPct = 1 }),
                vehicle({ id = "b", fuelPct = 1 }),
            }, 0)
            assert.equals(2, countSeen)
        end)

        it("logs a listener error and still calls the others", function()
            local reached = false
            model:onNew(function()
                error("boom")
            end)
            model:onNew(function()
                reached = true
            end)
            model:onNotice(function()
                error("boom too")
            end)
            model:observeVehicles({ vehicle({ fuelPct = 1 }) }, 0)
            model:workerStopped(
                { jobId = 1, vehicleId = "v1", vehicleName = "Fendt", reasonClass = "finished" },
                0
            )
            assert.is_true(reached)
            assert.equals(1, model:count())
            local errors = 0
            for _, line in ipairs(logLines) do
                if
                    line:find("ERROR", 1, true) and line:find("attention listener threw", 1, true)
                then
                    errors = errors + 1
                end
            end
            assert.equals(2, errors)
        end)
    end)

    describe("strings", function()
        it("only emits string ids that exist in the string table", function()
            local classes = {
                "out_of_fill",
                "out_of_fuel",
                "tank_full",
                "blocked",
                "out_of_money",
                "field_not_ready",
                "vehicle_broken",
                "finished",
                "stopped_by_user",
                "unknown",
            }
            local notices = {}
            model:onNotice(function(notice)
                notices[#notices + 1] = notice
            end)
            for index, class in ipairs(classes) do
                model:workerStopped({
                    jobId = index,
                    vehicleId = "w" .. index,
                    vehicleName = "Tractor",
                    reasonClass = class,
                }, 0)
            end
            model:observeVehicles({
                vehicle({
                    fuelPct = 1,
                    damagePct = 99,
                    fills = {
                        { kind = "seed", pct = 1 },
                        { kind = "spray", pct = 1 },
                        { kind = "fertiliser", pct = 1 },
                        { kind = "grain", pct = 100 },
                    },
                }),
            }, 0)
            model:observeAnimals({ { id = "b", name = "Barn", foodPct = 1, waterPct = 1 } }, 0)
            local ids = {}
            for _, item in ipairs(model:items()) do
                ids[#ids + 1] = item.stringId
            end
            for _, notice in ipairs(notices) do
                ids[#ids + 1] = notice.stringId
            end
            assert.equals(8 + 6 + 2 + 2, #ids)
            for _, id in ipairs(ids) do
                assert.is_true(Taca.Strings.has(id), id)
            end
        end)
    end)
end)
