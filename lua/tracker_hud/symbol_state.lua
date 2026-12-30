-- Stable public symbol-state API. Existing adapters keep the original path.
-- Lua context snapshots are already resolved against complete source evidence;
-- re-resolving a filtered HUD/Inspect view would lose lexical blockers.
local legacy = require("tracker_hud.symbol_state.legacy")
local prepared = require("tracker_hud.symbol_snapshot")
local M = {}
local function detached(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}; if seen[value] then return seen[value] end
    local out = {}; seen[value] = out
    for key, item in pairs(value) do out[detached(key, seen)] = detached(item, seen) end
    return out
end
function M.get_member_state(member, context)
    if type(member) == "table" and prepared.has(member) then
        -- Nested resolved_symbol records belong to the prepared snapshot.
        return detached(member.symbol_state)
    end
    return legacy.get_member_state(member, context)
end
function M.enrich_member(member, context)
    if type(member) == "table" and prepared.has(member) then return member end
    return legacy.enrich_member(member, context)
end
function M.enrich_members(members, context)
    local raw, any = {}, false
    for _, m in ipairs(members or {}) do
        if type(m) == "table" and prepared.has(m) then any = true else raw[#raw + 1] = m end
    end
    if not any then return legacy.enrich_members(members, context) end
    if #raw > 0 then legacy.enrich_members(raw, context) end
    local out = {}
    for _, m in ipairs(members or {}) do if type(m) == "table" then out[#out + 1] = m end end
    return out
end
return M
