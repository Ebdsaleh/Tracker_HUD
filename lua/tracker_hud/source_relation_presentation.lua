-- Presentation of already classified source relationships. No source scan,
-- binding lookup, runtime inference or warning severity policy belongs here.
local M = {}

local relations = {
    direct_source_predecessor = "Prior source observation found (source order only)",
    blocked_by_source_entry = "Source lineage stopped by an intervening source entry",
    no_visible_predecessor = "No visible source predecessor found",
    target_not_observed = "No supported direct target observed",
    unresolved_candidate = "Source predecessor candidate unresolved",
}

local canonical = {
    agreement = "Canonical binding evidence agrees",
    conflict = "Canonical binding evidence conflicts",
    incomplete = "Canonical binding evidence incomplete",
    unavailable = "Canonical binding evidence unavailable",
    not_applicable = "Canonical comparison not applicable",
}

local function integer_at_least(value, minimum)
    return type(value) == "number" and value >= minimum
        and value < math.huge and value == math.floor(value)
end

-- Return fresh display values; absent/unknown relation vocabulary is inert.
-- Positions are source lines (1-based) and byte columns (0-based).
function M.describe(metadata)
    if type(metadata) ~= "table"
        or type(metadata.pointer_predecessor_status) ~= "string"
    then
        return nil
    end
    local status = metadata.pointer_predecessor_status
    local relation = relations[status]
    if not relation then return nil end
    local c = metadata.pointer_predecessor_canonical_status
    local result = {
        relation = relation,
        canonical = type(c) == "string" and canonical[c]
            or "Canonical comparison not reported",
    }
    if status == "direct_source_predecessor" then
        local id = metadata.pointer_predecessor_id
        if type(id) == "string" and id ~= "" then
            result.predecessor_id = id
        end
    elseif status == "blocked_by_source_entry" then
        local origin = metadata.pointer_predecessor_barrier_origin
        if origin == "declaration" then
            result.relation = "Source lineage stopped by a declaration"
        elseif origin == "assignment" then
            result.relation = "Source lineage stopped by an assignment"
        end
        local line = metadata.pointer_predecessor_barrier_line
        local col = metadata.pointer_predecessor_barrier_column
        if integer_at_least(line, 1) then
            result.barrier_position = "line " .. tostring(line)
            if integer_at_least(col, 0) then
                result.barrier_position = result.barrier_position
                    .. ", byte column " .. tostring(col) .. " (0-based)"
            end
        end
    end
    return result
end

return M
