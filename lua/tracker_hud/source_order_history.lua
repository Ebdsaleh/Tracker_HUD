-- Shared source-order history selection. The caller owns the mutable list.
-- Queries must be in nondecreasing source position and published records'
-- scope ranges must not change after insertion. Never reuse across revisions.
-- Source visibility is not runtime lifetime or proof of execution.
local M = {}

local function before(line, column, other_line, other_column)
    if line ~= other_line then return line < other_line end
    return (column or 0) < (other_column or 0)
end

-- Reverse source-order selection preserves the nearest visible entry,
-- including barriers without a public fact ID. A nil scope is unbounded.
-- Only an expired suffix can be removed in constant time per entry.
-- Entries that start after the query are not expired; retain them and
-- any interior entries instead of shifting the history array.
function M.latest_visible(records, line, column, scope_of, work, retain_expired)
    if not records then return nil end
    for i = #records, 1, -1 do
        if work then work.predecessor_candidates = work.predecessor_candidates + 1 end
        local record = records[i]
        local scope = scope_of(record)
        if not scope then return record end
        if not before(line, column, scope.start_line, scope.start_column)
            and before(line, column, scope.end_line, scope.end_column)
        then
            return record
        end
        if not retain_expired and i == #records
            and not before(line, column, scope.end_line, scope.end_column)
        then
            records[i] = nil
            if work then
                work.predecessor_expired_pruned = work.predecessor_expired_pruned + 1
            end
        end
    end
    return nil
end

return M
