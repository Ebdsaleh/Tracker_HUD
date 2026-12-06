-- lua/tracker_hud/hud_nodes.lua
--
-- Generic expandable HUD node state.
--
-- This is for tree-like HUD rows such as scope/member/value nodes.
-- It is intentionally separate from hud_controls.lua, because controls are
-- command-like rows, while nodes are expandable data rows.

local M = {}

-- Source-local node IDs can collide across buffers and adapters.
local default_nodes = {}
local source_nodes = {}
local expanded_nodes = default_nodes
local active_bufnr
local active_filetype

local function select_bank(bufnr, filetype)
    active_bufnr, active_filetype = bufnr, filetype
    if not bufnr then
        expanded_nodes = default_nodes
        return
    end
    local banks = source_nodes[bufnr]
    if not banks then
        banks = {}
        source_nodes[bufnr] = banks
    end
    banks[filetype] = banks[filetype] or {}
    expanded_nodes = banks[filetype]
end

function M.select_source(bufnr)
    if type(bufnr) == "number" and bufnr > 0
        and vim.api.nvim_buf_is_valid(bufnr)
    then
        local filetype = vim.bo[bufnr].filetype
        if active_bufnr ~= bufnr or active_filetype ~= filetype then
            select_bank(bufnr, filetype)
        end
    elseif active_bufnr then
        select_bank(nil, nil)
    end
end

-- Model-only rendering must not change the live source namespace.
function M.with_source(bufnr, callback)
    local previous_bufnr, previous_filetype = active_bufnr, active_filetype
    M.select_source(bufnr)
    local ok, first, second = pcall(callback)
    if previous_bufnr and not vim.api.nvim_buf_is_valid(previous_bufnr) then
        select_bank(nil, nil)
    else
        select_bank(previous_bufnr, previous_filetype)
    end
    if not ok then error(first, 0) end
    return first, second
end

function M.forget_source(bufnr)
    source_nodes[bufnr] = nil
    if active_bufnr == bufnr then
        select_bank(nil, nil)
    end
end


local function node_has_children(node)
    return type(node) == "table"
        and type(node.children) == "table"
        and #node.children > 0
end


local function set_tree_expanded(node, expanded)
    if type(node) ~= "table" then
        return false
    end

    if node.id then
        M.set_expanded(node.id, expanded)
    end

    for _, child in ipairs(node.children or {}) do
        set_tree_expanded(child, expanded)
    end

    return true
end


function M.is_expanded(node_id, default)
    if not node_id then
        return default == true
    end

    if expanded_nodes[node_id] == nil then
        return default == true
    end

    return expanded_nodes[node_id] == true
end


function M.toggle(node_id, default)
    if not node_id then
        return false
    end

    expanded_nodes[node_id] = not M.is_expanded(node_id, default)
    return true
end


function M.expand(node_id)
    return M.set_expanded(node_id, true)
end


function M.collapse(node_id)
    return M.set_expanded(node_id, false)
end


function M.set_expanded(node_id, expanded)
    if not node_id then
        return false
    end

    expanded_nodes[node_id] = expanded == true
    return true
end


function M.expand_tree(node)
    return set_tree_expanded(node, true)
end


function M.collapse_tree(node)
    return set_tree_expanded(node, false)
end


function M.expand_children(node)
    if not node_has_children(node) then
        return false
    end

    for _, child in ipairs(node.children or {}) do
        if type(child) == "table" and child.id then
            M.expand(child.id)
        end
    end

    return true
end


function M.collapse_children(node)
    if not node_has_children(node) then
        return false
    end

    for _, child in ipairs(node.children or {}) do
        if type(child) == "table" and child.id then
            M.collapse(child.id)
        end
    end

    return true
end


function M.reset()
    default_nodes = {}
    source_nodes = {}
    select_bank(active_bufnr, active_filetype)
end


return M
