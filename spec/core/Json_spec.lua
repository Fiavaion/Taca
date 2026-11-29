local Load = require("spec.support.load")

describe("Json", function()
    local encode

    before_each(function()
        Load.core()
        encode = Taca.Json.encode
    end)

    describe("scalars", function()
        it("encodes nil and booleans", function()
            assert.equals("null", encode(nil))
            assert.equals("true", encode(true))
            assert.equals("false", encode(false))
        end)

        it("encodes integers without a decimal point", function()
            assert.equals("0", encode(0))
            assert.equals("7", encode(7))
            assert.equals("-3", encode(-3))
            assert.equals("5", encode(5.0))
            assert.equals("1000000000000000", encode(1e15))
            assert.equals("-123456789012", encode(-123456789012))
        end)

        it("encodes other numbers with up to six decimals and no trailing zeros", function()
            assert.equals("1.5", encode(1.5))
            assert.equals("-2.25", encode(-2.25))
            assert.equals("123.456", encode(123.456))
            assert.equals("0.3", encode(0.1 + 0.2))
            assert.equals("0.333333", encode(1 / 3))
            assert.equals("0.000001", encode(0.000001))
            assert.equals("100.5", encode(100.5))
        end)

        it("never uses an exponent below 1e15", function()
            assert.equals("0.000012", encode(0.000012))
            assert.equals("999999999999999", encode(999999999999999))
        end)

        it("encodes a value that rounds to zero as plain 0", function()
            assert.equals("0", encode(0.0000001))
            assert.equals("0", encode(-0.0000001))
            assert.equals("0", encode(-0.0))
        end)

        it("encodes NaN and infinities as null", function()
            assert.equals("null", encode(0 / 0))
            assert.equals("null", encode(math.huge))
            assert.equals("null", encode(-math.huge))
        end)

        it("encodes functions and userdata as null", function()
            assert.equals("null", encode(function() end))
            assert.equals("null", encode(io.stdout))
        end)
    end)

    describe("strings", function()
        it("quotes plain text", function()
            assert.equals('"abc"', encode("abc"))
            assert.equals('""', encode(""))
        end)

        it("escapes quote, backslash and the named control characters", function()
            assert.equals([["a\"b"]], encode('a"b'))
            assert.equals([["a\\b"]], encode("a\\b"))
            assert.equals([["a\nb"]], encode("a\nb"))
            assert.equals([["a\rb"]], encode("a\rb"))
            assert.equals([["a\tb"]], encode("a\tb"))
        end)

        it("escapes other control characters below 0x20 as \\u00XX", function()
            assert.equals([["\u0001"]], encode("\1"))
            assert.equals([["\u0000"]], encode("\0"))
            assert.equals([["\u001f"]], encode("\31"))
            assert.equals([["\u0008"]], encode("\8"))
        end)

        it("passes other bytes through unchanged, including UTF-8 and DEL", function()
            assert.equals('"Sl\195\161inte, F\195\173or"', encode("Sl\195\161inte, F\195\173or"))
            assert.equals('"a\127b"', encode("a\127b"))
            assert.equals('" /~"', encode(" /~"))
        end)
    end)

    describe("tables", function()
        it("encodes an empty table as an object", function()
            assert.equals("{}", encode({}))
        end)

        it("encodes a marked empty table as an array, with no marker in the output", function()
            local list = Taca.Json.array()
            assert.equals("[]", encode(list))
            assert.is_nil(next(list))
            assert.equals('{"items":[]}', encode({ items = Taca.Json.array() }))
        end)

        it("encodes a marked table that gains items as a normal array", function()
            local list = Taca.Json.array()
            list[1] = "a"
            list[2] = "b"
            assert.equals('["a","b"]', encode(list))
        end)

        it("encodes keys 1..n as an array in index order", function()
            assert.equals("[1,2,3]", encode({ 1, 2, 3 }))
            assert.equals('["a",true,null]', encode({ "a", true, function() end }))
            assert.equals("[[1,2],[3]]", encode({ { 1, 2 }, { 3 } }))
        end)

        it("sorts object keys", function()
            assert.equals('{"a":2,"b":1,"c":3}', encode({ c = 3, a = 2, b = 1 }))
            assert.equals('{"B":1,"a":2}', encode({ a = 2, B = 1 }))
        end)

        it("gives the same text whatever order the keys were inserted in", function()
            local first = {}
            local second = {}
            for _, key in ipairs({ "x", "y", "z", "w", "v" }) do
                first[key] = key
            end
            for _, key in ipairs({ "v", "w", "z", "y", "x" }) do
                second[key] = key
            end
            assert.equals(encode(first), encode(second))
            assert.equals('{"v":"v","w":"w","x":"x","y":"y","z":"z"}', encode(first))
        end)

        it("treats a sparse array as an object with string keys", function()
            assert.equals('{"1":"a","3":"c"}', encode({ [1] = "a", [3] = "c" }))
            assert.equals('{"2":"b"}', encode({ [2] = "b" }))
        end)

        it("treats mixed keys as an object", function()
            assert.equals('{"1":1,"2":2,"x":3}', encode({ 1, 2, x = 3 }))
        end)

        it("converts a non-string, non-array key with tostring", function()
            assert.equals('{"true":1}', encode({ [true] = 1 }))
            assert.equals('{"1.5":"v"}', encode({ [1.5] = "v" }))
        end)

        it("encodes nested structures", function()
            local value = {
                name = "Fendt 942",
                tools = { { id = "a", on = true }, { id = "b", on = false } },
                pos = { x = 1.5, y = 0 },
                none = Taca.Json.array(),
            }
            assert.equals(
                '{"name":"Fendt 942","none":[],"pos":{"x":1.5,"y":0},'
                    .. '"tools":[{"id":"a","on":true},{"id":"b","on":false}]}',
                encode(value)
            )
        end)

        it("encodes a function value inside an object as null and keeps the key", function()
            assert.equals('{"f":null,"n":1}', encode({ f = function() end, n = 1 }))
        end)

        it("escapes keys", function()
            assert.equals('{"a\\"b":1}', encode({ ['a"b'] = 1 }))
        end)
    end)

    describe("cycles and depth", function()
        it("encodes the table that closes a cycle as null", function()
            local loop = { name = "x" }
            loop.self = loop
            assert.equals('{"name":"x","self":null}', encode(loop))
        end)

        it("handles a cycle through an array", function()
            local list = { 1 }
            list[2] = list
            assert.equals("[1,null]", encode(list))
        end)

        it("handles a cycle two tables long", function()
            local a = {}
            local b = { a = a }
            a.b = b
            assert.equals('{"b":{"a":null}}', encode(a))
        end)

        it("encodes a table shared twice without a cycle in full both times", function()
            local shared = { 1 }
            assert.equals('{"a":[1],"b":[1]}', encode({ a = shared, b = shared }))
        end)

        it("encodes 32 levels of nesting in full", function()
            local value = 7
            for _ = 1, 32 do
                value = { value }
            end
            assert.equals(string.rep("[", 32) .. "7" .. string.rep("]", 32), encode(value))
        end)

        it("encodes the table at level 33 as null", function()
            local value = 7
            for _ = 1, 33 do
                value = { value }
            end
            assert.equals(string.rep("[", 32) .. "null" .. string.rep("]", 32), encode(value))
        end)

        it("stops a very deep structure without recursing forever", function()
            local value = {}
            local node = value
            for _ = 1, 5000 do
                node.next = {}
                node = node.next
            end
            local text = encode(value)
            assert.is_truthy(text:find("null", 1, true))
        end)
    end)

    describe("encodeLine", function()
        it("is encode plus a newline", function()
            assert.equals('{"a":1}\n', Taca.Json.encodeLine({ a = 1 }))
            assert.equals("null\n", Taca.Json.encodeLine(nil))
        end)
    end)
end)
