-- M1 draft: source-grounded Lua binding/ownership oracles.
-- Real parser/Neovim run required before this can be declared validated.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local registry = require("tracker_hud.adapters.registry")
    local collector = require("tracker_hud.scope_members")
    local adapter = require("tracker_hud.adapters.lua.init")
    registry.clear()
    local accepted, why = registry.register(adapter)
    assert(accepted, "Lua adapter register failed: " .. tostring(why))

    local source = {
        "local value = 1; local value = 2",
        "local function example(arg)",
        "  local value = arg",
        "  repeat",
        "    local inner = value",
        "    value = inner",
        "  until value == 0",
        "  return value",
        "end",
        "local container = { left = 10, right = 20 }",
        "return value",
    }
    local buffer = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, source)
    vim.bo[buffer].filetype = "lua"
    local grammar = assert(vim.treesitter.get_parser(buffer, "lua"),
        "Lua grammar unavailable in trusted profile")
    local root = assert(grammar:parse()[1]):root()
    assert(not root:has_error(), "well-formed M1 binding source has parser errors")
    local discovery = collector.discover(buffer, root, adapter, {})
    local all = collector.select(discovery, {})

    local function find(records, kind, name, line)
        local out = {}
        for _, member in ipairs(records or {}) do
            if member.kind == kind and member.name == name
                and (line == nil or member.line == line) then
                out[#out + 1] = member
            end
        end
        table.sort(out, function(a, b)
            return (a.source_start_column or 0) < (b.source_start_column or 0)
        end)
        return out
    end

    local first = find(all, "local", "value", 1)
    assert(#first == 2 and first[1].id ~= first[2].id,
        "two same-line source locals must have distinct identities")
    assert(first[1].value_text == "1" and first[2].value_text == "2"
        and first[1].source_start_column < first[2].source_start_column,
        "independent left-to-right source literal oracle mismatch")
    local nested = find(all, "local", "value", 3)
    assert(#nested == 1 and nested[1].id ~= first[2].id,
        "nested function must own independent shadow binding")
    local inner = find(all, "local", "inner", 5)
    assert(#inner == 1 and inner[1].is_binding == true,
        "repeat-body local must retain a lexical binding")
    assert(inner[1].scope_start_line <= 5 and inner[1].scope_end_line >= 5,
        "repeat-body binding scope must contain its declaration")
    local parameters = find(all, "parameter", "arg", 2)
    assert(#parameters >= 1, "function parameter arg must be source-visible")

    -- A discovery listing is not identical to a current-cursor lifetime view.
    -- This exact opt-in filter is established by the historical QA-002 test.
    local after = collector.select(discovery, {
        cursor_line = #source,
        scope_depth = 0,
        exclude_expired_positioned_locals = true,
    })
    assert(#find(after, "local", "value", 3) == 0
        and #find(after, "local", "inner", 5) == 0,
        "nested/repeat bindings must not leak into top-level current scope")

    -- No source expression evaluation: a parameter source value of 'arg'
    -- is a reference/unknown runtime value, not a known numeric result.
    assert(nested[1].value_text == "arg",
        "nested local should retain source expression, not invent runtime value")
    print("OBSERVED M1 Lua binding source facts " .. vim.json.encode({
        root_locals = { first[1].value_text, first[2].value_text },
        distinct = first[1].id ~= first[2].id,
        nested_owner = nested[1].scope_depth,
        repeat_owner = inner[1].scope_depth,
        parameter_count = #parameters,
        filtered_current = #find(after, "local", "inner", 5),
    }))
    vim.api.nvim_buf_delete(buffer, { force = true })
    print("PASS M1 Lua source-grounded same-line/shadow/repeat binding oracles")
end

local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL M1 Lua binding oracle: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
