local Load = require("spec.support.load")
local FakeEngine = require("spec.support.fake_engine")
local Shell = require("spec.support.engine.shell")

local ROOT = "FS25_Taca/"

local function readFile(path)
    local file = io.open(path, "rb")
    if file == nil then
        return nil
    end
    local text = file:read("*a")
    file:close()
    return text
end

-- A minimal well-formedness check: every tag closes in order, attributes are quoted, one
-- root. Returns the elements as { name, attrs, parent } or nil and an error.
local function parseXml(text)
    text = text:gsub("^\239\187\191", "")
    local elements, stack, roots = {}, {}, 0
    local pos = 1
    while true do
        local open = text:find("<", pos, true)
        if open == nil then
            break
        end
        local close
        if text:sub(open, open + 3) == "<!--" then
            local _, finish = text:find("-->", open + 4, true)
            close = finish
        elseif text:sub(open, open + 8) == "<![CDATA[" then
            local _, finish = text:find("]]>", open + 9, true)
            close = finish
        elseif text:sub(open, open + 1) == "<?" then
            local _, finish = text:find("?>", open + 2, true)
            close = finish
        else
            close = text:find(">", open, true)
            if close == nil then
                return nil, "unclosed tag at " .. open
            end
            local tag = text:sub(open + 1, close - 1)
            if tag:sub(1, 1) == "/" then
                local name = tag:match("^/([%w_:%.%-]+)%s*$")
                local top = table.remove(stack)
                if name == nil or top == nil or top.name ~= name then
                    return nil, "mismatched </" .. tostring(name) .. "> at " .. open
                end
            else
                local selfClosing = tag:sub(-1) == "/"
                if selfClosing then
                    tag = tag:sub(1, -2)
                end
                local name, rest = tag:match("^([%w_:%.%-]+)(.*)$")
                if name == nil then
                    return nil, "bad tag at " .. open
                end
                local attrs = {}
                local leftover = rest:gsub('%s+([%w_:%.%-]+)%s*=%s*"([^"]*)"', function(key, value)
                    attrs[key] = value
                    return ""
                end)
                if leftover:match("%S") then
                    return nil, "bad attributes in <" .. name .. ">: " .. leftover
                end
                local element = { name = name, attrs = attrs, parent = stack[#stack] }
                elements[#elements + 1] = element
                if element.parent == nil then
                    roots = roots + 1
                end
                if not selfClosing then
                    stack[#stack + 1] = element
                end
            end
        end
        if close == nil then
            return nil, "unterminated section at " .. open
        end
        pos = close + 1
    end
    if #stack > 0 then
        return nil, "unclosed <" .. stack[#stack].name .. ">"
    end
    if roots ~= 1 then
        return nil, "expected one root element, found " .. roots
    end
    return elements
end

local function named(elements, name, parentName)
    local found = {}
    for _, element in ipairs(elements) do
        if
            element.name == name
            and (parentName == nil or (element.parent and element.parent.name == parentName))
        then
            found[#found + 1] = element
        end
    end
    return found
end

local function load(path)
    local elements, err = parseXml(assert(readFile(path), "missing " .. path))
    assert(elements, path .. ": " .. tostring(err))
    return elements
end

describe("the mod package", function()
    local modDesc, l10n

    before_each(function()
        Load.groups({ "core", "engine" })
        modDesc = load(ROOT .. "modDesc.xml")
        l10n = load(ROOT .. "l10n/l10n_en.xml")
    end)

    it("has a well-formed modDesc.xml and l10n file", function()
        assert.equals("modDesc", modDesc[1].name)
        assert.equals("l10n", l10n[1].name)
    end)

    it("rejects a malformed file", function()
        assert.is_nil(parseXml("<a><b></a></b>"))
        assert.is_nil(parseXml("<a x=1/>"))
        assert.is_nil(parseXml("<a/><b/>"))
    end)

    it("loads only src/main.lua and points at the icon and the l10n files", function()
        local files = named(modDesc, "sourceFile", "extraSourceFiles")
        assert.equals(1, #files)
        assert.equals("src/main.lua", files[1].attrs.filename)
        assert.equals("l10n/l10n", named(modDesc, "l10n")[1].attrs.filenamePrefix)
        assert.equals(tostring(Taca.DESC_VERSION), modDesc[1].attrs.descVersion)
        assert.equals("false", named(modDesc, "multiplayer")[1].attrs.supported)
    end)

    it("declares exactly the actions the input adapter registers, each with a name", function()
        local texts = {}
        for _, text in ipairs(named(l10n, "text", "texts")) do
            texts[text.attrs.name] = text.attrs.text
        end
        local declared = {}
        for _, action in ipairs(named(modDesc, "action", "actions")) do
            declared[#declared + 1] = action.attrs.name
            assert.is_nil(action.attrs.category, action.attrs.name .. " must be global")
            local label = texts["input_" .. action.attrs.name]
            assert.is_truthy(label and label ~= "", "no l10n name for " .. action.attrs.name)
        end
        local known = {}
        for _, entry in ipairs(Taca.InputAdapter.ACTIONS) do
            known[#known + 1] = entry.action
        end
        table.sort(declared)
        table.sort(known)
        assert.same(known, declared)
    end)

    it("binds only declared actions, each to one single button (no chords)", function()
        local declared = {}
        for _, action in ipairs(named(modDesc, "action", "actions")) do
            declared[action.attrs.name] = true
        end
        for _, binding in ipairs(named(modDesc, "binding", "actionBinding")) do
            local action = binding.parent.attrs.action
            assert.is_true(declared[action] == true, action .. " is not declared")
            assert.equals("KB_MOUSE_DEFAULT", binding.attrs.device)
            assert.is_nil(binding.attrs.input:find("%s"), action .. " is a chord")
        end
    end)

    it("puts every default binding on the mouse, with names a shipped mod uses", function()
        -- docs/engine/control.md "modDesc binding syntax, mouse buttons"
        local evidenced = {
            MOUSE_BUTTON_RIGHT = true,
            MOUSE_BUTTON_MIDDLE = true,
            MOUSE_BUTTON_X1 = true,
        }
        local bound = {}
        for _, binding in ipairs(named(modDesc, "binding", "actionBinding")) do
            local input = binding.attrs.input
            assert.is_true(evidenced[input] == true, input .. " has no evidence")
            assert.is_nil(bound[input], input .. " is bound twice")
            bound[input] = binding.parent.attrs.action
        end
        assert.equals("TACA_LOOK", bound.MOUSE_BUTTON_RIGHT)
        assert.equals("TACA_WHEEL", bound.MOUSE_BUTTON_MIDDLE)
        assert.equals("TACA_BOARD", bound.MOUSE_BUTTON_X1)
    end)

    it("has every manifest file on disk", function()
        for _, group in ipairs(Taca.MANIFEST_ORDER) do
            for _, path in ipairs(Taca.MANIFEST[group]) do
                assert.is_truthy(readFile(ROOT .. path), "missing " .. path)
            end
        end
    end)

    describe("main.lua", function()
        before_each(function()
            FakeEngine.install()
            Shell.install()
        end)

        after_each(FakeEngine.uninstall)

        it("loads the whole manifest with the game's source and registers the listener", function()
            local sourced = {}
            FakeEngine.define("g_currentModDirectory", ROOT)
            FakeEngine.define("g_currentModName", "FS25_Taca")
            FakeEngine.define("source", function(path)
                sourced[#sourced + 1] = path
                dofile(path)
            end)
            _G.Taca = nil
            dofile(ROOT .. "src/main.lua")

            local expected = { ROOT .. "src/manifest.lua" }
            for _, group in ipairs(Taca.MANIFEST_ORDER) do
                for _, path in ipairs(Taca.MANIFEST[group]) do
                    expected[#expected + 1] = ROOT .. path
                end
            end
            assert.same(expected, sourced)
            assert.equals(ROOT, Taca.MOD_DIRECTORY)
            assert.equals("FS25_Taca", Taca.MOD_NAME)
            assert.equals("0.1.0.0", Taca.MOD_VERSION)
            assert.same({ Taca.Mod.listener }, Shell.listeners)
        end)
    end)
end)
