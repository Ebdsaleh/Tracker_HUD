-- The one Lua source-snapshot path used by HUD, Inspect and Recorder capture.
local facts = require("tracker_hud.adapters.lua.source_facts")
local states = require("tracker_hud.adapters.lua.source_state")
local M = {}
local cached
local owners = setmetatable({}, {__mode = "k"})
function M.register(adapter) owners[adapter] = true end
function M.owns(adapter) return adapter ~= nil and owners[adapter] == true end
-- Read bounded source bytes once on a cache miss, rather than making an
-- editor API request for every AST expression. Offsets are byte-based and
-- come only from the parser; source text is never reparsed with patterns.
function M.reader(bufnr)
    local source, offsets
    return function(node)
        if not source then
            local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
            offsets = {}; local position = 1
            for i, line in ipairs(lines) do
                offsets[i] = position; position = position + #line + 1
            end
            source = table.concat(lines, "\n")
            -- Neovim's text accessor omits the implicit final buffer newline,
            -- even when the parser root ends at the following row/column 0.
            offsets[#lines + 1] = #source + 1
        end
        local first_row, first_col, last_row, last_col = node:range()
        local first, last = offsets[first_row + 1], offsets[last_row + 1]
        assert(first and last and first_col >= 0 and last_col >= 0,
            "Lua source position is outside its snapshot")
        first, last = first + first_col, last + last_col
        assert(first <= last and last <= #source + 1, "Lua source range is invalid")
        return source:sub(first, last - 1)
    end
end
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
