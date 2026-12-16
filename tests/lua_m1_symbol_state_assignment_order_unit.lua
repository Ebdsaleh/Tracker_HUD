-- M1 bounded unit oracle: source-order assignment identity is not runtime execution.
-- Runs with Lua 5.4 and the source module; also usable in Neovim's Lua runtime.
package.path = "lua/?.lua;lua/?/init.lua;" .. package.path
local symbol_state = require("tracker_hud.symbol_state")

local function source_member(id, kind, name, line, col, value, node_type, last_col)
    return {
        id = id, kind = kind, name = name, line = line,
        source_start_column = col, source_end_line = line,
        source_end_column = last_col,
        value_text = value, value_node_type = node_type,
        is_binding = kind == "local",
        binding_identity = kind == "local" and "source_position" or nil,
    }
end

local function resolved_ref(member)
    return member.resolved_symbol and member.resolved_symbol.member_id or nil
end

local function check_later_same_line()
    -- Source: local value = 1
    --         local before = value; value = "later"
    --         local after = value
    local original = source_member("root-value", "local", "value", 1, 6, "1", "number", 15)
    local earlier = source_member("before", "local", "before", 2, 6, "value", "identifier", 20)
    local assignment = source_member("assigned", "assignment", "value", 2, 22, '"later"', "string", 37)
    local downstream = source_member("after", "local", "after", 3, 6, "value", "identifier", 19)
    symbol_state.enrich_members({ original, earlier, assignment, downstream }, {})
    assert(resolved_ref(earlier) == original.id,
        "future same-line assignment incorrectly selected before its source position")
    assert(resolved_ref(downstream) == assignment.id,
        "next-line source reference must see preceding assignment")
end

local function check_earlier_same_line()
    -- Source: local value = 1
    --         value = "new"; local observed = value
    local original = source_member("root", "local", "value", 1, 6, "1", "number", 15)
    local assignment = source_member("prior-assignment", "assignment", "value", 2, 0, '"new"', "string", 13)
    local observed = source_member("observed", "local", "observed", 2, 21, "value", "identifier", 37)
    symbol_state.enrich_members({ original, assignment, observed }, {})
    assert(resolved_ref(observed) == assignment.id,
        "earlier same-line assignment must remain available")
end

local function check_unpositioned_same_line()
    -- Without column evidence, same-row order is unproved, so do not guess.
    local original = source_member("root", "local", "value", 1, 6, "1", "number", 15)
    local current = source_member("current", "local", "before", 2, 6, "value", "identifier", 20)
    local unpositioned = source_member("unknown-order", "assignment", "value", 2, nil, "2", "number", nil)
    symbol_state.enrich_members({ original, current, unpositioned }, {})
    assert(resolved_ref(current) == original.id,
        "missing assignment position must not establish same-row precedence")
end

local function check_later_line()
    local original = source_member("root", "local", "value", 1, 6, "1", "number", 15)
    local current = source_member("current", "local", "before", 2, 6, "value", "identifier", 20)
    local future = source_member("future", "assignment", "value", 3, 0, "2", "number", 9)
    symbol_state.enrich_members({ original, current, future }, {})
    assert(resolved_ref(current) == original.id,
        "a following line must never affect an earlier source reference")
end

local function check_positioned_local_control()
    -- Keep the earlier positional-local source order and initialization semantics.
    local first = source_member("first", "local", "value", 1, 6, "1", "number", 15)
    local second = source_member("second", "local", "value", 1, 23, "value", "identifier", 37)
    local following = source_member("following", "local", "result", 2, 6, "value", "identifier", 20)
    symbol_state.enrich_members({ first, second, following }, {})
    assert(resolved_ref(second) == first.id,
        "same-line later local initializer must read the earlier binding")
    assert(resolved_ref(following) == second.id,
        "following line must resolve the second same-line local")
end

