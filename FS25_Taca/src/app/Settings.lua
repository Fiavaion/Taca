-- The live settings (CFG-1, CFG-2): values from the schema, kept in the user's settings file.
-- Every value is one of the schema's choices, so nothing downstream has to range-check.

local Settings = {}
Settings.__index = Settings

function Settings.new(storage)
    local self = setmetatable({}, Settings)
    self.storage = storage
    self.values = Taca.SettingsSchema.defaults()
    self.listeners = {}
    return self
end

-- Unknown keys and bad values in the file fall back to the defaults.
function Settings:load()
    self.values = Taca.SettingsSchema.coerce(self.storage.loadSettings() or {})
end

function Settings:get(key)
    return self.values[key]
end

function Settings:all()
    return Taca.Util.copy(self.values)
end

function Settings:onChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

-- Returns ok, reason. A change is saved at once, so nothing is lost if the game closes.
function Settings:set(key, value)
    local def = Taca.SettingsSchema.get(key)
    if def == nil then
        return false, "not_found"
    end
    if Taca.Util.indexOf(def.choices, value) == nil then
        return false, "failed"
    end
    if self.values[key] == value then
        return false, "already"
    end
    self.values[key] = value
    self.storage.saveSettings(self:all())
    for index = 1, #self.listeners do
        Taca.Safe.call("settings.listener", self.listeners[index], key, value)
    end
    return true
end

Taca.Settings = Settings
