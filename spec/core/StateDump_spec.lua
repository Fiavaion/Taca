local Load = require("spec.support.load")

describe("StateDump", function()
    local render

    local function join(lines)
        return table.concat(lines, "\n")
    end

    before_each(function()
        Load.core()
        render = Taca.StateDump.render
    end)

    describe("render", function()
        it("shows a small table with sorted keys and typed values", function()
            assert.equals(
                join({
                    'mode: "drive"',
                    "motorOn: true",
                    "paused: false",
                    "speedKph: 12.5",
                }),
                render({ speedKph = 12.5, mode = "drive", paused = false, motorOn = true })
            )
        end)

        it("indents nested tables by two spaces", function()
            assert.equals(
                join({
                    "vehicle:",
                    '  name: "Fendt 942"',
                    "  pos:",
                    "    x: 1",
                    "    y: 2",
                }),
                render({ vehicle = { name = "Fendt 942", pos = { x = 1, y = 2 } } })
            )
        end)

        it("shows arrays in index order with bracketed indexes", function()
            assert.equals(
                join({
                    "ids:",
                    "  [1]: 30",
                    "  [2]: 4",
                    "  [3]: 100",
                    "tools:",
                    "  [1]:",
                    '    id: "a"',
                    "  [2]:",
                    '    id: "b"',
                }),
                render({
                    tools = { { id = "a" }, { id = "b" } },
                    ids = { 30, 4, 100 },
                })
            )
        end)

        it("shows an empty table inline", function()
            assert.equals("tools: {}", render({ tools = {} }))
            assert.equals("{}", render({}))
        end)

        it("rounds numbers to three decimals and trims zeros", function()
            assert.equals(
                join({ "a: 0", "b: 0.333", "c: 1.5", "d: 2", "e: -0.001", "f: 1000000" }),
                render({ a = 0.0001, b = 1 / 3, c = 1.5, d = 2.0, e = -0.0006, f = 1e6 })
            )
        end)

        it("shows NaN and infinities in fixed words", function()
            assert.equals(
                join({ "a: inf", "b: -inf", "c: nan" }),
                render({ a = math.huge, b = -math.huge, c = 0 / 0 })
            )
        end)

        it("quotes and escapes strings", function()
            assert.equals(
                join({ [[a: "say \"hi\""]], [[b: "line\nbreak"]], [[c: ""]] }),
                render({ a = 'say "hi"', b = "line\nbreak", c = "" })
            )
        end)

        it("shows functions and userdata by name", function()
            assert.equals(
                join({ "f: <function>", "u: <userdata>" }),
                render({ f = function() end, u = io.stdout })
            )
        end)

        it("renders a scalar root on one line", function()
            assert.equals("5", render(5))
            assert.equals('"x"', render("x"))
            assert.equals("nil", render(nil))
            assert.equals("<function>", render(function() end))
        end)

        it("shows a sparse array and non-string keys as sorted bracketed keys", function()
            assert.equals(
                join({ '[1]: "a"', '[3]: "c"', "[true]: 1" }),
                render({ [1] = "a", [3] = "c", [true] = 1 })
            )
        end)

        it("mixes array indexes and names by sorting as text", function()
            assert.equals(join({ "[1]: 1", "[2]: 2", "x: 3" }), render({ 1, 2, x = 3 }))
        end)

        it("puts the title on the first line", function()
            assert.equals("# State\na: 1", render({ a = 1 }, { title = "State" }))
            assert.equals("# Empty\n{}", render({}, { title = "Empty" }))
        end)

        it("is deterministic: same input twice, and key insertion order does not matter", function()
            local first = {}
            local second = {}
            for _, key in ipairs({ "k1", "k2", "k3", "k4", "k5", "k6" }) do
                first[key] = { n = 1, m = 2 }
            end
            for _, key in ipairs({ "k6", "k5", "k4", "k3", "k2", "k1" }) do
                second[key] = { m = 2, n = 1 }
            end
            assert.equals(render(first), render(first))
            assert.equals(render(first), render(second))
        end)

        it("shows the table that closes a cycle as <cycle>", function()
            local loop = { name = "x" }
            loop.self = loop
            assert.equals(join({ 'name: "x"', "self: <cycle>" }), render(loop))
        end)

        it("shows a deeper cycle where it closes, and a repeated shared table in full", function()
            local a = {}
            local b = { a = a }
            a.b = b
            assert.equals(join({ "b:", "  a: <cycle>" }), render(a))

            local shared = { 1 }
            assert.equals(
                join({ "p:", "  [1]: 1", "q:", "  [1]: 1" }),
                render({ p = shared, q = shared })
            )
        end)

        it("stops at the default depth of 8 with <...>", function()
            local value = { leaf = 1 }
            for _ = 1, 8 do
                value = { v = value }
            end
            -- root is depth 1, so nine tables are one too many
            local lines = {}
            for level = 1, 8 do
                lines[#lines + 1] = string.rep("  ", level - 1) .. "v:"
            end
            lines[8] = string.rep("  ", 7) .. "v: <...>"
            assert.equals(join(lines), render(value))
        end)

        it("shows a table exactly at the depth limit in full", function()
            local value = { a = { b = { c = 1 } } }
            assert.equals(join({ "a:", "  b:", "    c: 1" }), render(value, { maxDepth = 3 }))
            assert.equals(join({ "a:", "  b: <...>" }), render(value, { maxDepth = 2 }))
            assert.equals("a: <...>", render(value, { maxDepth = 1 }))
            assert.equals("<...>", render(value, { maxDepth = 0 }))
        end)
    end)

    describe("sections", function()
        it("joins titled blocks with a blank line", function()
            assert.equals(
                join({ "# State", "a: 1", "", "# Jobs", '[1]: "x"', "", "# Empty", "{}" }),
                Taca.StateDump.sections({
                    { "State", { a = 1 } },
                    { "Jobs", { "x" } },
                    { "Empty", {} },
                })
            )
        end)

        it("is empty for no sections", function()
            assert.equals("", Taca.StateDump.sections({}))
        end)
    end)
end)
