local Load = require("spec.support.load")

describe("Toasts", function()
    local toasts, logLines

    local function notice(key, overrides)
        local base = { key = key, icon = "tractor", stringId = "ui.close" }
        for name, value in pairs(overrides or {}) do
            base[name] = value
        end
        return base
    end

    local function keys(list)
        local out = {}
        for index, toast in ipairs(list) do
            out[index] = toast.key
        end
        return out
    end

    before_each(function()
        Load.core()
        logLines = Load.captureLog("debug")
        toasts = Taca.Toasts.new()
    end)

    describe("push", function()
        it("queues a toast without showing it until update", function()
            assert.is_true(toasts:push(notice("a"), 0))
            assert.equals(1, toasts:pending())
            assert.same({}, toasts:visible())
        end)

        it("fills in the cue and keeps the fields", function()
            toasts:push(notice("a", { args = { n = 1 } }), 0)
            toasts:push(notice("b", { urgent = true }), 0)
            toasts:push(notice("c", { cue = "chime" }), 0)
            toasts:update(0)
            local shown = toasts:visible()
            assert.equals("b", shown[1].key)
            assert.equals("urgent", shown[1].cue)
            assert.is_true(shown[1].urgent)
            assert.equals("notice", shown[2].cue)
            assert.same({ n = 1 }, shown[2].args)
            assert.equals("tractor", shown[2].icon)
            assert.equals("ui.close", shown[2].stringId)
            assert.equals("chime", shown[3].cue)
            assert.is_false(shown[3].urgent)
        end)

        it("drops a key that is already queued or showing", function()
            assert.is_true(toasts:push(notice("a"), 0))
            assert.is_false(toasts:push(notice("a"), 1))
            toasts:update(2)
            assert.is_false(toasts:push(notice("a"), 3))
            assert.equals(0, toasts:pending())
            assert.equals(1, #toasts:visible())
        end)

        it("accepts the key again once it has expired", function()
            toasts:push(notice("a"), 0)
            toasts:update(0)
            toasts:update(6000)
            assert.is_true(toasts:push(notice("a"), 6000))
        end)

        it("never treats toasts without a key as duplicates", function()
            assert.is_true(toasts:push({ icon = "x", stringId = "ui.close" }, 0))
            assert.is_true(toasts:push({ icon = "x", stringId = "ui.close" }, 0))
            assert.equals(2, toasts:pending())
        end)

        it("discards the oldest non-urgent queued toast at capacity", function()
            toasts = Taca.Toasts.new({ capacity = 3 })
            toasts:push(notice("a"), 0)
            toasts:push(notice("b", { urgent = true }), 0)
            toasts:push(notice("c"), 0)
            assert.is_true(toasts:push(notice("d"), 0))
            assert.equals(3, toasts:pending())
            toasts:update(0)
            assert.same({ "b", "c", "d" }, keys(toasts:visible()))
        end)

        it("makes room for an urgent toast the same way", function()
            toasts = Taca.Toasts.new({ capacity = 2 })
            toasts:push(notice("a"), 0)
            toasts:push(notice("b"), 0)
            assert.is_true(toasts:push(notice("u", { urgent = true }), 0))
            toasts:update(0)
            assert.same({ "u", "b" }, keys(toasts:visible()))
        end)

        it("refuses a toast when the queue is full of urgent ones", function()
            toasts = Taca.Toasts.new({ capacity = 2 })
            toasts:push(notice("a", { urgent = true }), 0)
            toasts:push(notice("b", { urgent = true }), 0)
            assert.is_false(toasts:push(notice("c"), 0))
            assert.is_false(toasts:push(notice("d", { urgent = true }), 0))
            assert.equals(2, toasts:pending())
        end)

        it("does not count showing toasts against capacity", function()
            toasts = Taca.Toasts.new({ capacity = 1, maxVisible = 1 })
            toasts:push(notice("a"), 0)
            toasts:update(0)
            assert.is_true(toasts:push(notice("b"), 0))
        end)
    end)

    describe("update", function()
        it("promotes up to maxVisible, oldest first", function()
            for _, key in ipairs({ "a", "b", "c", "d", "e" }) do
                toasts:push(notice(key), 0)
            end
            toasts:update(10)
            assert.same({ "a", "b", "c" }, keys(toasts:visible()))
            assert.equals(2, toasts:pending())
        end)

        it("promotes urgent toasts before older routine ones", function()
            toasts = Taca.Toasts.new({ maxVisible = 2 })
            toasts:push(notice("a"), 0)
            toasts:push(notice("b"), 0)
            toasts:push(notice("u1", { urgent = true }), 0)
            toasts:push(notice("u2", { urgent = true }), 0)
            toasts:update(0)
            assert.same({ "u1", "u2" }, keys(toasts:visible()))
            toasts:update(10000)
            assert.same({ "a", "b" }, keys(toasts:visible()))
        end)

        it("expires routine toasts at durationMs, not before", function()
            toasts:push(notice("a"), 0)
            toasts:update(100)
            toasts:update(6099)
            assert.equals(1, #toasts:visible())
            toasts:update(6100)
            assert.equals(0, #toasts:visible())
        end)

        it("keeps urgent toasts for urgentMs", function()
            toasts:push(notice("u", { urgent = true }), 0)
            toasts:update(0)
            toasts:update(9999)
            assert.equals(1, #toasts:visible())
            toasts:update(10000)
            assert.equals(0, #toasts:visible())
        end)

        it("promotes a waiting toast in the same update that frees a place", function()
            toasts = Taca.Toasts.new({ maxVisible = 1 })
            toasts:push(notice("a"), 0)
            toasts:push(notice("b"), 0)
            toasts:update(0)
            toasts:update(6000)
            assert.same({ "b" }, keys(toasts:visible()))
            assert.equals(0, toasts:pending())
        end)

        it("times a promoted toast from when it was shown, not when it was queued", function()
            toasts = Taca.Toasts.new({ maxVisible = 1 })
            toasts:push(notice("a"), 0)
            toasts:push(notice("b"), 0)
            toasts:update(0)
            toasts:update(6000)
            toasts:update(11999)
            assert.same({ "b" }, keys(toasts:visible()))
            toasts:update(12000)
            assert.same({}, keys(toasts:visible()))
        end)

        it("keeps a stable order as older toasts expire", function()
            toasts:push(notice("a"), 0)
            toasts:update(0)
            toasts:push(notice("b"), 1000)
            toasts:update(1000)
            toasts:push(notice("c"), 2000)
            toasts:update(2000)
            assert.same({ "a", "b", "c" }, keys(toasts:visible()))
            toasts:update(6000)
            assert.same({ "b", "c" }, keys(toasts:visible()))
        end)

        it("honours custom options", function()
            toasts = Taca.Toasts.new({ maxVisible = 1, durationMs = 50, urgentMs = 80 })
            toasts:push(notice("a"), 0)
            toasts:push(notice("u", { urgent = true }), 0)
            toasts:update(0)
            assert.same({ "u" }, keys(toasts:visible()))
            toasts:update(79)
            assert.same({ "u" }, keys(toasts:visible()))
            toasts:update(80)
            assert.same({ "a" }, keys(toasts:visible()))
        end)
    end)

    describe("onShow", function()
        it("fires once per promotion, not on later updates", function()
            local seen = {}
            toasts:onShow(function(toast)
                seen[#seen + 1] = toast.key
            end)
            toasts:push(notice("a"), 0)
            toasts:push(notice("b"), 0)
            toasts:update(0)
            toasts:update(1)
            toasts:update(2)
            assert.same({ "a", "b" }, seen)
        end)

        it("does not fire for a toast that is only queued", function()
            local count = 0
            toasts:onShow(function()
                count = count + 1
            end)
            toasts:push(notice("a"), 0)
            assert.equals(0, count)
        end)

        it("calls every listener and logs one that throws", function()
            local second = 0
            toasts:onShow(function()
                error("boom")
            end)
            toasts:onShow(function()
                second = second + 1
            end)
            toasts:push(notice("a"), 0)
            toasts:update(0)
            assert.equals(1, second)
            assert.equals(1, #toasts:visible())
            local found = false
            for _, line in ipairs(logLines) do
                if line:find("toast listener threw", 1, true) and line:find("boom", 1, true) then
                    found = true
                end
            end
            assert.is_true(found)
        end)

        it("gives the listener the shown toast with its cue", function()
            local got
            toasts:onShow(function(toast)
                got = toast
            end)
            toasts:push(notice("a", { urgent = true }), 0)
            toasts:update(0)
            assert.equals("urgent", got.cue)
            assert.equals("a", got.key)
        end)
    end)

    describe("dismiss and clear", function()
        it("removes a showing toast and frees its key", function()
            toasts:push(notice("a"), 0)
            toasts:update(0)
            toasts:dismiss("a")
            assert.same({}, toasts:visible())
            assert.is_true(toasts:push(notice("a"), 1))
        end)

        it("removes a queued toast before it is ever shown", function()
            toasts:push(notice("a"), 0)
            toasts:dismiss("a")
            assert.equals(0, toasts:pending())
        end)

        it("ignores an unknown or nil key and leaves keyless toasts alone", function()
            toasts:push({ icon = "x", stringId = "ui.close" }, 0)
            toasts:dismiss("zzz")
            toasts:dismiss(nil)
            assert.equals(1, toasts:pending())
        end)

        it("clear empties everything", function()
            toasts:push(notice("a"), 0)
            toasts:update(0)
            toasts:push(notice("b"), 0)
            toasts:clear()
            assert.same({}, toasts:visible())
            assert.equals(0, toasts:pending())
        end)
    end)

    describe("visible", function()
        it("returns a copy so callers cannot disturb the list", function()
            toasts:push(notice("a"), 0)
            toasts:update(0)
            local list = toasts:visible()
            table.remove(list, 1)
            assert.equals(1, #toasts:visible())
        end)
    end)
end)
