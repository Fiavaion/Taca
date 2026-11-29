-- Stand-ins for the drawing, sound, XML and path globals of docs/engine/shell-ui.md (B, E)
-- and docs/engine/state.md (E). Each implements what its ledger entry says, with the
-- ledger's argument order and the game's normalised bottom-left coordinates.
--
--   local io = Shellio.install(FakeEngine, { aspect = 16 / 9 })

local Shellio = {}

local ALIGN = { LEFT = 1, CENTER = 2, RIGHT = 3 }
local VERTICAL = { BASELINE = 10, MIDDLE = 11, TOP = 12, BOTTOM = 13 }

local function defaultText()
    return {
        bold = false,
        align = ALIGN.LEFT,
        vertical = VERTICAL.BASELINE,
        colour = { 1, 1, 1, 1 },
    }
end

local function copyMap(source)
    local out = {}
    for key, value in pairs(source) do
        out[key] = value
    end
    return out
end

-- Returns the recorder: `calls` (every drawing call in order), `text` (current text state),
-- `overlays`, `files` (XML files by path), `folders`, `samples`, `liveXml`.
function Shellio.install(FakeEngine, opts)
    opts = opts or {}
    local rec = {
        calls = {},
        text = defaultText(),
        overlays = {},
        nextOverlay = 100,
        loadable = {},
        files = {},
        folders = {},
        deleted = {},
        loads = 0,
        played = {},
        liveXml = 0,
        saveFn = nil,
        saves = 0,
    }

    local function record(name, ...)
        rec.calls[#rec.calls + 1] = { name = name, ... }
    end

    -- shell-ui.md: Screen metrics globals
    rec.aspect = opts.aspect or (16 / 9)
    FakeEngine.define("g_screenAspectRatio", rec.aspect)

    -- shell-ui.md: drawFilledRect (x, y bottom-left, width, height, r, g, b, a)
    FakeEngine.define("drawFilledRect", function(x, y, w, h, r, g, b, a)
        record("drawFilledRect", x, y, w, h, r, g, b, a)
    end)

    -- shell-ui.md: createImageOverlay (0 when the file does not load), setOverlayColor,
    -- renderOverlay, Overlay deletion
    FakeEngine.define("createImageOverlay", function(path)
        record("createImageOverlay", path)
        if not rec.loadable[path] then
            return 0
        end
        rec.nextOverlay = rec.nextOverlay + 1
        rec.overlays[rec.nextOverlay] = { path = path, colour = { 1, 1, 1, 1 } }
        return rec.nextOverlay
    end)
    FakeEngine.define("setOverlayColor", function(id, r, g, b, a)
        assert(rec.overlays[id], "setOverlayColor: unknown overlay")
        rec.overlays[id].colour = { r, g, b, a }
        record("setOverlayColor", id, r, g, b, a)
    end)
    FakeEngine.define("renderOverlay", function(id, x, y, w, h)
        assert(rec.overlays[id], "renderOverlay: unknown overlay")
        record("renderOverlay", id, x, y, w, h, rec.overlays[id].colour)
    end)
    FakeEngine.define("delete", function(id)
        assert(rec.overlays[id], "delete: unknown overlay")
        rec.overlays[id] = nil
        record("delete", id)
    end)

    -- shell-ui.md: setTextColor / setTextBold, setTextAlignment, setTextVerticalAlignment,
    -- renderText (y is the anchor chosen by the vertical alignment), getTextWidth
    FakeEngine.define("RenderText", {
        ALIGN_LEFT = ALIGN.LEFT,
        ALIGN_CENTER = ALIGN.CENTER,
        ALIGN_RIGHT = ALIGN.RIGHT,
        VERTICAL_ALIGN_BASELINE = VERTICAL.BASELINE,
        VERTICAL_ALIGN_MIDDLE = VERTICAL.MIDDLE,
        VERTICAL_ALIGN_TOP = VERTICAL.TOP,
        VERTICAL_ALIGN_BOTTOM = VERTICAL.BOTTOM,
    })
    FakeEngine.define("setTextColor", function(r, g, b, a)
        rec.text.colour = { r, g, b, a }
    end)
    FakeEngine.define("setTextBold", function(bold)
        assert(type(bold) == "boolean", "setTextBold: boolean expected")
        rec.text.bold = bold
    end)
    FakeEngine.define("setTextAlignment", function(alignment)
        rec.text.align = alignment
    end)
    FakeEngine.define("setTextVerticalAlignment", function(vertical)
        rec.text.vertical = vertical
    end)
    FakeEngine.define("renderText", function(x, y, fontSize, text)
        assert(type(text) == "string", "renderText: string expected")
        rec.calls[#rec.calls + 1] = {
            name = "renderText",
            x = x,
            y = y,
            fontSize = fontSize,
            text = text,
            state = {
                bold = rec.text.bold,
                align = rec.text.align,
                vertical = rec.text.vertical,
                colour = copyMap(rec.text.colour),
            },
        }
    end)
    -- Half an em per character; bold is 20% wider; the result is a fraction of screen width.
    FakeEngine.define("getTextWidth", function(fontSize, text)
        local width = #text * fontSize * 0.5 / rec.aspect
        if rec.text.bold then
            width = width * 1.2
        end
        return width
    end)

    -- shell-ui.md: GuiSoundPlayer cues
    FakeEngine.define("GuiSoundPlayer", {
        SOUND_SAMPLES = {
            CLICK = "click",
            NOTIFICATION = "notification",
            ERROR = "error",
            NONE = "none",
        },
    })
    FakeEngine.extend("g_gui", {
        guiSoundPlayer = {
            playSample = function(_, name)
                rec.played[#rec.played + 1] = name
            end,
        },
    })

    -- state.md: Writable locations (getUserProfileAppPath ends in "/"; createFolder)
    rec.profile = opts.profile or "C:/Profile/FarmingSimulator2025/"
    FakeEngine.define("getUserProfileAppPath", function()
        return rec.profile
    end)
    FakeEngine.define("createFolder", function(path)
        rec.folders[#rec.folders + 1] = path
    end)

    -- state.md: XMLFile class. Attribute paths are "root.child(0)#attr"; nothing reaches the
    -- file until save(); every created or loaded file must be delete()d.
    local XMLFile = {}
    local XmlMt = {}
    XmlMt.__index = XmlMt
    local function open(path, root, attrs)
        rec.liveXml = rec.liveXml + 1
        return setmetatable({ path = path, root = root, attrs = attrs, closed = false }, XmlMt)
    end
    function XMLFile.create(name, path, root)
        assert(type(name) == "string" and type(path) == "string" and type(root) == "string")
        return open(path, root, {})
    end
    function XMLFile.loadIfExists(name, path)
        assert(type(name) == "string" and type(path) == "string")
        rec.loads = rec.loads + 1
        local file = rec.files[path]
        if file == nil then
            return nil
        end
        return open(path, file.root, copyMap(file.attrs))
    end
    function XmlMt:setString(path, value)
        assert(not self.closed, "XMLFile used after delete")
        assert(type(value) == "string", "setString: string expected, got " .. type(value))
        assert(string.find(path, "#", 1, true), "setString: attribute path expected: " .. path)
        assert(string.sub(path, 1, #self.root) == self.root, "path outside root: " .. path)
        self.attrs[path] = value
    end
    function XmlMt:getString(path, default)
        assert(not self.closed, "XMLFile used after delete")
        local value = self.attrs[path]
        if value == nil then
            return default
        end
        return value
    end
    function XmlMt:save()
        assert(not self.closed, "XMLFile used after delete")
        rec.files[self.path] = { root = self.root, attrs = copyMap(self.attrs) }
    end
    function XmlMt:delete()
        assert(not self.closed, "XMLFile deleted twice")
        self.closed = true
        rec.liveXml = rec.liveXml - 1
    end
    FakeEngine.define("XMLFile", XMLFile)

    -- shell-ui.md: fileExists and deleteFile
    FakeEngine.define("fileExists", function(path)
        assert(type(path) == "string")
        return rec.files[path] ~= nil
    end)
    FakeEngine.define("deleteFile", function(path)
        assert(type(path) == "string")
        rec.deleted[#rec.deleted + 1] = path
        rec.files[path] = nil
    end)

    -- state.md: FSBaseMission.saveSavegame hook, Savegame directory. `rec.save()` is the
    -- game saving: the original, then whatever hooks wrapped it.
    local mission = FakeEngine.mission
    rec.isServer = true
    function mission:getIsServer()
        return rec.isServer
    end
    mission.missionInfo = { savegameDirectory = "C:/Profile/FarmingSimulator2025/savegame3" }
    local base = {}
    base.saveSavegame = function()
        rec.saves = rec.saves + 1
    end
    FakeEngine.define("FSBaseMission", base)
    function rec.save()
        FSBaseMission.saveSavegame(mission)
    end

    return rec
end

-- An in-memory io.open: files[path] = text after close.
function Shellio.memoryOpen(store)
    return function(path, mode)
        assert(mode == "w", "only writing is allowed in the sandbox")
        local buffer = {}
        local handle = {}
        function handle:write(text)
            buffer[#buffer + 1] = text
        end
        function handle:close()
            store[path] = table.concat(buffer)
        end
        return handle
    end
end

return Shellio
