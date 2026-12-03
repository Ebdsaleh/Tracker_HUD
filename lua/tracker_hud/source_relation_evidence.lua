-- Language-neutral source relation evidence. Describe the outcome of a
-- caller's source-order search, not runtime identity, ownership or liveness.
-- Candidate kind is supplied by the adapter; no search or inference here.
local M = {}

local function known_id(value)
    return type(value) == "string" and value ~= ""
end

function M.classify(target_present, candidate_kind, target_id, candidate_id)
    if target_present ~= true then
        return "target_not_observed", "not_applicable"
    end
    if candidate_kind == nil then
        return "no_visible_predecessor", "not_applicable"
    end
    if candidate_kind ~= "observation" and candidate_kind ~= "barrier" then
        return "unresolved_candidate", "not_applicable"
    end
    local status = candidate_kind == "observation"
        and "direct_source_predecessor" or "blocked_by_source_entry"
    local canonical = "unavailable"
    if known_id(target_id) and known_id(candidate_id) then
        canonical = target_id == candidate_id and "agreement" or "conflict"
    elseif known_id(target_id) or known_id(candidate_id) then
        canonical = "incomplete"
    end
    return status, canonical
end

return M
