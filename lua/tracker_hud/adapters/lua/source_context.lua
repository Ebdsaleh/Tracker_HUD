-- The one Lua source-snapshot path used by HUD, Inspect and Recorder capture.
local facts = require("tracker_hud.adapters.lua.source_facts")
local states = require("tracker_hud.adapters.lua.source_state")
local M = {}
local cached
local function same_members(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end
function M.prepare(context, bufnr, root, tick, reader)
    assert(type(context) == "table" and not context.unavailable, "Lua context is unavailable")
    local raw = context.all_scope_members or {}
    local ok, root_id = pcall(function() return root:id() end)
    -- A single entry bounds retention. Buffer, revision, syntax identity and
    -- original discovery records must all agree; edits/spec changes rebuild.
    local hit = cached and ok and cached.buffer == bufnr and cached.tick == tick
        and cached.root_id == root_id and same_members(cached.members, raw)
    local snapshot
    if hit then snapshot = cached.snapshot else
        snapshot = states.new(facts.build(root, reader), raw)
        cached = ok and {buffer = bufnr, tick = tick, root_id = root_id,
            members = raw, snapshot = snapshot} or nil
    end
    local result = {}
    for k, v in pairs(context) do result[k] = v end
    result.scope_members, result.all_scope_members = snapshot:project(context.scope_members)
    return result
end
function M.clear() cached = nil end
return M
