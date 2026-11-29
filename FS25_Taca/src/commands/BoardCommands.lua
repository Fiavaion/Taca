-- The Farm Board's card buttons (BRD-2, BRD-3, BRD-10): stop a worker, send one, show a
-- field, hide an attention item. Each takes its target from args, since a card names it.

local BoardCommands = {}

local function present(value)
    return value ~= nil and value ~= ""
end

local function jobRunning(ports, jobId)
    for _, job in ipairs(ports.ai.activeJobs() or {}) do
        if job.jobId == jobId then
            return true
        end
    end
    return false
end

function BoardCommands.register(reg, services)
    reg:register({
        id = "worker.stop",
        group = "board",
        icon = "worker_stop",
        string = "cmd.worker.stop",
        context = "any",
        run = function(_, args, ports)
            if not present(args.jobId) then
                return false, "no_job"
            end
            local ok, reason = ports.ai.stopJob(args.jobId)
            if not ok then
                return false, reason
            end
            -- CMD-4: the job is gone from the game's list, not just asked to go.
            if jobRunning(ports, args.jobId) then
                return false, "failed"
            end
            return true
        end,
    })

    -- BRD-10: not supported until spike S8 passes.
    reg:register({
        id = "worker.send",
        group = "board",
        icon = "worker_send",
        string = "cmd.worker.send",
        context = "any",
        canRun = Taca.StateBuilder.supported("sendWorker"),
        run = function(_, args, ports)
            if not present(args.vehicleId) then
                return false, "not_found"
            end
            if not present(args.fieldId) then
                return false, "no_field"
            end
            return ports.ai.sendToField(args.vehicleId, args.fieldId)
        end,
    })

    reg:register({
        id = "field.show",
        group = "board",
        icon = "field_show",
        string = "cmd.field.show",
        context = "any",
        canRun = Taca.StateBuilder.supported("showField"),
        run = function(_, args, ports)
            if not present(args.fieldId) then
                return false, "no_field"
            end
            return ports.fields.showOnMap(args.fieldId)
        end,
    })

    reg:register({
        id = "board.dismiss",
        group = "board",
        icon = "dismiss",
        string = "cmd.board.dismiss",
        context = "any",
        run = function(_, args)
            if type(args.key) ~= "string" or not services.attention:dismiss(args.key) then
                return false, "not_found"
            end
            return true
        end,
    })
end

Taca.BoardCommands = BoardCommands
