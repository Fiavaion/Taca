-- The bridge port: a named pipe the mod writes to, and files in
-- modSettings/FS25_Taca/bridge/ (docs/PROTOCOL.md §2). The sandbox can write a file with
-- io.open(path, "w") but can only read through the engine XML API, which is why the two
-- files the companion writes are XML (shell-ui.md section F). Port group `bridge`
-- (docs/ARCHITECTURE.md §5).

local BridgeAdapter = {}

BridgeAdapter.PIPE = "\\\\.\\pipe\\FS25_Taca"
BridgeAdapter.SESSION_FILE = "session.xml"
BridgeAdapter.COMMAND_FILE = "command.xml"

-- The files the mod may write, so a caller can never name another path.
local WRITABLE = { ["state.json"] = true, ["commands.json"] = true }

-- More `arg` elements than any command takes; the count stops a broken file running on.
local MAX_ARGS = 16

-- `deps.open(path, mode)` stands in for io.open in specs.
function BridgeAdapter.new(engine, deps)
    local open = deps and deps.open
    local pipe = nil
    local folder = nil

    local function opener()
        if open ~= nil then
            return open
        end
        return type(io) == "table" and io.open or nil
    end

    local bridge = {}

    -- The folder, with a trailing slash. Nil when the profile path is unknown. The
    -- companion creates it: the mod writes there only once a companion is present
    -- (PROTOCOL.md §3), and by then its session file is already in the folder.
    function bridge.dir()
        if folder == nil then
            local settings = engine:settingsDir()
            if settings == nil then
                return nil
            end
            folder = settings .. "bridge/"
        end
        return folder
    end

    -- shell-ui.md: fileExists and deleteFile
    local function exists(path)
        if type(fileExists) ~= "function" then
            return false
        end
        local ok, there = Taca.Safe.call("fileExists", fileExists, path)
        return ok and there == true
    end

    local function remove(path)
        if type(deleteFile) == "function" then
            Taca.Safe.call("deleteFile", deleteFile, path)
        end
    end

    -- state.md: XMLFile class (loadIfExists, getString, delete). The existence check comes
    -- first because it is the cheap one: with no companion this is all that ever runs.
    -- `read(get)` builds the result from attribute strings; nil when there is no file or it
    -- cannot be read.
    local function readXml(name, read)
        local dir = bridge.dir()
        if dir == nil or not exists(dir .. name) then
            return nil
        end
        if type(XMLFile) ~= "table" or type(XMLFile.loadIfExists) ~= "function" then
            return nil
        end
        local loaded, xml =
            Taca.Safe.call("XMLFile.loadIfExists", XMLFile.loadIfExists, "tacaBridge", dir .. name)
        if not loaded or xml == nil then
            return nil
        end
        local ok, result = Taca.Safe.call("bridge.read", read, function(key)
            return xml:getString(key)
        end)
        engine:call(xml, "delete")
        if ok then
            return result
        end
        return nil
    end

    -- { id, beat, protocol } as the companion wrote them, or nil when it has written none.
    function bridge.readSession()
        local session = readXml(BridgeAdapter.SESSION_FILE, function(get)
            return {
                id = get("session#id"),
                beat = get("session#beat"),
                protocol = get("session#protocol"),
            }
        end)
        if session == nil or type(session.id) ~= "string" then
            return nil
        end
        return session
    end

    -- The waiting command as attribute strings, { id, req, name, source, args = { { key,
    -- type, value } } }, or nil when none waits. The file is deleted once read, readable or
    -- not, so the companion's next rename lands at once (shell-ui.md: File polling).
    function bridge.readCommand()
        local dir = bridge.dir()
        if dir == nil or not exists(dir .. BridgeAdapter.COMMAND_FILE) then
            return nil
        end
        local command = readXml(BridgeAdapter.COMMAND_FILE, function(get)
            local raw = {
                id = get("command#id"),
                req = get("command#req"),
                name = get("command#name"),
                source = get("command#source"),
                args = {},
            }
            for index = 0, MAX_ARGS - 1 do
                local base = "command.arg(" .. index .. ")"
                local key = get(base .. "#key")
                if key == nil then
                    break
                end
                raw.args[#raw.args + 1] =
                    { key = key, type = get(base .. "#type"), value = get(base .. "#value") }
            end
            return raw
        end)
        remove(dir .. BridgeAdapter.COMMAND_FILE)
        return command
    end

    function bridge.clearCommand()
        local dir = bridge.dir()
        if dir ~= nil and exists(dir .. BridgeAdapter.COMMAND_FILE) then
            remove(dir .. BridgeAdapter.COMMAND_FILE)
        end
        return true
    end

    function bridge.closePipe()
        if pipe ~= nil then
            pcall(pipe.close, pipe)
            pipe = nil
        end
        return true
    end

    -- shell-ui.md: Named pipe write. The companion hosts the pipe; with none running the
    -- open simply gives no handle.
    function bridge.openPipe()
        bridge.closePipe()
        local openFile = opener()
        if openFile == nil then
            return false, "not_supported"
        end
        local ok, handle = Taca.Safe.call("bridge.pipe", openFile, BridgeAdapter.PIPE, "w")
        if not ok or handle == nil then
            return false, "failed"
        end
        pipe = handle
        return true
    end

    -- shell-ui.md: Named pipe write (write and flush inside pcall). A companion closing
    -- mid-write is normal, so the error is not reported; the handle is dropped.
    function bridge.writePipe(line)
        if pipe == nil then
            return false, "failed"
        end
        local handle = pipe
        local ok = pcall(function()
            handle:write(line)
            handle:flush()
        end)
        if not ok then
            bridge.closePipe()
            return false, "failed"
        end
        return true
    end

    -- state.md: Writable locations and the Lua sandbox (io.open(path, "w")). The write is
    -- not atomic; PROTOCOL.md §4 tells readers to try again after a parse error.
    function bridge.writeFile(name, text)
        local dir = bridge.dir()
        local openFile = opener()
        if not WRITABLE[name] or dir == nil then
            return false, "failed"
        end
        if openFile == nil then
            return false, "not_supported"
        end
        local ok, handle = Taca.Safe.call("bridge.file", openFile, dir .. name, "w")
        if not ok or handle == nil then
            return false, "failed"
        end
        -- closed on its own, so a write that throws does not leave the file open
        local wrote = Taca.Safe.call("bridge.file.write", handle.write, handle, text)
        local closed = Taca.Safe.call("bridge.file.close", handle.close, handle)
        if not (wrote and closed) then
            return false, "failed"
        end
        return true
    end

    return { bridge = bridge }, { stop = bridge.closePipe }
end

Taca.BridgeAdapter = BridgeAdapter
