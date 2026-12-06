-- Explicit current-cursor capture bridge. No refresh hooks or file output.
-- Reuse the normal context and section model builders exactly once per request.
local M = {}
local registry = require("tracker_hud.adapters.registry")
local snapshot = require("tracker_hud.analysis_snapshot")

local function check(ok, reason)
    if not ok then error(reason, 0) end
end

local function current_source()
    local win = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_win_get_buf(win)
    check(vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf),
        "capture source unavailable")
    local filetype = vim.bo[buf].filetype
    local adapter = registry.get_adapter(filetype)
    check(adapter and type(adapter.name) == "string" and adapter.name ~= "",
        "capture adapter unavailable")
    local pos = vim.api.nvim_win_get_cursor(win)
    return {
        win = win, buf = buf, tick = vim.api.nvim_buf_get_changedtick(buf),
        filetype = filetype, adapter = adapter, adapter_name = adapter.name,
        line = pos[1], column = pos[2],
    }
end

local function unchanged(s)
    if not vim.api.nvim_win_is_valid(s.win)
        or not vim.api.nvim_buf_is_valid(s.buf)
        or not vim.api.nvim_buf_is_loaded(s.buf)
        or vim.api.nvim_get_current_win() ~= s.win
        or vim.api.nvim_win_get_buf(s.win) ~= s.buf
        or vim.api.nvim_buf_get_changedtick(s.buf) ~= s.tick
        or vim.bo[s.buf].filetype ~= s.filetype
        or registry.get_adapter(s.filetype) ~= s.adapter
        or s.adapter.name ~= s.adapter_name
    then return false end
    local pos = vim.api.nvim_win_get_cursor(s.win)
    return pos[1] == s.line and pos[2] == s.column
end

local function check_context(ctx, s)
    check(unchanged(s), "capture source changed")
    check(type(ctx) == "table" and not ctx.unavailable, "capture context unavailable")
    -- Context columns are 1-based; editor window columns are 0-based bytes.
    check(type(ctx.cursor) == "table" and ctx.cursor.line == s.line
        and ctx.cursor.column == s.column + 1, "capture context position mismatch")
end

-- Initial bridge covers the accepted record groups, not every HUD section.
-- Source Memory is an auxiliary group, not a fabricated panel section.
local record_groups = {heap = true, events = true, warnings = true}

-- Lookup records can carry a direct back-reference to their live context.
-- It is renderer plumbing, not evidence. Omit only this exact reference;
-- preserve every other field for the snapshot constructor to validate.
local function lookup_records(records, ctx)
    check(type(records) == "table" and getmetatable(records) == nil,
        "capture low-level records unavailable")
    local result = {}
    for key, record in pairs(records) do
        check(type(record) == "table" and getmetatable(record) == nil,
            "invalid capture low-level record")
        local projected = {}
        for field, value in pairs(record) do
            if field == "metadata" and type(value) == "table"
                and getmetatable(value) == nil and rawequal(value.context, ctx)
            then
                local metadata = {}
                for name, item in pairs(value) do
                    if name ~= "context" then metadata[name] = item end
                end
                projected.metadata = metadata
            else
                projected[field] = value
            end
        end
        result[key] = projected
    end
    return result
end

local function capture(config, opts)
    check(type(config) == "table" and type(opts) == "table",
        "invalid capture options")
    local width = opts.panel_width
    if width == nil then width = 120 end
    check(type(width) == "number" and width >= 1 and width <= 1000
        and width == math.floor(width), "invalid capture panel width")
    local s = current_source()
    local context = require("tracker_hud.context")
    local renderer = require("tracker_hud.hud_sections")
    local ctx = context.get_cursor_context(s.buf, config)
    check_context(ctx, s)
    local rendered, scope_records = require("tracker_hud.hud_nodes").with_source(s.buf, function()
        return renderer.build(ctx, {
            panel_width = width, config = config, inspect_mode = opts.inspect_mode,
            capture_scope_records = opts.include_scope == true,
        })
    end)
    check_context(ctx, s)
    check(type(rendered) == "table", "capture section model unavailable")
    if opts.include_scope == true then
        check(type(scope_records) == "table", "capture scope projection unavailable")
    end

    local groups = {}
    if ctx.source_memory_facts ~= nil then
        groups[#groups + 1] = {id = "source_memory", records = ctx.source_memory_facts}
    end
    -- ASM operand observations are distinct from C/C++ memory facts and
    -- are not a visible panel. Preserve their existing evidence vocabulary.
    if opts.include_low_level == true and ctx.source_memory_operands ~= nil then
        groups[#groups + 1] = {
            id = "source_memory_operands", records = ctx.source_memory_operands,
        }
    end
    for _, section in ipairs(rendered) do
        local low_level_group = opts.include_low_level == true
            and (section.id == "registers" or section.id == "stack")
        local scope_group = opts.include_scope == true
            and (section.id == "scope" or section.id == "scope_members")
        if record_groups[section.id] or scope_group or low_level_group then
            local records
            if scope_group then
                records = scope_records[section.id]
            elseif low_level_group then
                records = lookup_records(ctx[section.id], ctx)
            else
                records = ctx[section.id]
            end
            check(type(records) == "table", "capture section records unavailable")
            check(type(section.lines) == "table", "capture section text unavailable")
            groups[#groups + 1] = {
                id = section.id, records = records, rendered_lines = section.lines,
            }
            if low_level_group and section.id == "registers" then
                groups[#groups + 1] = {
                    id = "registers_before_current_line",
                    records = lookup_records(ctx.registers_before_current_line, ctx),
                }
            end
            if scope_group and section.id == "scope_members" then
                groups[#groups + 1] = {
                    id = "scope_members_selection",
                    records = scope_records.scope_members_selection,
                }
            end
        end
    end
    check(#groups > 0, "capture record groups unavailable")
    local result, reason = snapshot.new({
        source = {
            buffer_id = s.buf, changedtick = s.tick,
            filetype = s.filetype, adapter = s.adapter_name,
        },
        cursor = {line = s.line, byte_column = s.column},
        targets = ctx.targets, sections = groups,
    }, opts)
    check_context(ctx, s)
    return result, reason
end

-- A new manual capture runs one standard analysis, not a second analysis of
-- an existing render. It does not render a panel, move the cursor, or retain
-- records. Existing collectors/section builders may update their own caches
-- and presentation state just as in ordinary use.
function M.capture_current(config, opts)
    if config == nil then config = {} end
    if opts == nil then opts = {} end
    local ok, result, reason = pcall(capture, config, opts)
    if not ok then return nil, result end
    return result, reason
end

return M
