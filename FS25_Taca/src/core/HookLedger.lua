-- Records every function the mod replaces so each can be undone on unload (D10). Hooks
-- stack across savegame reloads if they are not removed (R§3.4).
--
-- The ledger works on any table and key, so it is pure and unit-tested. Other mods may hook
-- the same function after us; restoring the original over their wrapper would drop their
-- hook. So `restoreAll` puts the original back only where our wrapper is still on top, and
-- otherwise switches our wrapper to pass straight through.

local HookLedger = {}
HookLedger.__index = HookLedger

function HookLedger.new()
    return setmetatable({ entries = {} }, HookLedger)
end

-- Replace owner[key]. `replacement(original, ...)` receives the function it replaced.
-- `name` is what the self-test block prints. Returns false if owner[key] is not a function.
function HookLedger:overwrite(owner, key, name, replacement)
    local original = owner[key]
    if type(original) ~= "function" then
        return false
    end
    local entry = { owner = owner, key = key, name = name, original = original, active = true }
    entry.wrapper = function(...)
        if entry.active then
            return replacement(original, ...)
        end
        return original(...)
    end
    owner[key] = entry.wrapper
    self.entries[#self.entries + 1] = entry
    return true
end

-- Run `extra` after the original, passing the same arguments. Return values are the original's.
function HookLedger:append(owner, key, name, extra)
    return self:overwrite(owner, key, name, function(original, ...)
        local results = { original(...) }
        extra(...)
        return unpack(results, 1, table.maxn(results))
    end)
end

-- Run `extra` before the original.
function HookLedger:prepend(owner, key, name, extra)
    return self:overwrite(owner, key, name, function(original, ...)
        extra(...)
        return original(...)
    end)
end

function HookLedger:count()
    local active = 0
    for index = 1, #self.entries do
        if self.entries[index].active then
            active = active + 1
        end
    end
    return active
end

function HookLedger:names()
    local names = {}
    for index = 1, #self.entries do
        if self.entries[index].active then
            names[#names + 1] = self.entries[index].name
        end
    end
    return names
end

-- Undo every hook, newest first. Returns how many were fully removed and how many were left
-- in place as pass-through because another hook sits on top.
function HookLedger:restoreAll()
    local removed, bypassed = 0, 0
    for index = #self.entries, 1, -1 do
        local entry = self.entries[index]
        if entry.active then
            entry.active = false
            if entry.owner[entry.key] == entry.wrapper then
                entry.owner[entry.key] = entry.original
                removed = removed + 1
            else
                bypassed = bypassed + 1
            end
        end
    end
    self.entries = {}
    return removed, bypassed
end

Taca.HookLedger = HookLedger
