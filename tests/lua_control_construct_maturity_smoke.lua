-- M1 draft: independent Lua syntax/construct oracle, no source execution.
-- Candidate until a development branch is owner-approved and a real parser run passes.
-- Place in tests/ only after branch authorization; preserve the existing runner.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local adapter = require("tracker_hud.adapters.lua.init")
    local parser = require("tracker_hud.constructs.parser")

    -- Oracle is independent of the HUD collector: exact line/byte structure
    -- is authored here, not obtained from the adapter's output.
    local source = {
        "local outer = 2",
        "repeat",
        "  local inner = outer",
        "  if outer > 0 then",
        "    outer = outer - 1",
        "  else",
        "    break",
        "  end",
        "until outer == 0",
        "local after = outer",
    }
    local buffer = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, source)
    vim.bo[buffer].filetype = "lua"
    local grammar = assert(vim.treesitter.get_parser(buffer, "lua"),
        "Lua parser unavailable: only run this in the approved trusted profile")
    local tree = assert(grammar:parse()[1], "Lua parser returned no syntax tree")
    local root = tree:root()
    assert(not root:has_error(), "well-formed source has Tree-sitter ERROR node")

    local nodes = {}
    local function visit(node)
        local kind = node:type()
        nodes[kind] = nodes[kind] or {}
        nodes[kind][#nodes[kind] + 1] = node
        for child in node:iter_children() do visit(child) end
    end
    visit(root)

    local function unique_node(kind, source_line)
        local all = nodes[kind] or {}
        assert(#all == 1, "expected one " .. kind .. "; observed " .. #all)
        local start_row, _, end_row = all[1]:range()
        assert(start_row + 1 == source_line,
            kind .. " unexpectedly starts on line " .. tostring(start_row + 1))
        assert(end_row + 1 >= source_line,
            kind .. " invalid source range end " .. tostring(end_row + 1))
        return all[1]
    end

    local repeat_node = unique_node("repeat_statement", 2)
    local if_node = unique_node("if_statement", 4)
    assert(parser.match_node(adapter, repeat_node),
        "declared Lua repeat_statement no longer matches the active adapter")
    assert(parser.match_node(adapter, if_node),
        "declared Lua if_statement no longer matches the active adapter")

    local repeated = assert(parser.parse_node(adapter, repeat_node, buffer))
    local branched = assert(parser.parse_node(adapter, if_node, buffer))
    assert(repeated.construct and repeated.construct.kind == "loop"
        and repeated.scope and repeated.scope.kind == "lexical"
        and branched.construct and branched.construct.kind == "branch",
        "source loop/branch semantic classifications changed")

    -- These are mapping-inventory observations, not proof of missing HUD support.
    -- Real grammar node identities for 'break' and 'goto' are intentionally
    -- retained in the output rather than guessed as a feature defect.
    local break_kind, goto_kind = nil, nil
    for kind, all in pairs(nodes) do
        if kind:find("break", 1, true) and #all > 0 then break_kind = kind end
    end
    local goto_source = { "do", "  goto done", "  ::done::", "end" }
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, goto_source)
    local second = assert(grammar:parse()[1]):root()
    assert(not second:has_error(), "valid goto source contains parser ERROR")
    local function visit_goto(node)
        local kind = node:type()
        if kind:find("goto", 1, true) then goto_kind = kind end
        for child in node:iter_children() do visit_goto(child) end
    end
    visit_goto(second)
    assert(goto_kind, "expected a goto-bearing grammar node for goto statement")
    print("OBSERVED M1 Lua mapping inventory " .. vim.json.encode({
        break_kind = break_kind or "not_named_by_grammar",
        goto_kind = goto_kind,
        explicit_break = adapter.construct_specs[break_kind or ""] ~= nil,
        explicit_goto = adapter.construct_specs[goto_kind] ~= nil,
    }))

    -- Malformed source must not be silently certified as a valid AST.
    local malformed = { "repeat", "  local = ", "until" }
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, malformed)
    assert(assert(grammar:parse()[1]):root():has_error(),
        "malformed negative control unexpectedly parsed without ERROR")
    vim.api.nvim_buf_delete(buffer, { force = true })
    print("PASS M1 Lua repeat/branch source oracles, mapping inventory and malformed control")
end

local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL M1 Lua construct oracle: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
