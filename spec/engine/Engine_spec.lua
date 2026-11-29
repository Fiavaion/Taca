local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")

describe("Engine", function()
    local engine, fake

    before_each(function()
        Load.groups({ "core", "engine" })
        fake = FakeEngine.install()
        engine = Taca.Engine.new()
    end)

    after_each(FakeEngine.uninstall)

    describe("value", function()
        it("gives the first result, passing the arguments on", function()
            local obj = {
                sum = function(_, a, b)
                    return a + b, "extra"
                end,
            }
            assert.same({ 5 }, { engine:value(obj, "sum", 2, 3) })
        end)

        it("keeps a false result apart from no value", function()
            local obj = {
                no = function()
                    return false
                end,
            }
            assert.is_false(engine:value(obj, "no"))
        end)

        it("gives nil for a missing method, a missing object or a throw", function()
            Load.captureLog("error")
            local obj = {
                boom = function()
                    error("bang")
                end,
            }
            assert.is_nil(engine:value({}, "nope"))
            assert.is_nil(engine:value(nil, "nope"))
            assert.is_nil(engine:value(obj, "boom"))
        end)
    end)

    describe("call", function()
        it("returns the method's results after true", function()
            local obj = {
                sum = function(_, a, b)
                    return a + b, "extra"
                end,
            }
            assert.same({ true, 5, "extra" }, { engine:call(obj, "sum", 2, 3) })
        end)

        it("keeps nil results in place", function()
            local obj = {
                gap = function()
                    return nil, 2
                end,
            }
            local ok, first, second = engine:call(obj, "gap")
            assert.is_true(ok)
            assert.is_nil(first)
            assert.equals(2, second)
        end)

        it("reports a missing method or object as not supported", function()
            assert.same({ false, "not_supported" }, { engine:call({}, "nope") })
            assert.same({ false, "not_supported" }, { engine:call(nil, "nope") })
        end)

        it("reports a throw as a game problem and logs it once", function()
            local lines = Load.captureLog("warn")
            local obj = {
                boom = function()
                    error("bang")
                end,
            }
            assert.same({ false, "engine_error" }, { engine:call(obj, "boom") })
            assert.same({ false, "engine_error" }, { engine:call(obj, "boom") })
            assert.equals(1, #lines)
            assert.truthy(lines[1]:find("engine.boom", 1, true))
        end)
    end)

    describe("the game it reads", function()
        it("finds the mission, the farm and the controlled vehicle", function()
            assert.equals(fake.mission, engine:mission())
            assert.equals(1, engine:farmId())
            assert.is_nil(engine:controlledVehicle())
            local tractor = FakeEngine.vehicle({ id = "abc", name = "Fendt 942" })
            FakeEngine.enter(tractor)
            assert.equals(tractor, engine:controlledVehicle())
        end)

        it("answers nil, not an error, before the mission exists", function()
            FakeEngine.uninstall()
            assert.is_nil(engine:mission())
            assert.is_nil(engine:farmId())
            assert.is_nil(engine:controlledVehicle())
            assert.is_nil(engine:vehicleById("abc"))
        end)

        it("identifies a vehicle by its unique id, never its name", function()
            local tractor = FakeEngine.vehicle({ id = "abc", name = "Fendt 942" })
            assert.equals("abc", engine:vehicleId(tractor))
            assert.equals(tractor, engine:vehicleById("abc"))
            assert.equals("Fendt 942", engine:vehicleName(tractor))
            assert.is_nil(engine:vehicleById("zzz"))
        end)

        it("falls back to the id field and gives nil when there is no id", function()
            local tractor = FakeEngine.vehicle({ id = "abc" })
            tractor.getUniqueId = nil
            assert.equals("abc", engine:vehicleId(tractor))
            tractor.uniqueId = nil
            assert.is_nil(engine:vehicleId(tractor))
            assert.is_nil(engine:vehicleId(nil))
        end)

        it("names a vehicle with no name as empty text", function()
            assert.equals("", engine:vehicleName({}))
        end)
    end)

    describe("raiseAction", function()
        it("runs the action's own callback on its own target, as a press", function()
            local seeder = {}
            FakeEngine.action("LOWER_IMPLEMENT", seeder)
            assert.same({ true }, { engine:raiseAction("LOWER_IMPLEMENT") })
            local calls = fake.actions.LOWER_IMPLEMENT
            assert.equals(1, #calls)
            assert.equals(seeder, calls[1].target)
            assert.equals("LOWER_IMPLEMENT", calls[1].name)
            assert.equals(1, calls[1].value)
            assert.is_false(calls[1].isAnalog)
        end)

        it("sends press then release for a tap action", function()
            FakeEngine.action("TOGGLE_AI", {})
            engine:raiseAction("TOGGLE_AI", true)
            local calls = fake.actions.TOGGLE_AI
            assert.same({ 1, 0 }, { calls[1].value, calls[2].value })
        end)

        it("says not supported when the game has no such action right now", function()
            assert.same({ false, "not_supported" }, { engine:raiseAction("LOWER_IMPLEMENT") })
        end)

        it("skips an entry with no callback", function()
            fake.input.events[1] = { actionName = "LOWER_IMPLEMENT" }
            assert.same({ false, "not_supported" }, { engine:raiseAction("LOWER_IMPLEMENT") })
        end)

        it("contains a callback that throws", function()
            Load.captureLog("warn")
            FakeEngine.action("LOWER_IMPLEMENT", {}, function()
                error("bang")
            end)
            assert.same({ false, "engine_error" }, { engine:raiseAction("LOWER_IMPLEMENT") })
        end)
    end)

    describe("message subscriptions", function()
        it("delivers the payload without the centre's target argument", function()
            MessageType.AI_JOB_STARTED = 7
            local seen = {}
            assert.is_true(engine:subscribe(MessageType.AI_JOB_STARTED, function(job, farmId)
                seen[#seen + 1] = { job, farmId }
            end))
            fake.messages:publish(MessageType.AI_JOB_STARTED, "job", 1)
            assert.same({ { "job", 1 } }, seen)
        end)

        it("refuses a message type the game does not have", function()
            assert.same({ false, "not_supported" }, { engine:subscribe(nil, function() end) })
        end)

        it("removes every subscription at once", function()
            MessageType.A = 1
            MessageType.B = 2
            local count = 0
            local function bump()
                count = count + 1
            end
            engine:subscribe(MessageType.A, bump)
            engine:subscribe(MessageType.B, bump)
            engine:unsubscribeAll()
            fake.messages:publish(MessageType.A)
            fake.messages:publish(MessageType.B)
            assert.equals(0, count)
            assert.equals(0, #fake.messages.subscribers)
        end)

        it("contains a subscriber that throws", function()
            Load.captureLog("warn")
            MessageType.A = 1
            engine:subscribe(MessageType.A, function()
                error("bang")
            end)
            assert.has_no.errors(function()
                fake.messages:publish(MessageType.A)
            end)
        end)
    end)

    describe("screen space", function()
        it("is 1920 wide with the height taken from the aspect ratio", function()
            FakeEngine.define("g_screenAspectRatio", 16 / 9)
            assert.same({ 1920, 1080 }, { engine:screen() })
            FakeEngine.define("g_screenAspectRatio", 21 / 9)
            local width, height = engine:screen()
            assert.equals(1920, width)
            assert.is_true(math.abs(height - 1920 * 9 / 21) < 1e-9)
        end)

        it("assumes 16:9 until the game says otherwise", function()
            assert.same({ 1920, 1080 }, { engine:screen() })
        end)

        it("turns the game's bottom-left fractions into Taca's top-left pixels", function()
            FakeEngine.define("g_screenAspectRatio", 16 / 9)
            assert.same({ 0, 1080 }, { engine:toReference(0, 0) })
            assert.same({ 1920, 0 }, { engine:toReference(1, 1) })
            assert.same({ 960, 270 }, { engine:toReference(0.5, 0.75) })
        end)
    end)

    it("starts with a sink that uses nothing and empty registration lists", function()
        assert.is_false(engine.sink.input("primary"))
        assert.has_no.errors(function()
            engine.sink.pointer(1, 2)
        end)
        assert.same({ actions = {}, specializations = {} }, engine.registered)
    end)

    it("owns a hook ledger", function()
        local owner = {
            f = function()
                return 1
            end,
        }
        engine.hooks:overwrite(owner, "f", "owner.f", function(original)
            return original() + 1
        end)
        assert.equals(2, owner.f())
        engine.hooks:restoreAll()
        assert.equals(1, owner.f())
    end)

    describe("the settings folder", function()
        local folders

        before_each(function()
            folders = {}
            FakeEngine.define("getUserProfileAppPath", function()
                return "C:/Profile/"
            end)
            FakeEngine.define("createFolder", function(path)
                folders[#folders + 1] = path
            end)
        end)

        it("is modSettings/FS25_Taca/ under the profile, parent created first", function()
            assert.equals("C:/Profile/modSettings/FS25_Taca/", engine:settingsDir())
            assert.same({ "C:/Profile/modSettings/", "C:/Profile/modSettings/FS25_Taca/" }, folders)
        end)

        it("creates each folder once however often it is asked for", function()
            engine:settingsDir()
            engine:settingsDir()
            engine:ensureFolder("C:/Profile/modSettings/FS25_Taca/")
            assert.equals(2, #folders)
        end)

        it("is unknown when the game gives no profile path", function()
            FakeEngine.define("getUserProfileAppPath", nil)
            assert.is_nil(engine:profilePath())
            assert.is_nil(engine:settingsDir())
            FakeEngine.define("getUserProfileAppPath", function()
                return 7
            end)
            assert.is_nil(engine:profilePath())
            assert.same({}, folders)
        end)
    end)
end)
