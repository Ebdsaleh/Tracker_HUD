-- Checkpoint 295: same-line for lifetime must end at the actual source
-- column, not the end of the line. Public line-based HUD selection is
-- deliberately unchanged. Source-only fixture, not executable validation.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local members = require("tracker_hud.scope_members")
    local model = require("tracker_hud.scope_member_model")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    local adapters = {
        c = require("tracker_hud.adapters.c.init"),
        cpp = require("tracker_hud.adapters.cpp.init"),
    }
    for _, adapter in pairs(adapters) do
        local ok, err = registry.register(adapter)
        assert(ok, tostring(err))
    end
    -- Generic model control: a raw endpoint at the next line's column zero
    -- must remain exact while the inclusive HUD line projection is normalized.
    local raw = { start_line = 2, start_column = 4, end_line = 4, end_column = 0 }
    local records = {}
    model.add(records, {}, "probe", "variable",
        { start_line = 2, start_column = 4, end_line = 2, end_column = 9 },
        { member_is_binding = true, scope_depth = 1,
            scope_range = { start_line = 1, start_column = 0, end_line = 6, end_column = 0 },
            member_visibility_range = raw }, {})
    local probe = assert(records[1])
    assert(probe.visibility_start_line == 2 and probe.visibility_end_line == 3
        and vim.deep_equal(probe.visibility_source_range, raw)
        and probe.visibility_source_range ~= raw, "raw lifetime projection/isolation")
    raw.end_line = 5
    local probe_index = model.index_bindings(records)
    assert(model.resolve_binding_at(probe_index, "probe", 2, 3) == nil
        and model.resolve_binding_at(probe_index, "probe", 2, 4) == probe.id
        and model.resolve_binding_at(probe_index, "probe", 3, 99) == probe.id
        and model.resolve_binding_at(probe_index, "probe", 4, 0) == nil,
        "generic half-open lifetime boundary")
    local legacy = vim.deepcopy(probe)
    legacy.visibility_source_range = nil
    assert(model.resolve_binding_at(model.index_bindings({ legacy }), "probe", 3, 99) == probe.id
        and model.resolve_binding_at(model.index_bindings({ legacy }), "probe", 4, 0) == nil,
        "legacy line-only visibility changed")
    local malformed = vim.deepcopy(probe)
    malformed.visibility_source_range.end_column = nil
    assert(model.resolve_binding_at(model.index_bindings({ malformed }), "probe", 3, 1) == nil,
        "malformed exact lifetime widened to legacy bounds")
    print("PASS generic half-open lifetime projection, immutable copy and legacy fallback")

    local defects = {}
    local function expect(ok, message)
        if not ok then
            defects[#defects + 1] = message
            print("OBSERVED same-line lifetime mismatch " .. message)
        end
    end
    for _, language in ipairs({ "c", "cpp" }) do
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local null = cpp and "nullptr" or "0"
        local release = cpp and "delete ptr;" or "free(ptr);"
        local lines = {
            "// same-line loop lifetime",
            "void example(" .. ptr .. ") {",
            "    ptr = " .. alloc .. ";",
            "    for (" .. ptr .. " = " .. alloc .. "; ptr != " .. null .. "; ) { "
                .. release .. " } " .. release,
            "    " .. release,
            "}",
        }
        local buffer = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
        vim.bo[buffer].filetype = language
        local root = vim.treesitter.get_parser(buffer, language):parse()[1]:root()
        assert(not root:has_error(), language .. ": fixture grammar ERROR")
        print("OBSERVED same-line lifetime grammar " .. language .. ": " .. root:sexpr())
        local ok, err = registry.configure_adapter_for_buffer(language, buffer, {})
        assert(ok, tostring(err))
        local source = members.collect(buffer, root, adapters[language], {})
        local outer, inner
        for _, m in ipairs(source) do
            if m.is_binding and m.name == "ptr" then
                if m.line == 2 then assert(not outer); outer = m
                elseif m.line == 4 then assert(not inner); inner = m
                else error("unexpected binding @" .. m.line) end
            end
        end
        assert(outer and inner and inner.id ~= outer.id and inner.shadows_member_id == outer.id
            and inner.visibility_start_line == 4 and inner.visibility_end_line == 4,
            language .. ": line-level lifetime controls")
        local line = lines[4]
        local _, first_end = assert(line:find(release, 1, true))
        local first = assert(line:find(release, 1, true))
        local second = assert(line:find(release, first_end + 1, true))
        local inside = assert(line:find("ptr", first, true)) - 1
        local outside = assert(line:find("ptr", second, true)) - 1
        local index = model.index_bindings(source)
        local loop
        local function find_loop(node)
            if node:type() == "for_statement" then
                assert(not loop, "unexpected second loop")
                loop = node
            end
            for child in node:iter_children() do find_loop(child) end
        end
        find_loop(root)
        assert(loop, language .. ": missing loop grammar")
        local sr, sc, er, ec = loop:range()
        assert(sr == 3 and er == 3 and inside < ec and outside >= ec,
            language .. ": exact loop boundary control")
        assert(vim.deep_equal(inner.visibility_source_range, {
            start_line = sr + 1, start_column = sc,
            end_line = er + 1, end_column = ec,
        }) and outer.visibility_source_range == nil,
            language .. ": retained half-open visibility range drift")
        assert(model.resolve_binding_at(index, "ptr", 4, ec - 1) == inner.id
            and model.resolve_binding_at(index, "ptr", 4, ec) == outer.id,
            language .. ": exact exclusive endpoint")
        print("PASS " .. language .. " exact loop endpoint @" .. ec)
        local inside_id = model.resolve_binding_at(index, "ptr", 4, inside)
        local outside_id = model.resolve_binding_at(index, "ptr", 4, outside)
        print("OBSERVED same-line lookup " .. language .. " inside=" .. tostring(inside_id)
            .. " outside=" .. tostring(outside_id) .. " outer=" .. outer.id .. " inner=" .. inner.id)
        assert(inside_id == inner.id, language .. ": live loop binding lookup drift")
        expect(outside_id == outer.id, language .. ": expired loop binding selected after closing brace")
        local all = memory.collect(buffer, root, language, #lines, source)
        assert(#all == 5, language .. ": memory observation count")
        local expected_lines = { 3, 4, 4, 4, 5 }
        local predecessors = { false, false, 2, 1, 1 }
        local identity = { outer.id, inner.id, inner.id, outer.id, outer.id }
        for i, fact in ipairs(all) do
            local m = fact.metadata
            assert(fact.source_line == expected_lines[i]
                and m.pointer_predecessor_id == (predecessors[i] and all[predecessors[i]].id or nil),
                language .. ": legacy source relationship drift @" .. i)
            local actual = i <= 2 and m.pointer_binding_member_id or m.pointer_target_member_id
            print("OBSERVED same-line memory " .. language .. " #" .. i .. " actual="
                .. tostring(actual) .. " expected=" .. identity[i])
            expect(actual == identity[i], language .. ": memory identity @" .. i)
            assert(m.ownership == "unknown" and m.live_pointer == "unknown"
                and m.leak_status == "not analyzed", language .. ": runtime state invented")
        end
        for cursor = 1, #lines do
            local prefix = memory.collect(buffer, root, language, cursor, source)
            local visible = {}
            for _, fact in ipairs(all) do
                if fact.source_line <= cursor then visible[#visible + 1] = fact end
            end
            assert(vim.deep_equal(prefix, visible), language .. ": prefix parity @" .. cursor)
        end
        vim.api.nvim_buf_delete(buffer, { force = true })
    end
    assert(#defects == 0, "same-line pointer lifetime mismatches=" .. #defects
        .. " first=" .. tostring(defects[1]))
    print("PASS Tracker_HUD C/C++ pointer same-line lifetime smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL C/C++ pointer same-line lifetime smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
