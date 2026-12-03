-- Cursor-visible source facts are ordered by source line and prefix-stable.
-- The caller supplies an immutable source-revision identity (including all
-- semantic inputs) and an uncached collector. This module owns no parser,
-- language, buffer, or runtime state. Keep at most one caller-owned prefix.
local M = {}

function M.select(cached, identity, line, collect, copy)
    line = tonumber(line)
    if not line or line < 1 then
        return collect(line), nil, "bypass"
    end
    line = math.floor(line)
    if identity == nil then
        return collect(line), nil, "bypass"
    end

    local same_revision = cached and cached.identity == identity
    if same_revision and line <= cached.coverage then
        local visible = {}
        for _, fact in ipairs(cached.facts) do
            if fact.source_line > line then break end
            visible[#visible + 1] = fact
        end
        -- Never publish cache-owned records to mutable consumers.
        return copy(visible), cached, "hit"
    end

    local facts = collect(line)
    return facts, {
        identity = identity,
        coverage = line,
        facts = copy(facts),
    }, same_revision and "expand" or "miss"
end

return M
