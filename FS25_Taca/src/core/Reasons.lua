-- Reason codes: why a command or a port call did not happen. Each maps to a plain-language
-- string through Strings id "reason.<code>" (CMD-3).

local Reasons = {}

local LIST = {
    "unknown_command",
    "wrong_context",
    "too_soon",
    "no_vehicle",
    "no_tool",
    "not_supported",
    "already",
    "blocked",
    "engine_off",
    "worker_active",
    "no_worker",
    "assist_unavailable",
    "nothing_in_range",
    "not_owned",
    "not_found",
    "busy",
    "timeout",
    "failed",
    "engine_error",
    "no_field",
    "no_job",
    "empty",
    "full",
    "paused",
    "not_ready",
    "disabled",
    "nothing_said",
}

Reasons.LIST = LIST
Reasons.CODES = {}
for index = 1, #LIST do
    Reasons.CODES[LIST[index]] = true
end

function Reasons.isCode(code)
    return Reasons.CODES[code] == true
end

function Reasons.stringId(code)
    if Reasons.CODES[code] then
        return "reason." .. code
    end
    return "reason.failed"
end

Taca.Reasons = Reasons
