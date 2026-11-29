-- Short notices for anything that changes without the player acting (BRD-8). Each has an icon,
-- short text and a sound cue. A few show at once; the rest wait, urgent ones first. Time is
-- always passed in, never read.

local Toasts = {}
Toasts.__index = Toasts

function Toasts.new(options)
    local self = setmetatable({}, Toasts)
    self.maxVisible = (options and options.maxVisible) or 3
    self.durationMs = (options and options.durationMs) or 6000
    self.urgentMs = (options and options.urgentMs) or 10000
    self.capacity = (options and options.capacity) or 20
    self.shown = {}
    self.queue = {}
    self.latest = nil
    self.listeners = {}
    self.sequence = 0
    return self
end

local function hasKey(list, key)
    for index = 1, #list do
        if list[index].key == key then
            return index
        end
    end
    return nil
end

-- Queues a notice. Returns false when it is dropped: its key is already showing or waiting,
-- or the queue is full of urgent notices. A full queue makes room by discarding the oldest
-- non-urgent one, so an urgent notice is never lost to a routine one.
function Toasts:push(spec, nowMs)
    local key = spec.key
    if key ~= nil and (hasKey(self.shown, key) or hasKey(self.queue, key)) then
        return false
    end
    if #self.queue >= self.capacity then
        local victim = nil
        for index = 1, #self.queue do
            if not self.queue[index].urgent then
                victim = index
                break
            end
        end
        if victim == nil then
            return false
        end
        table.remove(self.queue, victim)
    end
    self.sequence = self.sequence + 1
    local urgent = spec.urgent == true
    self.queue[#self.queue + 1] = {
        key = key,
        icon = spec.icon,
        stringId = spec.stringId,
        args = spec.args,
        urgent = urgent,
        cue = spec.cue or (urgent and "urgent" or "notice"),
        queuedMs = nowMs,
        sequence = self.sequence,
    }
    return true
end

-- The next waiting notice: urgent first, then the oldest.
local function nextIndex(queue)
    local best = nil
    for index = 1, #queue do
        local candidate = queue[index]
        local current = best and queue[best]
        if
            current == nil
            or (candidate.urgent and not current.urgent)
            or (candidate.urgent == current.urgent and candidate.sequence < current.sequence)
        then
            best = index
        end
    end
    return best
end

function Toasts:show(toast, nowMs)
    toast.shownMs = nowMs
    toast.expiresMs = nowMs + (toast.urgent and self.urgentMs or self.durationMs)
    self.shown[#self.shown + 1] = toast
    self.latest = toast
    for index = 1, #self.listeners do
        local ok, problem = pcall(self.listeners[index], toast)
        if not ok then
            Taca.Log.error("toast listener threw: %s", tostring(problem))
        end
    end
end

-- Expires old notices, then promotes waiting ones into the free places.
function Toasts:update(nowMs)
    local kept = {}
    for index = 1, #self.shown do
        if nowMs < self.shown[index].expiresMs then
            kept[#kept + 1] = self.shown[index]
        end
    end
    self.shown = kept
    while #self.shown < self.maxVisible and #self.queue > 0 do
        local index = nextIndex(self.queue)
        self:show(table.remove(self.queue, index), nowMs)
    end
end

-- Oldest shown first, a stable order so notices do not jump about.
function Toasts:visible()
    local out = {}
    for index = 1, #self.shown do
        out[index] = self.shown[index]
    end
    return out
end

function Toasts:pending()
    return #self.queue
end

function Toasts:dismiss(key)
    if key == nil then
        return
    end
    local shownAt = hasKey(self.shown, key)
    if shownAt then
        table.remove(self.shown, shownAt)
    end
    local queuedAt = hasKey(self.queue, key)
    if queuedAt then
        table.remove(self.queue, queuedAt)
    end
end

function Toasts:clear()
    self.shown = {}
    self.queue = {}
    self.latest = nil
end

function Toasts:onShow(fn)
    self.listeners[#self.listeners + 1] = fn
end

-- The most recently shown notice, kept after it expires so "Say again" can repeat it.
function Toasts:last()
    return self.latest
end

Taca.Toasts = Toasts
