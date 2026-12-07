-- THUD-QA-002: distinct Lua declarations on one physical line.
-- Static source only. The fixture is parsed, never executed.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root = vim.fn.stdpath("data") .. "/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root) == 1 then vim.opt.runtimepath:append(parser_root) end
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
    local options = { namespace = { prefix = "Hud" }, keymaps = { enabled = false },
        display = "panel", panel_position = "right", panel_size = 52,
        visual_language = { mode = "plain" } }
    tracker.setup(options)
    local config = require("tracker_hud.config").resolve(options)
    vim.o.hidden = true
    local win = api.nvim_get_current_win()
    local failures, observations = {}, 0
    local function expect(ok, message)
        if not ok then
            failures[#failures + 1] = message
            print("THUD-QA-002 MISMATCH " .. message)
        end
    end
    local function group(snapshot, id)
        for _, g in ipairs(snapshot.sections) do if g.id == id then return g end end
        error("missing Recorder group " .. id)
    end
    local function set_all(all)
        if controls.is_enabled("show_all_scope_members") ~= all then
            assert(controls.toggle("show_all_scope_members"))
        end
    end
    local function open(source)
        set_all(false)
        nodes.reset()
        api.nvim_set_current_win(win)
        local buf = api.nvim_create_buf(false, false)
        local ul = vim.bo[buf].undolevels
        vim.bo[buf].undolevels = -1
        api.nvim_buf_set_lines(buf, 0, -1, false, source)
        vim.bo[buf].undolevels = ul
        api.nvim_win_set_buf(win, buf)
        vim.bo[buf].filetype = "lua"
        vim.wo[win].foldenable = false
        vim.wo[win].scrolloff = 0
        assert(not vim.treesitter.get_parser(buf, "lua"):parse()[1]:root():has_error(),
            "fixture parser error")
        return buf
    end
    local function pick(records, kind, name, line)
        local result = {}
        for _, m in ipairs(records) do
            if m.kind == kind and m.name == name and (not line or m.line == line) then
                result[#result + 1] = m
            end
        end
        table.sort(result, function(a, b)
            if a.line ~= b.line then return a.line < b.line end
            return (a.source_start_column or -1) < (b.source_start_column or -1)
        end)
        return result
    end
    local function describe(records)
        local result = {}
        for _, m in ipairs(records) do
            if m.kind == "local" or m.kind == "return_value" then
                local ref = m.resolved_symbol
                result[#result + 1] = m.id .. "@" .. tostring(m.line) .. ":" ..
                    tostring(m.source_start_column) .. "=" .. tostring(m.value_text) ..
                    (ref and ("->" .. tostring(ref.member_id) .. "=" .. tostring(ref.value_text)) or "")
            end
        end
        table.sort(result)
        return table.concat(result, ",")
    end
    local function check(buf, line, column, all, label)
        api.nvim_set_current_win(win)
        set_all(all)
        api.nvim_win_set_cursor(win, { line, column })
        api.nvim_exec_autocmds("CursorMoved", { group = "CodeBlockHUD", buffer = buf, modeline = false })
        local ctx = assert(state.source_context, "missing live context")
        assert(not ctx.unavailable and state.source_bufnr == buf and state.source_winid == win
            and ctx.cursor.line == line and ctx.cursor.column == column + 1, "wrong source publication")
        assert(inspect.set_mode("scope_members"))
        local chosen = all and ctx.all_scope_members or ctx.scope_members
        if not sections.is_expanded("scope_members") then assert(sections.toggle("scope_members")) end
        for _, root in ipairs(tree.build(chosen, ctx)) do nodes.expand_tree(root) end
        assert(hud.update_panel())
        local pw
        for _, w in ipairs(api.nvim_list_wins()) do if hud.is_panel_window(w) then pw = w end end
        assert(pw, "missing HUD panel")
        local pb = api.nvim_win_get_buf(pw)
        local rows = api.nvim_buf_get_lines(pb, 0, -1, false)
        local targets = {}
        for i = 1, #rows do
            api.nvim_win_set_cursor(pw, { i, 0 })
            local target = hud.get_target_at_panel_cursor()
            if target and target.id then targets[target.id] = target end
        end
        api.nvim_set_current_win(win)
        api.nvim_win_set_cursor(win, { line, column })
        local tick = api.nvim_buf_get_changedtick(buf)
        local snapshot = assert(capture.capture_current(config, { include_scope = true,
            include_rendered_text = true, panel_width = api.nvim_win_get_width(pw),
            inspect_mode = inspect.get_mode() }))
        local decoded = vim.json.decode(assert(export.encode(snapshot)))
        local recorded = group(decoded, "scope_members").records
        assert(decoded.source.buffer_id == buf and decoded.source.changedtick == tick
            and decoded.cursor.line == line and decoded.cursor.byte_column == column
            and group(decoded, "scope_members_selection").records[1].show_all == all
            and api.nvim_get_current_win() == win
            and vim.deep_equal(api.nvim_win_get_cursor(win), { line, column })
            and api.nvim_buf_get_changedtick(buf) == tick, "capture source/selection mismatch")
        expect(vim.deep_equal(chosen, recorded), label .. ": live/Recorder model mismatch")
        for _, member in ipairs(chosen) do
            if member.kind == "local" or member.kind == "return_value" then
                local target = targets[member.id]
                expect(target and target.source_line == member.line
                    and target.source_column == member.source_start_column,
                    label .. ": missing/wrong panel position " .. member.id)
            end
        end
        observations = observations + 1
        print("OBSERVED THUD-QA-002 " .. label .. " line=" .. line .. ":" .. column ..
            " all=" .. tostring(all) .. " current=[" .. describe(ctx.scope_members) ..
            "] selected=[" .. describe(recorded) .. "]")
        return { current = ctx.scope_members, all = ctx.all_scope_members, recorded = recorded, ctx = ctx }
    end
    local function pair(records, line, first, second, c1, c2, label)
        local m = pick(records, "local", "value", line)
        expect(#m == 2, label .. ": expected 2 distinct same-line local declarations, got " .. #m)
        if #m ~= 2 then return nil, nil end
        expect(m[1].id ~= m[2].id and m[1].is_binding and m[2].is_binding,
            label .. ": distinct binding identity lost")
        expect(m[1].value_text == first and m[2].value_text == second,
            label .. ": wrong declaration values")
        expect(m[1].source_start_column < m[2].source_start_column
            and m[1].source_start_column <= c1 and c1 < m[1].source_end_column
            and m[2].source_start_column <= c2 and c2 < m[2].source_end_column,
            label .. ": source ranges do not distinguish declarations")
        expect(m[1].scope_depth == m[2].scope_depth, label .. ": same-owner bindings separated")
        return m[1], m[2]
    end
    local function reference(records, kind, name, line, expected, target, label)
        local r = pick(records, kind, name, line)
        expect(#r == 1, label .. ": expected one reference, got " .. #r)
        if #r ~= 1 then return end
        local resolved = r[1].resolved_symbol
        expect(resolved and resolved.value_text == expected,
            label .. ": expected reference value " .. expected .. ", got " ..
                tostring(resolved and resolved.value_text))
        if target then expect(resolved and resolved.member_id == target.id, label .. ": wrong declaration ID") end
        expect(r[1].symbol_state and r[1].symbol_state.member_id == r[1].id,
            label .. ": symbol-state identity mismatch")
    end
    local function inspect_at(result, line, col, target, label)
        if not target then
            expect(false, label .. ": declaration unavailable for Inspect")
            return
        end
        local ok, id = sections.inspect_scope_members({ context = result.ctx, line = line, column = col })
        expect(ok and id == target.id, label .. ": Inspect expected " .. target.id .. ", got " .. tostring(id))
    end
    -- Dot's exact minimal counterexample.
    local source = { "local value = 1; local value = 2", "return value" }
    local c1 = assert(source[1]:find("value", 1, true)) - 1
    local c2 = assert(source[1]:find("value", c1 + 6, true)) - 1
    local b = open(source)
    local downstream = check(b, 2, 7, false, "minimal-current")
    local f, s = pair(downstream.recorded, 1, "1", "2", c1, c2, "minimal-current")
    reference(downstream.recorded, "return_value", "return", 2, "2", s, "minimal-return")
    local all = check(b, 2, 7, true, "minimal-show-all")
    local af, as = pair(all.recorded, 1, "1", "2", c1, c2, "minimal-show-all")
    if f and s and af and as then expect(f.id == af.id and s.id == as.id, "current/all ID drift") end
    reference(all.recorded, "return_value", "return", 2, "2", as, "minimal-all-return")
    local back = check(b, 1, c1, false, "minimal-backward-first")
    local bf, bs = pair(back.recorded, 1, "1", "2", c1, c2, "minimal-backward")
    inspect_at(back, 1, c1, bf, "first-declaration")
    local on = check(b, 1, c2, false, "minimal-second")
    local of, os = pair(on.recorded, 1, "1", "2", c1, c2, "minimal-second")
    inspect_at(on, 1, c2, os, "second-declaration")
    local again = check(b, 2, 7, false, "minimal-repeat")
    expect(vim.deep_equal(again.recorded, downstream.recorded), "backward/Show All roundtrip drift")
    -- Same-line reference order, different-name control, and reformatted source.
    local row = "local value = 1; local early = value; local value = 2; local late = value; local other = 9"
    local r1 = assert(row:find("local value", 1, true)) + 5
    local r2 = assert(row:find("local value", r1 + 1, true)) + 5
    local x = open({ row, "return late" })
    local ordered = check(x, 2, 7, false, "ordered-same-row")
    local first, second = pair(ordered.recorded, 1, "1", "2", r1, r2, "ordered-same-row")
    reference(ordered.recorded, "local", "early", 1, "1", first, "earlier same-row reference")
    reference(ordered.recorded, "local", "late", 1, "2", second, "later same-row reference")
    local other = pick(ordered.recorded, "local", "other", 1)
    expect(#other == 1 and other[1].value_text == "9", "different-name control lost")
    local reformatted = { "local value = 1", "local early = value", "local value = 2",
        "local late = value", "local other = 9", "return late" }
    api.nvim_buf_set_lines(x, 0, -1, false, reformatted)
    local fmt = check(x, 6, 7, false, "reformatted")
    local v1, v2 = pick(fmt.recorded, "local", "value", 1), pick(fmt.recorded, "local", "value", 3)
    expect(#v1 == 1 and #v2 == 1 and v1[1].id ~= v2[1].id, "reformat distinct controls")
    reference(fmt.recorded, "local", "early", 2, "1", v1[1], "reformatted earlier")
    reference(fmt.recorded, "local", "late", 4, "2", v2[1], "reformatted later")
    vim.cmd("silent undo")
    assert(vim.deep_equal(api.nvim_buf_get_lines(x, 0, -1, false), { row, "return late" }),
        "actual undo did not restore fixture")
    local undo = check(x, 2, 7, false, "reformat-undo")
    expect(vim.deep_equal(undo.recorded, ordered.recorded), "undo identity/value parity")
    -- Separate lexical owners and nested shadowing. The outer/inner pairs
    -- must survive Show All, while Current stays in the active lexical owner.
    local nested = { "local function outer()", "    local value = 1; local value = 2",
        "    local function inner()", "        local value = 3; local value = 4",
        "        local inner_copy = value", "        return inner_copy", "    end",
        "    local outer_copy = value", "    return outer_copy", "end", "return outer" }
    local n = open(nested)
    local function columns(row)
        local a = assert(row:find("value", 1, true)) - 1
        return a, assert(row:find("value", a + 6, true)) - 1
    end
    local oc1, oc2 = columns(nested[2])
    local ic1, ic2 = columns(nested[4])
    local ni = check(n, 5, 14, false, "nested-current")
    local i1, i2 = pair(ni.recorded, 4, "3", "4", ic1, ic2, "nested-current")
    reference(ni.recorded, "local", "inner_copy", 5, "4", i2, "nested inner reference")
    expect(#pick(ni.recorded, "local", "value", 2) == 0, "nested current includes outer locals")
    local na = check(n, 5, 14, true, "nested-show-all")
    local o1, o2 = pair(na.recorded, 2, "1", "2", oc1, oc2, "nested-all-outer")
    local ia1, ia2 = pair(na.recorded, 4, "3", "4", ic1, ic2, "nested-all-inner")
    reference(na.recorded, "local", "inner_copy", 5, "4", ia2, "nested all inner reference")
    if o2 and ia1 and ia2 then
        expect(ia1.shadows_member_id == o2.id and ia2.shadows_member_id == o2.id,
            "nested shadow provenance should identify nearest enclosing later binding")
    end
    local no = check(n, 8, 10, false, "nested-outer-current")
    local no1, no2 = pair(no.recorded, 2, "1", "2", oc1, oc2, "nested-outer-current")
    reference(no.recorded, "local", "outer_copy", 8, "2", no2, "nested outer reference")
    expect(#pick(no.recorded, "local", "value", 4) == 0, "expired inner owner leaked")
    local nb = check(n, 5, 14, false, "nested-backward")
    expect(vim.deep_equal(nb.recorded, ni.recorded), "nested backward parity")
    print("THUD-QA-002 semantic observations=" .. observations .. " mismatches=" .. #failures)
    if #failures > 0 then error("THUD-QA-002 semantic regression: " .. #failures .. " mismatch(es)") end
    -- Additional controls after the unchanged 12-observation RED oracle.
    local multi = { "local value, value = 1, 2", "return value" }
    local mc1, mc2 = columns(multi[1])
    local mb = open(multi)
    local mr = check(mb, 2, 7, true, "multiple-name-declaration")
    local mf, ms = pair(mr.recorded, 1, "1", "2", mc1, mc2, "multiple-name-declaration")
    reference(mr.recorded, "return_value", "return", 2, "2", ms, "multiple-name-return")
    local mi = check(mb, 1, mc1, false, "multiple-name-first")
    inspect_at(mi, 1, mc1, mf, "multiple-name-first")
    local mj = check(mb, 1, mc2, false, "multiple-name-second")
    inspect_at(mj, 1, mc2, ms, "multiple-name-second")
    local self_source = { "local value = 1; local value = value", "return value" }
    local sb = open(self_source)
    local sr = check(sb, 2, 7, false, "initializer-prior-binding")
    local sc1, sc2 = columns(self_source[1])
    local sf, ss = pair(sr.recorded, 1, "1", "value", sc1, sc2, "initializer-prior-binding")
    if sf and ss then
        expect(ss.resolved_symbol and ss.resolved_symbol.member_id == sf.id
            and ss.resolved_symbol.value_text == "1", "initializer cannot read its own new binding")
    end
    reference(sr.recorded, "return_value", "return", 2, "value", ss, "initializer downstream")
    local returns = pick(sr.recorded, "return_value", "return", 2)
    expect(#returns == 1 and returns[1].id == "member:::2:return_value:return",
        "unrelated return identity changed")
    if #failures > 0 then error("THUD-QA-002 additional controls: " .. #failures .. " mismatch(es)") end
    print("PASS THUD-QA-002 multiple-name positions, initializer ordering and legacy return identity")
    -- Historical collector compatibility: a cursor prefix is not the
    -- same as Current's opt-in lifetime projection. Keep both inner
    -- declarations after the nested function ends, including their IDs.
    api.nvim_set_current_win(win)
    api.nvim_win_set_buf(win, n)
    local collector = require("tracker_hud.scope_members")
    local adapter = require("tracker_hud.adapters.lua.init")
    local root = assert(vim.treesitter.get_parser(n, "lua"):parse()[1]):root()
    assert(not root:has_error(), "historical compatibility fixture parser error")
    local discovery = collector.discover(n, root, adapter, {})
    local historical = collector.select(discovery, { cursor_line = 8 })
    local direct = collector.collect(n, root, adapter, { cursor_line = 8 })
    local bounded = collector.select(discovery, {
        cursor_line = 8, exclude_expired_positioned_locals = true,
    })
    local historical_all = collector.select(discovery, {})
    local function ids(records, line)
        local found = pick(records, "local", "value", line)
        local result = {}
        for _, m in ipairs(found) do result[#result + 1] = m.id end
        return result
    end
    local expected_inner = ids(na.recorded, 4)
    local expected_outer = ids(na.recorded, 2)
    for _, records in ipairs({ historical, direct, historical_all }) do
        expect(#expected_inner == 2 and #expected_outer == 2
            and vim.deep_equal(ids(records, 4), expected_inner)
            and vim.deep_equal(ids(records, 2), expected_outer),
            "historical discovery must preserve both nested binding pairs")
    end
    expect(#ids(bounded, 4) == 0
        and vim.deep_equal(ids(bounded, 2), expected_outer)
        and vim.deep_equal(ids(no.recorded, 2), expected_outer),
        "explicit Current lifetime projection must exclude only expired local pair")
    if #failures > 0 then error("THUD-QA-002 historical compatibility: " .. #failures .. " mismatch(es)") end
    print("PASS THUD-QA-002 historical collect/select and opt-in Current lifetime compatibility")
    print("PASS Tracker_HUD THUD-QA-002 Lua same-line binding smoke")
end
local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL Tracker_HUD THUD-QA-002: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
