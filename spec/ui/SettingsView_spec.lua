local Helper = require("spec.ui.views_helper")

describe("SettingsView", function()
    local ctx, services

    local function label(id, args)
        return Taca.Strings.label(id, args)
    end

    local function value(key)
        return ctx.settings.values[key]
    end

    local function tab(group)
        return ctx:byKey("tab:" .. group)
    end

    local function less(key)
        return ctx:byKey("less:" .. key)
    end

    local function more(key)
        return ctx:byKey("more:" .. key)
    end

    -- The setting keys with a row on the page now showing.
    local function rowKeys()
        local keys = {}
        for _, target in ipairs(ctx:withPrefix("label:")) do
            keys[#keys + 1] = target.key:sub(7)
        end
        return keys
    end

    before_each(function()
        ctx = Helper.new()
        services = ctx.services
        ctx:open("settings")
    end)

    after_each(function()
        assert.same({}, ctx.log)
    end)

    describe("groups", function()
        it("has one tab for each group and marks the current one with the selected mark", function()
            local groups = Taca.SettingsSchema.groups()
            for _, group in ipairs(groups) do
                assert.equals(label("settings.group." .. group), tab(group).text)
            end
            assert.is_true(ctx:iconIn(Taca.Theme.STATE_MARKS.selected, tab(groups[1]).rect))
            assert.is_false(ctx:iconIn(Taca.Theme.STATE_MARKS.selected, tab(groups[2]).rect))
        end)

        it("shows the rows of the group whose tab is clicked", function()
            assert.same(
                { "steer.sensitivity", "steer.deadZone", "steer.speedReduce", "steer.autoCentre" },
                rowKeys()
            )
            ctx:click(tab("input"))
            assert.same({ "input.minIntervalMs", "input.smartClick" }, rowKeys())
            assert.is_true(ctx:iconIn(Taca.Theme.STATE_MARKS.selected, tab("input").rect))
            assert.is_false(ctx:iconIn(Taca.Theme.STATE_MARKS.selected, tab("steer").rect))
        end)

        it("can reach every setting through the tabs and the More button (CFG-1)", function()
            local reached = {}
            for _, group in ipairs(Taca.SettingsSchema.groups()) do
                ctx:click(tab(group))
                local pages = 1
                local first = rowKeys()[1]
                while true do
                    for _, key in ipairs(rowKeys()) do
                        reached[key] = true
                    end
                    local page = ctx:byKey("page")
                    if page == nil then
                        break
                    end
                    ctx:click(page)
                    if rowKeys()[1] == first then
                        break
                    end
                    pages = pages + 1
                    assert.is_true(pages < 5)
                end
            end
            for _, def in ipairs(Taca.SettingsSchema.DEFS) do
                assert.is_true(reached[def.key], def.key)
            end
        end)

        it("pages a group that has more rows than fit, and wraps", function()
            ctx:click(tab("board"))
            assert.equals(6, #rowKeys())
            assert.is_true(ctx:hasText(label("ui.page", { page = 1, count = 2 })))
            ctx:click(ctx:byKey("page"))
            assert.same({ "toast.sound" }, rowKeys())
            ctx:click(ctx:byKey("page"))
            assert.equals(6, #rowKeys())
        end)

        it("has no page button for a group that fits", function()
            assert.is_nil(ctx:byKey("page"))
        end)

        it("starts on the first group each time it is opened", function()
            ctx:click(tab("display"))
            services.overlays:close()
            ctx:open("settings")
            assert.equals("steer.sensitivity", rowKeys()[1])
        end)
    end)

    describe("stepping through choices", function()
        it("steps with Less and More and saves each step (CFG-1)", function()
            assert.equals(2, value("steer.sensitivity"))
            ctx:click(more("steer.sensitivity"))
            assert.equals(3, value("steer.sensitivity"))
            ctx:click(less("steer.sensitivity"))
            ctx:click(less("steer.sensitivity"))
            assert.equals(1.5, value("steer.sensitivity"))
            assert.same(
                { "steer.sensitivity", "steer.sensitivity", "steer.sensitivity" },
                ctx.settings.writes
            )
        end)

        it("shows the value in words, or the plain number when there are no words", function()
            assert.is_true(ctx:hasText("2"))
            assert.is_true(ctx:hasText(label("settings.steer.deadZone.3")))
            ctx:click(more("steer.deadZone"))
            assert.is_true(ctx:hasText(label("settings.steer.deadZone.4")))
            ctx:click(more("steer.sensitivity"))
            assert.is_true(ctx:hasText("3"))
        end)

        it("draws the button at the end of the range disabled, and a click does nothing", function()
            ctx.settings.values["steer.sensitivity"] = 0.5
            ctx:draw()
            assert.is_nil(less("steer.sensitivity").action)
            assert.is_true(
                ctx:iconIn(Taca.Theme.STATE_MARKS.disabled, less("steer.sensitivity").rect)
            )
            assert.is_not_nil(more("steer.sensitivity").action)
            ctx:click(less("steer.sensitivity"))
            assert.equals(0.5, value("steer.sensitivity"))

            ctx.settings.values["steer.sensitivity"] = 6
            ctx:draw()
            assert.is_nil(more("steer.sensitivity").action)
            assert.is_true(
                ctx:iconIn(Taca.Theme.STATE_MARKS.disabled, more("steer.sensitivity").rect)
            )
            ctx:click(more("steer.sensitivity"))
            assert.equals(6, value("steer.sensitivity"))
            assert.same({}, ctx.settings.writes)
        end)

        it("does not mark a button that can still move", function()
            assert.is_false(
                ctx:iconIn(Taca.Theme.STATE_MARKS.disabled, less("steer.sensitivity").rect)
            )
            assert.is_false(
                ctx:iconIn(Taca.Theme.STATE_MARKS.disabled, more("steer.sensitivity").rect)
            )
        end)

        it("steps every choice setting from one end to the other", function()
            for _, def in ipairs(Taca.SettingsSchema.DEFS) do
                if def.kind == "choice" then
                    ctx:click(tab(def.group))
                    while ctx:byKey("more:" .. def.key) == nil do
                        ctx:click(ctx:byKey("page"))
                    end
                    for _ = 1, #def.choices do
                        if more(def.key).action ~= nil then
                            ctx:click(more(def.key))
                        end
                    end
                    assert.equals(def.choices[#def.choices], value(def.key), def.key)
                    for _ = 1, #def.choices do
                        if less(def.key).action ~= nil then
                            ctx:click(less(def.key))
                        end
                    end
                    assert.equals(def.choices[1], value(def.key), def.key)
                end
            end
        end)
    end)

    describe("yes and no settings", function()
        it("shows one toggle with the selected mark while it is on", function()
            ctx:click(tab("input"))
            local toggle = ctx:byKey("toggle:input.smartClick")
            assert.equals(label("settings.off"), toggle.text)
            assert.is_false(ctx:iconIn(Taca.Theme.STATE_MARKS.selected, toggle.rect))
            assert.is_nil(less("input.smartClick"))
            ctx:click(toggle)
            assert.is_true(value("input.smartClick"))
            toggle = ctx:byKey("toggle:input.smartClick")
            assert.equals(label("settings.on"), toggle.text)
            assert.is_true(ctx:iconIn(Taca.Theme.STATE_MARKS.selected, toggle.rect))
            ctx:click(toggle)
            assert.is_false(value("input.smartClick"))
        end)
    end)

    describe("restore defaults (CFG-6)", function()
        local function change()
            ctx.settings.values["steer.sensitivity"] = 6
            ctx.settings.values["board.pause"] = true
            ctx.settings.values["ui.scalePct"] = 130
        end

        it("asks first, in the same view, and changes nothing until Yes", function()
            change()
            ctx:draw()
            ctx:click(ctx:button(label("settings.restore")))
            assert.is_true(ctx:hasText(label("settings.restore.confirm")))
            assert.is_not_nil(ctx:button(label("ui.yes")))
            assert.is_not_nil(ctx:button(label("ui.no")))
            assert.equals("settings", ctx:current())
            assert.equals(6, value("steer.sensitivity"))
            assert.same({}, ctx.settings.writes)
            assert.same({}, ctx.calls)
        end)

        it("does not let a click reach the page behind the question", function()
            ctx:click(ctx:button(label("settings.restore")))
            assert.is_nil(more("steer.sensitivity"))
            assert.is_nil(ctx:byKey("tab:input"))
            assert.is_nil(ctx:button(label("settings.restore")))
        end)

        it("leaves everything alone on No", function()
            change()
            ctx:click(ctx:button(label("settings.restore")))
            ctx:click(ctx:button(label("ui.no")))
            assert.is_false(ctx:hasText(label("settings.restore.confirm")))
            assert.equals(6, value("steer.sensitivity"))
            assert.is_true(value("board.pause"))
            assert.is_not_nil(ctx:button(label("settings.restore")))
        end)

        it("sets every setting back to its default on Yes", function()
            change()
            ctx:click(ctx:button(label("settings.restore")))
            ctx:click(ctx:button(label("ui.yes")))
            assert.same(Taca.SettingsSchema.defaults(), ctx.settings.values)
            assert.is_false(ctx:hasText(label("settings.restore.confirm")))
            assert.equals("settings", ctx:current())
            assert.same({}, ctx.calls)
        end)

        it("asks again the next time", function()
            ctx:click(ctx:button(label("settings.restore")))
            ctx:click(ctx:button(label("ui.yes")))
            ctx:click(ctx:button(label("settings.restore")))
            assert.is_true(ctx:hasText(label("settings.restore.confirm")))
        end)

        it("keeps Close working while the question is showing", function()
            ctx:click(ctx:button(label("settings.restore")))
            ctx:click(ctx:button(label("ui.close")))
            assert.equals("overlay.close", ctx.calls[1].id)
            assert.is_nil(ctx:current())
            ctx:open("settings")
            assert.is_false(ctx:hasText(label("settings.restore.confirm")))
        end)
    end)

    describe("accessibility", function()
        local function everyPage(check)
            for _, group in ipairs(Taca.SettingsSchema.groups()) do
                ctx:click(tab(group))
                local pages = ctx:byKey("page") ~= nil and 2 or 1
                for _ = 1, pages do
                    check()
                    if ctx:byKey("page") ~= nil then
                        ctx:click(ctx:byKey("page"))
                    end
                end
            end
        end

        it("makes every button at least 96 px tall at 100%", function()
            everyPage(function()
                assert.is_true(#ctx:actionable() > 3)
                assert.same({}, ctx:shorterThan(96))
                for _, target in ipairs(ctx:targets()) do
                    if target.key:find("^less:") or target.key:find("^more:") then
                        assert.is_true(target.rect.h >= 96, target.key)
                    end
                end
            end)
        end)

        it("keeps every control and text on a 1920x1080 screen at 160% (CFG-3)", function()
            ctx.settings.values["ui.scalePct"] = 160
            ctx:draw()
            everyPage(function()
                assert.same({}, ctx:offScreen())
                assert.same({}, ctx:targetsOffScreen())
                assert.same({}, ctx:shorterThan(96))
            end)
            ctx:click(ctx:button(label("settings.restore")))
            assert.same({}, ctx:offScreen())
            assert.same({}, ctx:shorterThan(96))
        end)

        it("keeps the Close button in the top-right corner", function()
            local close = ctx:button(label("ui.close"))
            assert.is_true(close.rect.x + close.rect.w > 1920 - 60)
            assert.is_true(close.rect.y < 40)
            ctx:click(close)
            assert.equals("overlay.close", ctx.calls[1].id)
        end)

        it("shows the hover outline on the button under the pointer", function()
            local button = more("steer.sensitivity")
            assert.is_false(ctx:frameAround(button.rect))
            ctx:hover(button)
            assert.is_true(ctx:frameAround(button.rect))
        end)

        it("draws only words from the string table", function()
            everyPage(function()
                assert.same({}, ctx:rawTexts())
            end)
        end)

        it("describes the row, value or button under the pointer for Read this", function()
            assert.equals("settings.less", ctx:describe(less("steer.sensitivity")).stringId)
            assert.equals("settings.more", ctx:describe(more("steer.sensitivity")).stringId)
            assert.equals(
                "settings.steer.sensitivity",
                ctx:describe(ctx:byKey("label:steer.sensitivity")).stringId
            )
            assert.equals(
                "settings.steer.sensitivity",
                ctx:describe(ctx:byKey("value:steer.sensitivity")).stringId
            )
            assert.equals(
                "settings.steer.deadZone.3",
                ctx:describe(ctx:byKey("value:steer.deadZone")).stringId
            )
            assert.equals("settings.restore", ctx:describe(ctx:byKey("restore")).stringId)
            assert.equals("settings.group.steer", ctx:describe(tab("steer")).stringId)
        end)

        it("has no slider and nothing to type: every target is a button", function()
            everyPage(function()
                for _, target in ipairs(ctx:actionable()) do
                    local ok = target.key:find("^tab:")
                        or target.key:find("^less:")
                        or target.key:find("^more:")
                        or target.key:find("^toggle:")
                        or target.key == "page"
                        or target.key == "restore"
                        or target.key == "close"
                    assert.is_truthy(ok, target.key)
                end
            end)
        end)
    end)

    describe("UI scale (CFG-3)", function()
        -- Rows on the first page of the longest group ("board", 7 settings) at each scale.
        local ROWS = { [100] = 6, [130] = 3, [160] = 2 }

        local function at(pct)
            ctx.settings.values["ui.scalePct"] = pct
            ctx:draw()
        end

        -- Every page of every group, as a player would reach them.
        local function everyPage(check)
            for _, group in ipairs(Taca.SettingsSchema.groups()) do
                ctx:click(tab(group))
                local first = rowKeys()[1]
                local pages = 0
                repeat
                    pages = pages + 1
                    check(group)
                    if ctx:byKey("page") ~= nil then
                        ctx:click(ctx:byKey("page"))
                    end
                until ctx:byKey("page") == nil or rowKeys()[1] == first or pages > 12
                assert.is_true(pages <= 12)
            end
        end

        for _, pct in ipairs({ 100, 130, 160 }) do
            it("shows " .. ROWS[pct] .. " rows a page at " .. pct .. "%", function()
                at(pct)
                ctx:click(tab("board"))
                assert.equals(ROWS[pct], #rowKeys())
                assert.is_not_nil(ctx:byKey("page"))
            end)

            it("draws everything on screen and large enough at " .. pct .. "%", function()
                at(pct)
                everyPage(function()
                    assert.same({}, ctx:offScreen())
                    assert.same({}, ctx:targetsOffScreen())
                    assert.same({}, ctx:shorterThan(96 * pct / 100 - 0.001))
                    assert.same({}, ctx:shortened())
                    for _, op in ipairs(ctx.world.draw) do
                        if op.op == "text" then
                            assert.is_true(op.size >= 24 * pct / 100 - 0.001, op.text)
                        end
                    end
                    local close = ctx:byKey("close").rect
                    assert.is_true(close.h >= 96 * pct / 100 - 0.001)
                    assert.is_true(close.x + close.w > 1920 - 60)
                end)
                ctx:click(ctx:button(label("settings.restore")))
                assert.same({}, ctx:offScreen())
                assert.same({}, ctx:shorterThan(96 * pct / 100 - 0.001))
                assert.same({}, ctx:shortened())
            end)

            it("reaches every setting through the tabs and More at " .. pct .. "%", function()
                at(pct)
                local reached = {}
                everyPage(function()
                    for _, key in ipairs(rowKeys()) do
                        reached[key] = true
                    end
                end)
                for _, def in ipairs(Taca.SettingsSchema.DEFS) do
                    assert.is_true(reached[def.key], def.key)
                end
            end)

            it("scales the text of one row with the scale at " .. pct .. "%", function()
                local base = ctx:textSizes()
                at(pct)
                assert.same({}, ctx:belowScale(base, pct / 100))
            end)
        end

        it("keeps every tab name whole by using a second row of tabs when needed", function()
            at(100)
            local row100 = {}
            for _, group in ipairs(Taca.SettingsSchema.groups()) do
                row100[tab(group).rect.y] = true
            end
            local rows100 = 0
            for _ in pairs(row100) do
                rows100 = rows100 + 1
            end
            assert.equals(1, rows100)

            at(160)
            local rows160 = {}
            for _, group in ipairs(Taca.SettingsSchema.groups()) do
                assert.equals(Taca.Strings.label("settings.group." .. group), tab(group).text)
                assert.is_true(ctx:hasText(tab(group).text))
                rows160[tab(group).rect.y] = true
            end
            local count = 0
            for _ in pairs(rows160) do
                count = count + 1
            end
            assert.is_true(count > 1)
        end)

        it("keeps the Less and More buttons readable beside the name at 160%", function()
            at(160)
            local name = ctx:byKey("label:steer.sensitivity").rect
            local less = ctx:byKey("less:steer.sensitivity").rect
            local value = ctx:byKey("value:steer.sensitivity").rect
            local more = ctx:byKey("more:steer.sensitivity").rect
            assert.is_true(name.x + name.w <= less.x)
            assert.is_true(less.x + less.w <= value.x)
            assert.is_true(value.x + value.w <= more.x)
            assert.is_true(more.x + more.w <= 1920)
            assert.is_true(less.w >= 220 and more.w >= 220)
        end)

        it("does not leave the question's buttons under 96 x scale at 160%", function()
            at(160)
            ctx:click(ctx:button(label("settings.restore")))
            for _, key in ipairs({ "yes", "no", "close" }) do
                assert.is_true(ctx:byKey(key).rect.h >= 96 * 1.6 - 0.001, key)
            end
        end)
    end)
end)