local function check_field_uncertainty_control()
    local original = source_member("root", "local", "seed", 1, 6, "9", "number", 15)
    original.type_label = "number"
    original.value_kind = "number"
    local field = source_member("field", "field", "symbolic", 5, 21, "seed", "identifier", 34)
    symbol_state.enrich_members({ original, field }, {})
    assert(resolved_ref(field) == nil and field.symbol_state.type_label == "<unknown>",
        "source field must not inherit an unrelated numeric type")
end


local function check_same_row_assignment_precedence()
    -- Source: local value = 1
    --         value = "first"; value = "second"; local observed = value
    -- A source snapshot's collection order must not change which source
    -- assignment is the latest predecessor when coordinates are present.
    local original = source_member("root", "local", "value", 1, 6, "1", "number", 15)
    local first = source_member("first-assignment", "assignment", "value", 2, 0,
        '"first"', "string", 15)
    local second = source_member("second-assignment", "assignment", "value", 2, 17,
        '"second"', "string", 33)
    local observed = source_member("observed", "local", "observed", 2, 41,
        "value", "identifier", 57)
    -- Deliberately supply candidate records in reverse source order.
    symbol_state.enrich_members({ original, second, first, observed }, {})
    assert(resolved_ref(observed) == second.id,
        "same-row assignments must resolve by source position, not record order")
end


local function check_ownerless_reference_rejects_nested_assignment()
    -- The top-level use is after the function, not inside its lexical owner.
    -- A nested assignment's presence in Show All is not evidence that the
    -- top-level value was changed by execution of the function.
    local root = source_member("root", "local", "value", 1, 6, "1", "number", 15)
    local inner = source_member("nested-assignment", "assignment", "value", 4, 2,
        "3", "number", 17)
    inner.scope_start_line, inner.scope_start_column = 2, 0
    inner.scope_end_line, inner.scope_end_column = 6, 3
    local outside = source_member("outside-return", "return_value", "return", 7, 7,
        "value", "identifier", 12)
    -- The owner of a root/top-level reference can be absent. It must not
    -- borrow a nested assignment from a different lexical range.
    symbol_state.enrich_members({ root, inner, outside }, {})
    assert(resolved_ref(outside) == root.id,
        "nested assignment leaked into ownerless top-level source reference")
end

local function check_same_owner_nested_assignment_control()
    local root = source_member("root", "local", "value", 1, 6, "1", "number", 15)
    local inner = source_member("nested-assignment", "assignment", "value", 4, 2,
        "3", "number", 17)
    inner.scope_start_line, inner.scope_start_column = 2, 0
    inner.scope_end_line, inner.scope_end_column = 6, 3
    local inside = source_member("inside-ref", "return_value", "return", 5, 9,
        "value", "identifier", 14)
    inside.scope_start_line, inside.scope_start_column = 2, 0
    inside.scope_end_line, inside.scope_end_column = 6, 3
    symbol_state.enrich_members({ root, inner, inside }, {})
    assert(resolved_ref(inside) == inner.id,
        "same-owner prior assignment was incorrectly excluded")
end

local function check_incomplete_assignment_position_unknown()
    local root = source_member("root", "local", "value", 1, 6, "1", "number", 15)
    local incomplete = source_member("partial-write", "assignment", "value", 2, 0,
        "unknown", "identifier", nil)
    incomplete.source_end_line = nil -- source completion evidence unavailable
    local before_completion = source_member("current", "local", "before", 2, 20,
        "value", "identifier", 34)
    symbol_state.enrich_members({ root, incomplete, before_completion }, {})
    assert(resolved_ref(before_completion) == root.id,
        "unknown assignment completion must not prove same-line precedence")
end


