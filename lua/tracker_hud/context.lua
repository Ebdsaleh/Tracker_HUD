-- Source collection is kept byte-identical in context/collection.lua.
-- Enrich complete Lua snapshots before any renderer or Recorder projection.
local collection = require("tracker_hud.context.collection")
local engine = require("tracker_hud.context_engine")
local lua_source = require("tracker_hud.adapters.lua.source_context")
local registry = require("tracker_hud.adapters.registry")
local M = {}
for k, v in pairs(collection) do M[k] = v end
local function unavailable(reason)
    local ctx = engine.make_unavailable_context(reason, "lua")
    ctx.cursor = nil
    return ctx
end
function M.get_cursor_context(bufnr, config, opts)
    if bufnr == 0 then bufnr = vim.api.nvim_get_current_buf() end
    if type(bufnr) ~= "number" or not vim.api.nvim_buf_is_valid(bufnr)
        or not vim.api.nvim_buf_is_loaded(bufnr) or vim.bo[bufnr].filetype ~= "lua" then
        return collection.get_cursor_context(bufnr, config, opts)
    end
    if not lua_source.owns(registry.get_adapter("lua")) then
        return collection.get_cursor_context(bufnr, config, opts)
    end
    local api = vim.api
    local win = api.nvim_get_current_win()
    if api.nvim_win_get_buf(win) ~= bufnr then
        return unavailable("Tracker HUD Lua source is not focused")
    end
    local tick, cursor = api.nvim_buf_get_changedtick(bufnr), api.nvim_win_get_cursor(win)
    local function intact()
        return api.nvim_buf_is_valid(bufnr) and api.nvim_buf_is_loaded(bufnr)
            and api.nvim_get_current_win() == win and api.nvim_win_get_buf(win) == bufnr
            and vim.bo[bufnr].filetype == "lua" and api.nvim_buf_get_changedtick(bufnr) == tick
            and vim.deep_equal(api.nvim_win_get_cursor(win), cursor)
    end
    local context = collection.get_cursor_context(bufnr, config, opts)
    if not intact() then return unavailable("Tracker HUD Lua source changed during collection") end
    if context.unavailable then return context end
    -- Only the built-in Lua adapter opts into this engine. External/custom
    -- Lua adapters keep their established collection and enrichment path.
    local adapter = registry.get_adapter("lua")
    if not lua_source.owns(adapter) then return context end
    local ok, result = pcall(function()
        local tree = assert(vim.treesitter.get_parser(bufnr, "lua"):parse()[1], "no Lua tree")
        return lua_source.prepare(context, bufnr, tree:root(), tick,
            lua_source.reader(bufnr))
    end)
    if not intact() or registry.get_adapter("lua") ~= adapter then
        return unavailable("Tracker HUD Lua source or adapter changed during enrichment")
    end
    if not ok then
        lua_source.clear()
        return unavailable("Tracker HUD Lua source-state unavailable: " .. tostring(result))
    end
    return result
end
return M
