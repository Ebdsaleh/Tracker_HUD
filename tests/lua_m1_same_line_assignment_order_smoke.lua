-- Lua M1 source-order RED oracle: a later same-line assignment must not
-- become the source predecessor of an earlier lexical initializer.
-- This is intentionally test-first and unregistered pending parser validation.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local registry = require("tracker_hud.adapters.registry")
    local collector = require("tracker_hud.scope_members")
    local adapter = require("tracker_hud.adapters.lua.init")
    local symbols = require("tracker_hud.symbol_state")
    registry.clear()
    local accepted, why = registry.register(adapter)
    assert(accepted, "Lua adapter register failed: " .. tostring(why))

    -- Independent source-time oracle: the assignment after the semicolon
    -- cannot supply 'before', but it precedes the next-line 'after'.
    -- No analysed Lua source is ever executed by this fixture.
    local source = {
        "local value = 1",
        "local before = value; value = \"later\"",
        "local after = value",
        "return after",
    }
    local buffer = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, source)
    vim.bo[buffer].filetype = "lua"
    local grammar = assert(vim.treesitter.get_parser(buffer, "lua"),
        "trusted Lua parser unavailable")
    local root = assert(grammar:parse()[1]):root()
    assert(not root:has_error(), "valid Lua oracle has parser ERROR")

    local discovered = collector.discover(buffer, root, adapter, {})
    local members = collector.select(discovered, {})
    local function only(kind, name, line)
        local hits = {}
        for _, member in ipairs(members) do
            if member.kind == kind and member.name == name
                and member.line == line then
                hits[#hits + 1] = member
            end
        end
        assert(#hits == 1, string.format(
            "expected one %s %s at %d, got %d", kind, name, line, #hits))
        return hits[1]
    end
    local original = only("local", "value", 1)
    local earlier = only("local", "before", 2)
    local later = only("assignment", "value", 2)
    local downstream = only("local", "after", 3)
    assert(original.value_text == "1" and earlier.value_text == "value"
        and later.value_text == '"later"' and downstream.value_text == "value",
        "Lua AST source/initializer associations unexpectedly changed")
    assert(earlier.value_node_type == "identifier"
        and downstream.value_node_type == "identifier"
        and type(earlier.source_start_column) == "number"
        and type(later.source_start_column) == "number"
        and later.source_start_column > earlier.source_start_column,
        "source-order oracle lacks distinct positions/identifier syntax")

    -- Use the same symbol-enrichment module that the live context consumes;
    -- compare identities, not guessed runtime values or merely type labels.
    symbols.enrich_members(members, {})
    assert(earlier.resolved_symbol
        and earlier.resolved_symbol.member_id == original.id,
        "M1 source-truth RED: future same-line assignment captured 'before'")
    assert(downstream.resolved_symbol
        and downstream.resolved_symbol.member_id == later.id,
        "M1 source-truth RED: later assignment not visible downstream")

    vim.api.nvim_buf_delete(buffer, { force = true })
    print("PASS M1 Lua same-line assignment source-order oracle")
end

local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL M1 Lua same-line assignment order: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
