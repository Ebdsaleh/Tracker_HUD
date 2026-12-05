-- Explicit bounded recording session. Retain validated encoded snapshots,
-- never live contexts or caller-owned tables. Explicit sealed-file publication only.
local M = {}
local MAX_SAMPLES = 1024
local MAX_BYTES = 64 * 1024 * 1024
local DEFAULT_SAMPLES = 128
local DEFAULT_BYTES = 16 * 1024 * 1024
local PREFIX = '{"schema":"tracker_hud.analysis_session","schema_version":1,"samples":['
local statuses = {complete=true,cancelled=true,failed=true,limit_reached=true}

local function suffix(count, status)
    return '],"sample_count":'..count..',"status":"'..status..'"}\n'
end

local function integer(n, low, high)
    return type(n) == "number" and n >= low and n <= high and n == math.floor(n)
end

local function plain(v)
    return type(v) == "table" and getmetatable(v) == nil
end

function M.new(opts)
    if opts == nil then opts = {} end
    if not plain(opts) then return nil, "invalid session options" end
    for key in pairs(opts) do
        if key ~= "max_samples" and key ~= "max_output_bytes" then
            return nil, "unknown session option"
        end
    end
    local max_samples = opts.max_samples
    if max_samples == nil then max_samples = DEFAULT_SAMPLES end
    local max_bytes = opts.max_output_bytes
    if max_bytes == nil then max_bytes = DEFAULT_BYTES end
    if not integer(max_samples, 1, MAX_SAMPLES) then
        return nil, "invalid session sample limit"
    end
    -- Reserve enough space for the longest terminal status even when empty.
    if not integer(max_bytes, #PREFIX + #suffix(0,"limit_reached"), MAX_BYTES) then
        return nil, "invalid session byte limit"
    end

    local exporter = require("tracker_hud.analysis_export")
    local entries, bytes = {}, #PREFIX
    local source, targets, terminal
    local session = {}

    local function stop(status, reason)
        terminal = status
        return nil, reason
    end

    -- Check the count before moving or collecting another source position.
    -- This seals only when another sample is requested, not on exact completion.
    function session.check_capacity()
        if terminal then return nil, "session closed" end
        if #entries >= max_samples then
            return stop("limit_reached", "session sample limit reached")
        end
        return true
    end

    -- Rejections seal the accepted prefix: a failed or capped recording
    -- cannot subsequently be presented as a complete recording.
    function session.append(value)
        local available, reason = session.check_capacity()
        if not available then return nil, reason end
        local sequence = #entries + 1
        local opening = (sequence > 1 and "," or "")
            ..'{"sequence":'..sequence..',"snapshot":'
        local remaining = max_bytes - bytes - #opening - 1
            - #suffix(sequence,"limit_reached")
        -- Snapshot encoder includes a newline; we replace it with the
        -- sample closing brace. Its own 8 MiB hard limit still applies.
        if remaining < 1 then
            return stop("limit_reached", "session byte limit reached")
        end
        local payload, reason = exporter.encode(value, {
            max_output_bytes = math.min(remaining + 1, 8 * 1024 * 1024),
        })
        if not payload then
            if reason == "export byte limit exceeded" and remaining + 1 < 8 * 1024 * 1024 then
                return stop("limit_reached", "session byte limit reached")
            end
            return stop("failed", reason)
        end
        -- encode has validated the complete envelope and all nested data.
        -- Compare source/targets only after that bounded validation, and
        -- retain an isolated identity rather than the mutable caller data.
        if source and not vim.deep_equal(source, value.source) then
            return stop("failed", "session source changed")
        end
        if targets and not vim.deep_equal(targets, value.targets) then
            return stop("failed", "session targets changed")
        end
        local entry = opening .. payload:sub(1,-2) .. "}"
        if bytes + #entry + #suffix(sequence,"limit_reached") > max_bytes then
            return stop("limit_reached", "session byte limit reached")
        end
        if not source then
            source = vim.deepcopy(value.source)
            targets = vim.deepcopy(value.targets)
        end
        entries[sequence] = entry
        bytes = bytes + #entry
        return {sequence=sequence, sample_count=sequence}
    end

    function session.status()
        return {status=terminal or "open",sample_count=#entries,
            max_samples=max_samples,max_output_bytes=max_bytes}
    end

    -- Explicit terminal publication; no implicit complete status on limits.
    -- Repeated finish without a status returns the same immutable document.
    local function finish(status)
        if status ~= nil and (type(status) ~= "string" or not statuses[status]
            or status == "limit_reached") then
            return nil, "invalid session finish status"
        end
        if terminal then
            if status and status ~= terminal then return nil, "session closed" end
        else
            status = status or "complete"
            if status == "complete" and #entries == 0 then
                return nil, "empty session cannot complete"
            end
            terminal = status
        end
        local payload = PREFIX .. table.concat(entries) .. suffix(#entries,terminal)
        return payload, {status=terminal,sample_count=#entries,bytes=#payload}
    end
    session.finish = finish

    -- Only the closure-owned sealed document can be published, never caller
    -- supplied raw JSON or an implicitly completed open session.
    function session.write(path)
        local file = require("tracker_hud.analysis_file")
        if not file.valid_path(path) then return nil, "invalid export path" end
        if not terminal then return nil, "session not sealed" end
        local payload, info = finish()
        local result, reason = file.write(path, payload)
        if not result then return nil, reason end
        return info
    end
    return session
end

return M
