-- Guarded calls for the adapter boundary. A game patch that removes a function should
-- degrade one feature and log once, not throw every frame.

local Safe = {}

local reported = {}

-- Safe.call(tag, fn, ...) -> ok, results...
-- `tag` names the call site; a failure for a given tag is logged only the first time.
function Safe.call(tag, fn, ...)
    if type(fn) ~= "function" then
        if not reported[tag] then
            reported[tag] = true
            Taca.Log.warn("%s: function missing", tostring(tag))
        end
        return false, "missing"
    end
    local results = { pcall(fn, ...) }
    if not results[1] then
        if not reported[tag] then
            reported[tag] = true
            Taca.Log.warn("%s: %s", tostring(tag), tostring(results[2]))
        end
        return false, results[2]
    end
    return unpack(results, 1, table.maxn(results))
end

-- Tags that have failed since load, sorted. Shown in the self-test block and state dump.
function Safe.failures()
    return Taca.Util.sortedKeys(reported)
end

function Safe.reset()
    reported = {}
end

Taca.Safe = Safe
