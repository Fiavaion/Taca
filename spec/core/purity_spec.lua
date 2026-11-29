-- D6: src/core is plain Lua with no engine globals. Each core file is loaded in an
-- environment that exposes only the Lua 5.1 ∩ Luau standard library and `Taca`; reading or
-- writing any other global is an error.

local Load = require("spec.support.load")

local ALLOWED = {
    "assert",
    "error",
    "getmetatable",
    "ipairs",
    "math",
    "next",
    "pairs",
    "pcall",
    "rawequal",
    "rawget",
    "rawset",
    "select",
    "setmetatable",
    "string",
    "table",
    "tonumber",
    "tostring",
    "type",
    "unpack",
}

local function sandbox(taca)
    local env = { Taca = taca }
    for index = 1, #ALLOWED do
        env[ALLOWED[index]] = _G[ALLOWED[index]]
    end
    return setmetatable(env, {
        __index = function(_, key)
            error("core code read the global '" .. tostring(key) .. "'", 2)
        end,
        __newindex = function(_, key)
            error("core code wrote the global '" .. tostring(key) .. "'", 2)
        end,
    })
end

describe("core purity", function()
    it("loads every core file using only the standard library and Taca", function()
        Load.fresh()
        local env = sandbox(Taca)
        local files = Taca.MANIFEST.core
        assert.is_true(#files > 0)
        for index = 1, #files do
            local chunk = assert(loadfile(Load.ROOT .. files[index]))
            setfenv(chunk, env)
            local ok, problem = pcall(chunk)
            assert.is_true(ok, files[index] .. ": " .. tostring(problem))
        end
    end)

    it("does not use library functions the game sandbox lacks", function()
        Load.fresh()
        local banned = {
            "%f[%a_]os%.",
            "%f[%a_]io%.",
            "%f[%a_]require%s*%(",
            "%f[%a_]loadstring",
            "%f[%a_]setfenv",
            "%f[%a_]getfenv",
            "%f[%a_]coroutine%.",
            "%f[%a_]debug%.",
            "table%.move",
            "table%.pack",
            "table%.unpack",
            "%f[%a_]goto%s",
            "%f[%a_]print%s*%(",
        }
        local files = Taca.MANIFEST.core
        for index = 1, #files do
            local handle = assert(io.open(Load.ROOT .. files[index], "r"))
            local text = handle:read("*a")
            handle:close()
            -- comments may mention these words; code may not
            local code = text:gsub("%-%-[^\n]*", "")
            for _, pattern in ipairs(banned) do
                assert.is_nil(code:find(pattern), files[index] .. " uses " .. pattern)
            end
        end
    end)

    -- D6 for the layers above core: they run inside functions the load-time check never
    -- enters, so their text is searched for the game's `g_` globals instead.
    it("names no game global in any file outside src/engine", function()
        Load.fresh()
        local checked = 0
        for _, group in ipairs(Taca.MANIFEST_ORDER) do
            if group ~= "engine" then
                for _, file in ipairs(Taca.MANIFEST[group]) do
                    local handle = assert(io.open(Load.ROOT .. file, "r"))
                    local code = handle:read("*a"):gsub("%-%-[^\n]*", "")
                    handle:close()
                    local found = code:match("%f[%w_]g_%a[%w_]*")
                    assert.is_nil(found, file .. " names " .. tostring(found))
                    checked = checked + 1
                end
            end
        end
        assert.is_true(checked > 40)
    end)
end)
