-- Shared bounded source-discovery frontier. A caller certifies identical
-- source/evidence and nondecreasing coverage. Keys are traversal-local,
-- not public IDs. Cache only maximal completed subtrees, with slices into
-- one raw discovery-order snapshot; no parser or language dependency.
local M = {}

function M.begin(previous, copy)
    return { previous = previous, slots = {}, copy = copy }
end

function M.replay(frontier, key, append)
    local previous = frontier.previous
    local slot = previous and previous.slots[key]
    if not slot then return nil end
    for i = slot.first, slot.last do
        append(frontier.copy(previous.entries[i].record))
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
    return {
        coverage = coverage,
        slots = frontier.slots,
        entries = frontier.copy(entries),
    }
end

return M
