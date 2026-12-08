-- THUD-SEC-001: bounded alpha admission, independent of the cache window.
-- These are hard input ceilings, not a wall-clock or process-memory quota.
local M = {}
local limits = { lines = 4096, bytes = 262144, line_bytes = 8192,
    nodes = 20000, depth = 96 }
local source_stamp
local tree_stamp

function M.limits()
    return vim.tbl_extend("force", {}, limits)
end

local function reason(kind, maximum)
    return "Tracker HUD analysis unavailable: alpha " .. kind .. " limit (" .. maximum .. ")"
end

function M.check_source(bufnr)
    local api = vim.api
    if not api.nvim_buf_is_valid(bufnr) or not api.nvim_buf_is_loaded(bufnr) then
        return false, "Tracker HUD analysis unavailable: source buffer unavailable"
    end
    local tick = api.nvim_buf_get_changedtick(bufnr)
    if source_stamp and source_stamp.buffer == bufnr and source_stamp.tick == tick then
        return source_stamp.ok, source_stamp.reason
    end
    local count = api.nvim_buf_line_count(bufnr)
    local ok, message = true, nil
    if count > limits.lines then
        ok, message = false, reason("line count", limits.lines)
    else
        -- Query indexed byte length before copying any source lines. Offset
        -- at line_count includes newline accounting (not disk file size).
        local success, bytes = pcall(api.nvim_buf_get_offset, bufnr, count)
        if not success or type(bytes) ~= "number" or bytes < 0 then
            ok, message = false, "Tracker HUD analysis unavailable: source size unavailable"
        elseif bytes > limits.bytes then
            ok, message = false, reason("source bytes", limits.bytes)
        else
            -- Both whole-source bytes and line count are already bounded.
            local lines = api.nvim_buf_get_lines(bufnr, 0, count, true)
            for _, line in ipairs(lines) do
                if #line > limits.line_bytes then
                    ok, message = false, reason("line bytes", limits.line_bytes)
                    break
                end
            end
        end
    end
    source_stamp = {buffer = bufnr, tick = tick, ok = ok, reason = message}
    return ok, message
end

-- Single scalar admission certificate. No Tree-sitter object is retained.
-- A new source revision or root identity requires a new bounded traversal.
function M.check_tree(bufnr, filetype, root, snapshot)
    local tick = vim.api.nvim_buf_get_changedtick(bufnr)
    local id_ok, root_id = pcall(function() return root:id() end)
    if not id_ok then root_id = nil end
    if root_id and tree_stamp and tree_stamp.buffer == bufnr
        and tree_stamp.tick == tick and tree_stamp.filetype == filetype
        and tree_stamp.root_id == root_id then
        return tree_stamp.ok, tree_stamp.reason
    end
    local ok, detail = require("tracker_hud.source_node_snapshot").admit(snapshot)
    local message = not ok and ("Tracker HUD analysis unavailable: alpha " .. tostring(detail)) or nil
    tree_stamp = root_id and {buffer = bufnr, tick = tick, filetype = filetype,
        root_id = root_id, ok = ok, reason = message} or nil
    return ok, message
end

return M
