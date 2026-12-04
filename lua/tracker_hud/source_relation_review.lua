-- Opt-in source evidence review policy, independent of language and UI.
-- These are analysis limitations, never runtime error diagnoses.
local M = {}

local messages = {
    incomplete = "Review source binding evidence: one candidate identity is missing.",
    conflict = "Review source binding evidence: candidate identities disagree.",
}

local function position(value, minimum)
    return type(value) == "number" and value >= minimum
        and value < math.huge and value == math.floor(value)
end

-- The caller supplies source observations and an explicit visible line.
-- Do not flag normal barriers, missing predecessors or unsupported targets.
-- No mutation, source parsing, provider requests or warning publication.
function M.collect(facts, visible_line)
    local notices = {}
    if type(facts) ~= "table" or not position(visible_line, 1) then
        return notices
    end
    local seen = {}
    for _, fact in ipairs(facts) do
        if type(fact) == "table" and type(fact.id) == "string" and fact.id ~= ""
            and position(fact.source_line, 1) and fact.source_line <= visible_line
            and position(fact.source_column, 0) and type(fact.metadata) == "table"
        then
            local m = fact.metadata
            local relation = m.pointer_predecessor_status
            local canonical = m.pointer_predecessor_canonical_status
            local message = type(canonical) == "string" and messages[canonical]
            if message and (relation == "direct_source_predecessor"
                or relation == "blocked_by_source_entry") and not seen[fact.id]
            then
                seen[fact.id] = true
                notices[#notices + 1] = {
                    id = "source-relation-review:" .. fact.id,
                    fact_id = fact.id,
                    kind = "source_evidence_review",
                    severity = "info",
                    category = "analysis_limit",
                    source = "source_relation_review",
                    source_line = fact.source_line,
                    source_column = fact.source_column,
                    message = message .. " Runtime pointer state is not established.",
                    metadata = {
                        source_relation = relation,
                        canonical_status = canonical,
                        scope = "source_order_only",
                    },
                }
            end
        end
    end
    return notices
end

return M
