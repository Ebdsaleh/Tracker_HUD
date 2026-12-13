-- M1: real-parser source-to-HUD/Inspect/Recorder parity for Lua tables,
-- same-line assignments and nested shadowing. The fixture is never executed.
-- Expectations below are authored from the source text, not collected facts.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local api = vim.api
    local tracker = require("tracker_hud")
    local state = require("tracker_hud.state")
    local hud = require("tracker_hud.hud")
    local sections = require("tracker_hud.hud_sections")
    local controls = require("tracker_hud.hud_controls")
    local nodes = require("tracker_hud.hud_nodes")
    local tree = require("tracker_hud.scope_member_tree")
    local capture = require("tracker_hud.analysis_capture")
    local export = require("tracker_hud.analysis_export")
    local inspect = require("tracker_hud.inspect_mode")
    local config_options = {
        namespace = { prefix = "Hud" }, keymaps = { enabled = false },
        display = "panel", panel_position = "right", panel_size = 52,
        visual_language = { mode = "plain" },
    }
    tracker.setup(config_options)
    local config = require("tracker_hud.config").resolve(config_options)
    vim.o.hidden = true
    local win = api.nvim_get_current_win()

    -- The left-to-right second root binding wins for a later source read;
    -- the nested function shadows it, but does not rewrite the root value.
    local source = {
        "local seed = 7; local seed = 9",
        "local bucket = { left = 11, right = seed }",
        "local function transform(arg)",
        "  local seed = arg",
        "  local point = { exact = 3, symbolic = seed }",
        "  seed = arg",
        "  return seed",
        "end",
        "return seed",
    }
    local buf = api.nvim_create_buf(false, false)
    api.nvim_buf_set_lines(buf, 0, -1, false, source)
    api.nvim_win_set_buf(win, buf)
    vim.bo[buf].filetype = "lua"
    vim.wo[win].foldenable = false
    vim.wo[win].scrolloff = 0
    local grammar = assert(vim.treesitter.get_parser(buf, "lua"))
    local root = assert(grammar:parse()[1]):root()
    assert(not root:has_error(), "valid source unexpectedly has parser ERROR")
    local counts = { table_constructor = 0, field = 0 }
    local function visit(node)
        if counts[node:type()] ~= nil then counts[node:type()] = counts[node:type()] + 1 end
        for child in node:iter_children() do visit(child) end
    end
    visit(root)
    assert(counts.table_constructor == 2 and counts.field == 4,
        "independent syntax oracle: two table literals and four explicit fields")

    local function set_all(enabled)
        if controls.is_enabled("show_all_scope_members") ~= enabled then
            assert(controls.toggle("show_all_scope_members"))
        end
    end
    local function records(snapshot, id)
        for _, group in ipairs(snapshot.sections) do
            if group.id == id then return group.records end
        end
        error("missing Recorder group " .. id)
    end
    local function find(members, kind, name, line)
        local found = {}
        for _, member in ipairs(members or {}) do
            if member.kind == kind and member.name == name
                and (not line or member.line == line) then
                found[#found + 1] = member
            end
        end
        table.sort(found, function(a, b)
            return (a.source_start_column or -1) < (b.source_start_column or -1)
        end)
        return found
    end
    local visits = 0
    local function check(line, col, all, label)
        api.nvim_set_current_win(win)
        set_all(all)
        api.nvim_win_set_cursor(win, { line, col })
        api.nvim_exec_autocmds("CursorMoved", {
            group = "CodeBlockHUD", buffer = buf, modeline = false,
        })
        local ctx = assert(state.source_context, label .. ": missing live context")
        assert(not ctx.unavailable and state.source_bufnr == buf
            and state.source_winid == win and ctx.cursor.line == line
            and ctx.cursor.column == col + 1, label .. ": stale/foreign context")
        assert(inspect.set_mode("scope_members"))
        if not sections.is_expanded("scope_members") then
            assert(sections.toggle("scope_members"))
        end
        local chosen = all and ctx.all_scope_members or ctx.scope_members
        for _, node in ipairs(tree.build(chosen, ctx)) do nodes.expand_tree(node) end
        assert(hud.update_panel())
        local panel
        for _, w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then panel = w end
        end
        assert(panel, label .. ": no rendered HUD panel")
        local targets = {}
        for row = 1, api.nvim_buf_line_count(api.nvim_win_get_buf(panel)) do
            api.nvim_win_set_cursor(panel, { row, 0 })
            local target = hud.get_target_at_panel_cursor()
            if target and target.id then targets[target.id] = target end
        end
        api.nvim_set_current_win(win)
        api.nvim_win_set_cursor(win, { line, col })
        local changedtick = api.nvim_buf_get_changedtick(buf)
        local snapshot = assert(capture.capture_current(config, {
            include_scope = true, include_rendered_text = true,
            panel_width = api.nvim_win_get_width(panel),
            inspect_mode = inspect.get_mode(),
        }))
        local decoded = vim.json.decode(assert(export.encode(snapshot)))
        assert(decoded.source.buffer_id == buf
            and decoded.source.changedtick == changedtick
            and decoded.cursor.line == line and decoded.cursor.byte_column == col
            and records(decoded, "scope_members_selection")[1].show_all == all
            and api.nvim_get_current_win() == win
            and vim.deep_equal(api.nvim_win_get_cursor(win), { line, col })
            and api.nvim_buf_get_changedtick(buf) == changedtick,
            label .. ": Recorder changed source/view")
        local recorded = records(decoded, "scope_members")
        assert(vim.deep_equal(chosen, recorded),
            label .. ": live HUD and Recorder semantic model differ")
        for _, member in ipairs(chosen) do
            if member.kind == "local" or member.kind == "return_value" then
                local target = targets[member.id]
                assert(target and target.source_line == member.line
                    and target.source_column == member.source_start_column,
                    label .. ": missing/wrong panel source target " .. member.id)
            end
        end
        visits = visits + 1
        return { context = ctx, members = recorded, tick = changedtick }
    end

    -- Independent negative oracle: a nested field initializer is a source
    -- expression, not proof of the type of an outer same-named variable.
    -- Current Scope Members may omit the nearer nested lexical binding.
    local probe_symbols = require("tracker_hud.symbol_state")
    local probe_members = probe_symbols.enrich_members({
        {
            id = "outer-seed", kind = "local", name = "seed",
            line = 1, value_text = "9", value_kind = "number",
            type_label = "number", is_binding = true,
            binding_identity = "source_position",
        },
        {
            id = "nested-field", kind = "field", name = "symbolic",
            line = 5, value_text = "seed", value_node_type = "identifier",
            scope_depth = 2, scope_start_line = 5, scope_end_line = 5,
        },
    }, {})
    assert(probe_members[2].value_text == "seed"
        and probe_members[2].resolved_symbol == nil
        and probe_members[2].symbol_state.type_label == "<unknown>",
        "nested field source must not inherit an outer numeric type")

    -- Separate table-field and assignment source oracles, on the real panel.
    local table_view = check(2, 22, true, "table-field-show-all")
    local left = find(table_view.members, "field", "left", 2)
    local right = find(table_view.members, "field", "right", 2)
    assert(#left == 1 and #right == 1
        and left[1].value_text == "11" and right[1].value_text == "seed",
        "table source fields must remain distinct literal and reference facts")

    local after = check(9, 8, false, "root-current")
    local root_seed = find(after.members, "local", "seed", 1)
    assert(#root_seed == 2 and root_seed[1].id ~= root_seed[2].id
        and root_seed[1].value_text == "7" and root_seed[2].value_text == "9",
        "source oracle: two distinct ordered root seed bindings")
    local returned = find(after.members, "return_value", "return", 9)
    assert(#returned == 1 and returned[1].resolved_symbol
        and returned[1].resolved_symbol.member_id == root_seed[2].id
        and returned[1].resolved_symbol.value_text == "9",
        "root return must refer to later root seed=9")
    assert(#find(after.members, "local", "seed", 4) == 0,
        "expired function shadow leaked into root Current view")

    local inside = check(7, 9, false, "nested-current")
    local nested = find(inside.members, "local", "seed", 4)
    assert(#nested == 1 and nested[1].id ~= root_seed[2].id
        and nested[1].value_text == "arg",
        "nested seed retains the source expression arg, not a numeric execution")
    assert(#find(inside.members, "local", "seed", 1) == 0,
        "outer root bindings leaked into nested Current view")
    local all = check(7, 9, true, "nested-show-all")
    local outer_all = find(all.members, "local", "seed", 1)
    assert(#outer_all == 2 and outer_all[2].id == root_seed[2].id
        and #find(all.members, "local", "seed", 4) == 1,
        "Show All must retain both root and nested source identities")
    local assignment = find(all.members, "assignment", "seed", 6)
    assert(#assignment == 1 and assignment[1].value_text == "arg",
        "same-function source assignment must preserve unknown parameter expression")
    local nested_at = assert(source[4]:find("seed", 1, true)) - 1
    local ok, selected = sections.inspect_scope_members({
        context = all.context, line = 4, column = nested_at,
    })
    assert(ok and selected == nested[1].id,
        "Inspect must resolve nested seed to its own source binding")

    -- Real edit then undo: an old literal must not survive a changed buffer.
    api.nvim_buf_set_lines(buf, 0, 1, false,
        { "local seed = 7; local seed = 10" })
    local edited = check(9, 8, false, "edited-root")
    assert(edited.tick ~= after.tick,
        "edit must advance source revision")
    local edit_seed = find(edited.members, "local", "seed", 1)
    assert(#edit_seed == 2 and edit_seed[2].value_text == "10",
        "edited root seed must be 10, not stale 9")
    vim.cmd("silent undo")
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf, 0, -1, false), source),
        "undo did not restore original Lua source")
    local restored = check(9, 8, false, "undo-root")
    local restored_seed = find(restored.members, "local", "seed", 1)
    assert(#restored_seed == 2 and restored_seed[2].value_text == "9",
        "undo failed to restore original seed=9 evidence")
    local field_before = find(after.members, "field", "symbolic", 5)
    local field_after = find(restored.members, "field", "symbolic", 5)
    assert(#field_before == 1 and #field_after == 1
        and field_before[1].id == field_after[1].id
        and field_before[1].value_text == "seed"
        and field_after[1].value_text == "seed"
        and field_before[1].symbol_state.type_label == "<unknown>"
        and field_after[1].symbol_state.type_label == "<unknown>"
        and field_before[1].resolved_symbol == nil
        and field_after[1].resolved_symbol == nil,
        "nested symbolic field must retain unknown type through edit/undo")
    -- Keep the strict original oracle. On failure, report the first exact
    -- differing field so source-identity bugs are not hidden by weaker tests.
    -- This is an observation-only diagnostic: no source, HUD, or model writes.
    if not vim.deep_equal(restored.members, after.members) then
        local function first_difference(a, b, path, depth)
            if vim.deep_equal(a, b) then return nil end
            if type(a) ~= "table" or type(b) ~= "table" or depth >= 16 then
                return { path = path, before = a, restored = b }
            end
            local keys, seen = {}, {}
            for key in pairs(a) do
                if not seen[key] then keys[#keys + 1], seen[key] = key, true end
            end
            for key in pairs(b) do
                if not seen[key] then keys[#keys + 1], seen[key] = key, true end
            end
            table.sort(keys, function(x, y)
                return tostring(x) < tostring(y)
            end)
            for _, key in ipairs(keys) do
                local found = first_difference(a[key], b[key],
                    path .. "[" .. tostring(key) .. "]", depth + 1)
                if found then return found end
            end
            return { path = path, before = a, restored = b }
        end
        local diff = first_difference(after.members, restored.members, "members", 0)
        local function printable(value)
            if value == nil then return "<nil>" end
            if type(value) == "table" then
                return vim.inspect(value):sub(1, 180)
            end
            return tostring(value):sub(1, 180)
        end
        local function identity_list(members)
            local result = {}
            for index, member in ipairs(members) do
                result[index] = tostring(member.id or "<missing id>")
            end
            return result
        end
        print("OBSERVED M1 undo first mismatch " .. vim.json.encode({
            path = diff.path,
            before = printable(diff.before),
            restored = printable(diff.restored),
            before_count = #after.members,
            restored_count = #restored.members,
            before_ids = identity_list(after.members),
            restored_ids = identity_list(restored.members),
            before_changedtick = after.tick,
            restored_changedtick = restored.tick,
        }))
    end
    assert(vim.deep_equal(restored.members, after.members),
        "edit/undo changed original source/member identity")
    set_all(false)
    api.nvim_buf_delete(buf, { force = true })
    print("OBSERVED M1 Lua live/table oracle: tables=2 fields=4 visits="
        .. visits .. " fields=left:11,right:seed assignment=seed:arg"
        .. " root_seed=9 edited_seed=10 restored_seed=9")
    print("PASS M1 Lua source/Inspect/Recorder parity, table syntax, shadow and edit/undo")
end

local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL M1 Lua live/table oracle: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
