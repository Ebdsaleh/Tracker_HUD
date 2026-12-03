-- Shared bounded source-discovery frontier. A caller certifies identical
-- source/evidence and nondecreasing coverage. Keys are traversal-local,
-- not public IDs. Cache only maximal completed subtrees, with slices into
-- one raw discovery-order snapshot; no parser or language dependency.
local M = {}

-- Replayed raw records are private, immutable snapshot payloads. The
-- reducer receives a separate deep copy on every replay. Reuse only these
-- proven payloads, never a mutable entry or an old discovery ordinal.
-- Full-copy mode preserves the 303 reference path for differential tests.
function M.begin(previous, copy, full_copy)
    return {
        previous = previous, slots = {}, copy = copy,
        full_copy = full_copy == true, shared_records = {},
    }
end

function M.replay(frontier, key, append)
    local previous = frontier.previous
    local slot = previous and previous.slots[key]
    if not slot then return nil end
    for i = slot.first, slot.last do
        local raw = previous.entries[i].record
        local ordinal = append(frontier.copy(raw))
        if not frontier.full_copy and ordinal then
            frontier.shared_records[ordinal] = raw
        end
    end
    return slot
end

function M.remember(frontier, key, first, last, nodes, result)
    frontier.slots[key] = {
        first = first, last = last, nodes = nodes,
        result = frontier.copy(result),
    }
end

function M.finish(frontier, coverage, entries)
    local records, copied, shared = {}, 0, 0
    if frontier.full_copy then
        records, copied = frontier.copy(entries), #entries
    else
        for i, entry in ipairs(entries) do
            local raw = frontier.shared_records[i]
            if raw then
                -- New wrapper and ordinal; no reference to the previous
                -- snapshot container, slot map, or mutable reducer copy.
                records[i] = { record = raw, ordinal = entry.ordinal }
                shared = shared + 1
            else
                records[i] = frontier.copy(entry)
                copied = copied + 1
            end
        end
    end
    return {
        coverage = coverage,
        slots = frontier.slots,
        entries = records,
    }, copied, shared
end

return M