local function check_parameter_scope_owner()
    -- Source-time oracle:
    --   local arg = 17
    --   local function example(arg)
    --     local inside = arg
    --   end
    --   local outside = arg
    -- The argument parameter is lexical to the function. Its value is
    -- runtime-unknown; even its source identity cannot escape to line 5.
    local root = source_member("root-arg", "local", "arg", 1, 6,
        "17", "number", 14)
    local param = source_member("function-arg", "parameter", "arg", 2, 23,
        nil, nil, 26)
    param.scope_depth = 1
    param.scope_start_line, param.scope_start_column = 2, 0
    param.scope_end_line, param.scope_end_column = 4, 3
    local inside = source_member("inside", "local", "inside", 3, 8,
        "arg", "identifier", 25)
    inside.scope_depth = 1
    inside.scope_start_line, inside.scope_start_column = 2, 0
    inside.scope_end_line, inside.scope_end_column = 4, 3
    local outside = source_member("outside", "local", "outside", 5, 6,
        "arg", "identifier", 20)
    symbol_state.enrich_members({ root, param, inside, outside }, {})
    assert(resolved_ref(inside) == param.id,
        "inside function must resolve parameter source binding")
    assert(resolved_ref(outside) == root.id,
        "function parameter leaked into an outside source reference")
end

local function check_loop_variable_scope_owner()
    -- Source-time oracle:
    --   local index = 17
    --   for index = 1, 2 do
    --     local inside = index
    --   end
    --   local outside = index
    local root = source_member("root-index", "local", "index", 1, 6,
        "17", "number", 16)
    local loop = source_member("loop-index", "loop_variable", "index", 2, 4,
        nil, nil, 9)
    loop.scope_depth = 1
    loop.scope_start_line, loop.scope_start_column = 2, 0
    loop.scope_end_line, loop.scope_end_column = 4, 3
    local inside = source_member("inside-loop", "local", "inside", 3, 8,
        "index", "identifier", 27)
    inside.scope_depth = 1
    inside.scope_start_line, inside.scope_start_column = 2, 0
    inside.scope_end_line, inside.scope_end_column = 4, 3
    local outside = source_member("outside-loop", "local", "outside", 5, 6,
        "index", "identifier", 24)
    symbol_state.enrich_members({ root, loop, inside, outside }, {})
    assert(resolved_ref(inside) == loop.id,
        "inside loop must resolve the loop variable source binding")
    assert(resolved_ref(outside) == root.id,
        "loop variable leaked into an outside source reference")
end


local function check_incomplete_positioned_local_not_prior()
    -- Recovery / malformed-source oracle: when a positioned declaration
    -- has no trusted initializer-completion position, do not infer that
    -- it precedes another same-line use merely from its line number.
    -- Missing end line, end column, or reference column are independent
    -- uncertainty cases, not evidence of completed initialization.
    local cases = {
        { "missing end line", nil, 40, 6 },
        { "missing end column", 2, nil, 6 },
        { "missing reference column", 2, 40, nil },
    }
    for _, case in ipairs(cases) do
        local root = source_member("root", "local", "value", 1, 6,
            "1", "number", 15)
        local incomplete = source_member("incomplete", "local", "value",
            2, 29, "compute()", "function_call", case[3])
        incomplete.source_end_line = case[2]
        local earlier = source_member("earlier", "local", "observed",
            2, case[4], "value", "identifier", 27)
        symbol_state.enrich_members({ root, incomplete, earlier }, {})
        assert(resolved_ref(earlier) == root.id,
            case[1] .. ": incomplete positioned local became a proven predecessor")
    end
end

local function run()
    check_incomplete_positioned_local_not_prior()
    check_parameter_scope_owner()
    check_loop_variable_scope_owner()
    check_ownerless_reference_rejects_nested_assignment()
    check_same_owner_nested_assignment_control()
    check_incomplete_assignment_position_unknown()
    check_same_row_assignment_precedence()
    check_later_same_line()
    check_earlier_same_line()
    check_unpositioned_same_line()
    check_later_line()
    check_positioned_local_control()
    check_field_uncertainty_control()
    print("PASS Lua M1 symbol-state assignment source-order unit")
end

local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL Lua M1 symbol-state assignment order: " .. tostring(err) .. "\n")
    if vim and vim.cmd then vim.cmd("cquit 1") else os.exit(1) end
elseif vim and vim.cmd then
    vim.cmd("qa!")
end
