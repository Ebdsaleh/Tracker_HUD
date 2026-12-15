-- Lua M1 parser-backed source-order/lexical-owner regression oracle.
-- Unregistered pending real Neovim/Tree-sitter execution and review.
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
    local function only(records, kind, name, line)
        local hits = {}
        for _, member in ipairs(records) do
            if member.kind == kind and member.name == name
                and member.line == line then
                hits[#hits + 1] = member
            end
        end
        assert(#hits == 1, string.format(
            "expected one %s %s at %d, got %d", kind, name, line, #hits))
        return hits[1]
    end
    local original = only(members, "local", "value", 1)
    local earlier = only(members, "local", "before", 2)
    local later = only(members, "assignment", "value", 2)
    local downstream = only(members, "local", "after", 3)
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


    -- Independent AST/source oracle: assignments on the same source line
    -- are two distinct source events, not two lexical binding declarations.
    -- The collector must not discard the second event before source-order
    -- resolution. This is intentionally a RED candidate until parser-run.
    local duplicate_source = {
        "local value = 1",
        "value = 2; value = 3",
        "return value",
    }
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, duplicate_source)
    local duplicate_root = assert(grammar:parse()[1]):root()
    assert(not duplicate_root:has_error(), "valid duplicate-assignment source has ERROR")
    local ast_assignments = 0
    local function count_assignment_nodes(node)
        if node:type() == "assignment_statement" then
            local start_row = node:range()
            if start_row == 1 then
                ast_assignments = ast_assignments + 1
            end
        end
        for child in node:iter_children() do count_assignment_nodes(child) end
    end
    count_assignment_nodes(duplicate_root)
    assert(ast_assignments == 2,
        "independent grammar oracle: expected two same-row assignment nodes")

    local duplicate_members = collector.select(
        collector.discover(buffer, duplicate_root, adapter, {}), {})
    local assignment_events = {}
    for _, member in ipairs(duplicate_members) do
        if member.kind == "assignment" and member.name == "value"
            and member.line == 2 then
            assignment_events[#assignment_events + 1] = member
        end
    end
    table.sort(assignment_events, function(a, b)
        return (a.source_start_column or -1) < (b.source_start_column or -1)
    end)
    assert(#assignment_events == 2,
        "two separate same-row assignments were collapsed during discovery")
    assert(assignment_events[1].value_text == "2"
        and assignment_events[2].value_text == "3"
        and assignment_events[1].id ~= assignment_events[2].id
        and assignment_events[1].source_start_column
            < assignment_events[2].source_start_column,
        "assignment identities and positions must preserve both source sites")
    local duplicate_return = only(duplicate_members, "return_value", "return", 3)
    symbols.enrich_members(duplicate_members, {})
    assert(duplicate_return.resolved_symbol
        and duplicate_return.resolved_symbol.member_id == assignment_events[2].id,
        "downstream source reference must select second same-line assignment")

    -- A parser-backed lexical owner control: source inside a function
    -- is not proof of execution outside that function. The same local
    -- source assignment is eligible for a later read within that owner.
    local scoped_source = {
        "local value = 1",
        "local function change()",
        "  value = 3",
        "  return value",
        "end",
        "return value",
    }
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, scoped_source)
    local scoped_root = assert(grammar:parse()[1]):root()
    assert(not scoped_root:has_error(), "valid nested Lua oracle has parser ERROR")
    local scoped = collector.select(collector.discover(buffer, scoped_root, adapter, {}), {})
    local scoped_original = only(scoped, "local", "value", 1)
    local scoped_assignment = only(scoped, "assignment", "value", 3)
    local inside_return = only(scoped, "return_value", "return", 4)
    local outside_return = only(scoped, "return_value", "return", 6)
    assert(scoped_assignment.value_text == "3"
        and inside_return.value_text == "value"
        and outside_return.value_text == "value"
        and type(scoped_assignment.scope_start_line) == "number"
        and type(scoped_assignment.scope_end_line) == "number",
        "nested assignment syntax/owner evidence incomplete")
    symbols.enrich_members(scoped, {})
    assert(inside_return.resolved_symbol
        and inside_return.resolved_symbol.member_id == scoped_assignment.id,
        "inside owner must read its earlier source assignment")
    assert(outside_return.resolved_symbol
        and outside_return.resolved_symbol.member_id == scoped_original.id,
        "top-level return borrowed a nested function assignment")

    -- Revert the source to the initial fixture. Discovery must produce
    -- the same independent identities and source associations.
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, source)
    local restored_root = assert(grammar:parse()[1]):root()
    assert(not restored_root:has_error(), "reverted oracle has parser ERROR")
    local restored = collector.select(collector.discover(buffer, restored_root, adapter, {}), {})
    assert(only(restored, "local", "value", 1).id == original.id
        and only(restored, "local", "before", 2).id == earlier.id
        and only(restored, "assignment", "value", 2).id == later.id
        and only(restored, "local", "after", 3).id == downstream.id,
        "edit/revert changed deterministic source member identities")


    -- Function parameters and numeric for-loop variables are bindings
    -- confined to their lexical owners. Their source positions are real,
    -- but they must not become a top-level predecessor after the scope ends.
    local owner_cases = {
        {
            role = "parameter",
            label = "function-parameter",
            lines = {
                "local token = 17",
                "local function example(token)",
                "  local inside = token",
                "end",
                "local outside = token",
            },
        },
        {
            role = "loop_variable",
            label = "numeric-loop-variable",
            lines = {
                "local token = 17",
                "for token = 1, 2 do",
                "  local inside = token",
                "end",
                "local outside = token",
            },
        },
    }
    for _, case in ipairs(owner_cases) do
        vim.api.nvim_buf_set_lines(buffer, 0, -1, false, case.lines)
        local owner_root = assert(grammar:parse()[1]):root()
        assert(not owner_root:has_error(), case.label .. ": unexpected parser ERROR")
        local owner_members = collector.select(
            collector.discover(buffer, owner_root, adapter, {}), {})
        local root_token = only(owner_members, "local", "token", 1)
        local scoped_token = only(owner_members, case.role, "token", 2)
        local inside = only(owner_members, "local", "inside", 3)
        local outside = only(owner_members, "local", "outside", 5)
        assert(root_token.value_text == "17" and inside.value_text == "token"
            and outside.value_text == "token"
            and root_token.id ~= scoped_token.id
            and type(scoped_token.scope_start_line) == "number"
            and type(scoped_token.scope_end_line) == "number"
            and scoped_token.scope_start_line <= 3
            and scoped_token.scope_end_line >= 3,
            case.label .. ": independent binding or source-owner oracle failed")
        symbols.enrich_members(owner_members, {})
        assert(inside.resolved_symbol
            and inside.resolved_symbol.member_id == scoped_token.id,
            case.label .. ": inside-scope reference did not select lexical binding")
        assert(outside.resolved_symbol
            and outside.resolved_symbol.member_id == root_token.id,
            case.label .. ": expired lexical binding escaped to top-level source")
    end

    vim.api.nvim_buf_delete(buffer, { force = true })
    print("PASS M1 Lua assignment order, parameter/loop ownership and edit/revert oracle")
end

local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL M1 Lua same-line assignment order: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
