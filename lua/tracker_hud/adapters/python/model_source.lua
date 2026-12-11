-- Syntax-backed input for the existing bounded Python Events line reducers.
-- Use the full parse (never parse a truncated visible prefix): an opening
-- quote or continuation can change the meaning of all following rows.
local cache = require("tracker_hud.analysis_cache")
local M = {}

local clauses = {
    elif_clause = true, else_clause = true, except_clause = true,
    finally_clause = true, case_clause = true,
}

local containers = {
    class_definition = true, function_definition = true,
    if_statement = true, for_statement = true, while_statement = true,
    try_statement = true, with_statement = true, match_statement = true,
}

-- Keep physical row indexes and indentation. Only actual supported statement
-- starts supply original text to the legacy reducers. Other statement starts
-- are neutral indentation boundaries, not made-up assignments or calls.
-- No descent into expressions, strings, interpolation or argument lists.
local function project(root, source)
    local lines = {}
    for i = 1, #source do lines[i] = "" end
    local function start(node)
        local sr, sc, er, ec = node:range()
        local raw = source[sr + 1]
        if not raw or sc ~= #(raw:match("^%s*") or "") then return end
        return sr + 1, sc, er, ec, raw
    end

    local function single_line(row, er, ec, raw)
        if er ~= row - 1 then return end
        -- Reject multiple statements on a row, rather than interpreting a
        -- textual suffix as part of the first statement's expression.
        local suffix = raw:sub(ec + 1)
        if not suffix:match("^%s*$") and not suffix:match("^%s*#") then return end
        lines[row] = raw:sub(1, ec)
    end

    local function visit(node)
        local sr = node:range()
        if sr >= #source then return end
        local kind = node:type()
        if kind == "comment" then return end
        if kind == "module" or kind == "block" or kind == "decorated_definition" then
            for child in node:iter_children() do
                if child:named() then visit(child) end
            end
            return
        end

        local row, col, er, ec, raw = start(node)
        if row then
            lines[row] = raw:sub(1, col) .. "pass"
            if kind == "class_definition" or kind == "function_definition" then
                -- The colon must be the grammar's header delimiter on this
                -- row, not a character inside a parameter string.
                for child in node:iter_children() do
                    if child:type() == ":" then
                        local cr, _, ce, cc = child:range()
                        if cr == row - 1 and ce == cr then
                            lines[row] = raw:sub(1, cc)
                        end
                        break
                    end
                end
            elseif kind == "decorator" or kind == "return_statement" then
                single_line(row, er, ec, raw)
            elseif kind == "assignment" or kind == "call" then
                -- Some supported Python grammars expose statement-position
                -- assignments and calls directly, without an expression wrapper.
                -- Keep the same row/suffix guards; never descend into expressions.
                single_line(row, er, ec, raw)
            elseif kind == "expression_statement" and node:named_child_count() == 1 then
                local child = node:named_child(0)
                if child and (child:type() == "assignment" or child:type() == "call") then
                    single_line(row, er, ec, raw)
                end
            end
        end

        if containers[kind] or clauses[kind] then
            for child in node:iter_children() do
                local child_kind = child:type()
                if child_kind == "block" or clauses[child_kind] then
                    visit(child)
                end
            end
        end
    end
    visit(root)
    return lines
end

function M.visible_lines(context, bufnr, root)
    -- The focused UI supplies its already parsed owning source. Standalone
    -- callers retain the current-buffer entry point, but never a raw fallback.
    local ok, lines = pcall(function()
        if type(context) ~= "table" or context.unavailable then return nil end
        local api = vim.api
        local owner = context.python_event_source
        if owner then
            -- A context returned by the public cursor API has explicit
            -- provenance. Never rebind it to a different ambient source.
            if type(owner) ~= "table" or (bufnr and bufnr ~= owner.buffer)
                or api.nvim_get_current_win() ~= owner.window
                or api.nvim_get_current_buf() ~= owner.buffer
                or not api.nvim_buf_is_valid(owner.buffer)
                or not api.nvim_buf_is_loaded(owner.buffer)
                or api.nvim_buf_get_changedtick(owner.buffer) ~= owner.changedtick
                or type(context.cursor) ~= "table"
                or context.cursor.line ~= owner.line
                or context.cursor.column ~= owner.byte_column + 1
            then return nil end
            local position = api.nvim_win_get_cursor(owner.window)
            if position[1] ~= owner.line or position[2] ~= owner.byte_column then return nil end
            bufnr = owner.buffer
        end
        bufnr = bufnr or api.nvim_get_current_buf()
        if not api.nvim_buf_is_valid(bufnr) or not api.nvim_buf_is_loaded(bufnr)
            or vim.bo[bufnr].filetype ~= "python" then
            return nil
        end
        if not root then
            local tree = vim.treesitter.get_parser(bufnr, "python"):parse()[1]
            root = tree and tree:root()
        end
        -- Error recovery can treat the remainder of an unclosed string as
        -- statements. Withhold these model Events until the parse is valid.
        -- This does not suppress other sections or execute source text.
        if not root or root:type() ~= "module" or root:has_error() then
            return nil
        end
        local source = cache.get_visible_lines(bufnr, context)
        return project(root, source)
    end)
    return ok and lines or nil
end

return M
