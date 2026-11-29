-- What the player can say for each command (SPK-4). The vocabulary is English whatever
-- language Taca's screens are in, because the speech hub's recogniser has no Irish. A command
-- with no entry cannot be run by voice: that is every command that needs an argument, and the
-- two voice commands themselves. A phrase is lower case with no punctuation and belongs to one
-- command only; the companion matches what it heard against these and nothing else.

local Phrases = {}

-- The language the phrases are in, which the companion asks the speech hub for.
Phrases.LANGUAGE = "en"

-- command id -> { "phrase", ... }; filled by strings/EnPhrases.lua.
Phrases.LIST = {}

-- The phrases for a command; empty when it has none.
function Phrases.of(commandId)
    return Phrases.LIST[commandId] or {}
end

Taca.Phrases = Phrases
