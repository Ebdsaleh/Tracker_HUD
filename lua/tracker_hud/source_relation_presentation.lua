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

-- Ordered, consumer-independent detail descriptors. No placeholder rows for
-- absent evidence, and no source ID invented for a barrier.
function M.details(metadata)
    local evidence = M.describe(metadata)
    local rows = {}
    if not evidence then return rows end
    local function add(id, key, value)
        if value ~= nil then
            rows[#rows + 1] = {id = id, key = key, value = value}
        end
    end
    add("source_relation", "source relation", evidence.relation)
    add("canonical_relation", "binding evidence", evidence.canonical)
    add("predecessor_id", "source predecessor ID", evidence.predecessor_id)
    add("barrier_position", "source barrier", evidence.barrier_position)
    return rows
end

return M
