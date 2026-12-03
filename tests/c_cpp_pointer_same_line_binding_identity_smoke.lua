-- Checkpoint 296: distinct declarations must survive same-line discovery,
-- preserve independent IDs, and never shadow via an expired sibling loop.
-- Source evidence only; these statements are not executed.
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
    -- Generic identity control, independent of adapter grammar:
    -- same range deduplicates, distinct columns remain distinct, and
    -- independently discovered subsets produce the same canonical IDs.
    local records, seen = {}, {}
    local state = {
        member_is_binding = true, member_binding_identity = "source_position",
        scope_depth = 1,
        scope_range = { start_line = 1, start_column = 0, end_line = 5, end_column = 0 },
    }
    local left = { start_line = 2, start_column = 3, end_line = 2, end_column = 8 }
    local right = { start_line = 2, start_column = 13, end_line = 2, end_column = 18 }
    model.add(records, seen, "same", "variable", left, state, {})
    model.add(records, seen, "same", "variable", right, state, {})
    model.add(records, seen, "same", "variable", left, state, {})
    assert(#records == 2 and records[1].id ~= records[2].id,
        "generic positioned binding identity collision")
    local subset = {}
    model.add(subset, {}, "same", "variable", right, state, {})
    assert(subset[1].id == records[2].id, "identity depends on discovery order")
    local index = model.index_bindings(records)
    assert(model.resolve_binding_at(index, "same", 2, 3) == records[1].id
        and model.resolve_binding_at(index, "same", 2, 13) == records[2].id,
        "generic same-line source order")
    local legacy = {}
    model.add(legacy, {}, "same", "variable", 2, state, {})
    assert(legacy[1].id == "member:1:5:2:variable:same",
        "legacy line-only ID drift")
    local logical, logical_seen = {}, {}
    local default_state = vim.deepcopy(state)
    default_state.member_binding_identity = nil
    model.add(logical, logical_seen, "same", "variable", left, default_state, {})
    model.add(logical, logical_seen, "same", "variable", right, default_state, {})
    assert(#logical == 1 and logical[1].id == legacy[1].id
        and logical[1].source_start_column == 3 and logical[1].is_binding,
        "default logical binding compatibility drift")

    local schema = require("tracker_hud.adapters.scope_member_schema")
    local contract = require("tracker_hud.constructs.contract")
    local role = schema.named("probe", "name", "variable",
        { binding_mutability = "unknown", binding_identity = "source_position" })
    assert(role.member.binding_identity == "source_position"
        and contract.validate_member_spec(role.member), "positioned identity schema contract")
    for _, bad in ipairs({ true, "unknown", {} }) do
        local invalid = vim.deepcopy(role.member)
        invalid.binding_identity = bad
        assert(not contract.validate_member_spec(invalid), "invalid binding identity accepted")
    end
    local invalid = vim.deepcopy(role.member)
    invalid.mutability = nil
    assert(not contract.validate_member_spec(invalid), "nonbinding identity opt-in accepted")
    local default_role = schema.rule("probe", "variable", { binding_mutability = "conditional" })
    assert(default_role.member.binding_identity == nil
        and contract.validate_member_spec(default_role.member), "default role contract")
    for language, adapter in pairs(adapters) do
        local count = 0
        for _, spec in ipairs(adapter.scope_members.symbols) do
            if spec.syntax.node_type == "init_declarator" and spec.member.kind == "variable" then
                assert(spec.member.binding_identity == "source_position",
                    language .. ": missing initialized variable identity opt-in")
                count = count + 1
            end
        end
        assert(count == 2, language .. ": initialized variable role count")
    end
    print("PASS explicit source-position identity policy and default logical binding compatibility")
    local summaries, summary_seen = {}, {}
    local nonbinding = vim.deepcopy(state)
    nonbinding.member_is_binding = false
    model.add(summaries, summary_seen, "same", "variable", left, nonbinding, {})
    model.add(summaries, summary_seen, "same", "variable", right, nonbinding, {})
    assert(#summaries == 1 and summaries[1].id == legacy[1].id,
        "non-binding summary compatibility drift")
    print("PASS generic positioned binding identities, deduplication and legacy compatibility")

    local defects = {}
    local function expect(ok, message)
        if not ok then
            defects[#defects + 1] = message
            print("OBSERVED same-line binding mismatch " .. message)
        end
    end
    for _, language in ipairs({ "c", "cpp" }) do
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local null = cpp and "nullptr" or "0"
        local release = cpp and "delete ptr;" or "free(ptr);"
        local loop = "for (" .. ptr .. " = " .. alloc .. "; ptr != " .. null
            .. "; ) { " .. release .. " }"
        local lines = {
            "// same-line sibling binding identity",
            "void example(" .. ptr .. ") {",
            "    ptr = " .. alloc .. ";",
            "    " .. loop .. " " .. loop .. " { " .. ptr .. " = " .. alloc
                .. "; " .. release .. " } " .. release,
            "    " .. release,
            "}",
        }
        local buffer = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
        vim.bo[buffer].filetype = language
        local root = vim.treesitter.get_parser(buffer, language):parse()[1]:root()
        assert(not root:has_error(), language .. ": fixture grammar ERROR")
        local ok, err = registry.configure_adapter_for_buffer(language, buffer, {})
        assert(ok, tostring(err))
        local cols, loops = {}, {}
        local function inspect(node)
            if node:type() == "init_declarator" then
                local row, col = node:start()
                assert(row == 3, language .. ": initializer line drift")
                cols[#cols + 1] = col
            elseif node:type() == "for_statement" then
                local sr, sc, er, ec = node:range()
                assert(sr == 3 and er == 3, language .. ": loop line drift")
                loops[#loops + 1] = { start_line = 4, start_column = sc,
                    end_line = 4, end_column = ec }
            end
            for child in node:iter_children() do inspect(child) end
        end
        inspect(root)
        assert(#cols == 3 and #loops == 2 and cols[1] < cols[2] and cols[2] < cols[3]
            and loops[1].end_column < loops[2].start_column
            and loops[2].end_column < cols[3], language .. ": source grammar controls")
        print("OBSERVED same-line declarations " .. language .. " columns=" .. table.concat(cols, ","))
        local discovery = members.discover(buffer, root, adapters[language])
        local source = members.select(discovery, {})
        assert(vim.deep_equal(source, members.collect(buffer, root, adapters[language], {})),
            language .. ": direct/shared parity")
        local outer, by_col, used = nil, {}, {}
        for _, m in ipairs(source) do
            if m.is_binding and m.name == "ptr" then
                if m.line == 2 then assert(not outer); outer = m
                else
                    assert(m.line == 4 and not by_col[m.source_start_column],
                        language .. ": unexpected or duplicate source position")
                    by_col[m.source_start_column] = m
                end
                expect(not used[m.id], language .. ": duplicate canonical ID " .. m.id)
                used[m.id] = true
                print("OBSERVED same-line binding " .. language .. " @" .. m.line .. ":"
                    .. m.source_start_column .. " id=" .. m.id .. " shadows=" .. tostring(m.shadows_member_id))
            end
        end
        assert(outer and outer.kind == "parameter", language .. ": enclosing control")
        expect(vim.tbl_count(by_col) == 3, language .. ": lost same-line declarations")
        local expected_ids = { outer.id }
        for i, col in ipairs(cols) do
            local m = by_col[col]
            expect(m ~= nil, language .. ": missing declaration #" .. i)
            if m then
                expect(m.shadows_member_id == outer.id,
                    language .. ": wrong shadow target #" .. i)
                assert(vim.deep_equal(m.visibility_source_range, loops[i]),
                    language .. ": exact lifetime drift #" .. i)
                if i == 3 then
                    assert(m.visibility_source_range == nil,
                        language .. ": ordinary block gained structural lifetime")
                end
                expected_ids[i + 1] = m.id
            end
        end
        local all = memory.collect(buffer, root, language, #lines, source)
        local legacy = memory.collect(buffer, root, language, #lines)
        assert(#all == 9 and #legacy == 9, language .. ": memory count drift")
        local bindings = { 1, 2, 2, 3, 3, 4, 4, 1, 1 }
        local predecessors = { false, false, 2, false, 4, false, 6, 1, 1 }
        local producers = { [1] = true, [2] = true, [4] = true, [6] = true }
        for i, fact in ipairs(all) do
            local m = fact.metadata
            local actual = producers[i] and m.pointer_binding_member_id or m.pointer_target_member_id
            local expected = expected_ids[bindings[i]]
            print("OBSERVED same-line binding memory " .. language .. " #" .. i
                .. " actual=" .. tostring(actual) .. " expected=" .. tostring(expected))
            expect(expected ~= nil and actual == expected, language .. ": identity #" .. i)
            assert(m.pointer_predecessor_id == (predecessors[i] and all[predecessors[i]].id or nil),
                language .. ": legacy predecessor drift #" .. i)
            -- The source-only relation remains invariant. Only canonical
            -- evidence status, like the IDs themselves, is evidence-dependent.
            local bare = legacy[i].metadata
            local canonical, bare_canonical
            if not producers[i] then
                canonical, bare_canonical = "agreement", "unavailable"
            end
            assert(m.pointer_predecessor_canonical_status == canonical
                and bare.pointer_predecessor_canonical_status == bare_canonical,
                language .. ": canonical evidence status #" .. i)
            assert(bare.pointer_binding_member_id == nil and bare.pointer_target_member_id == nil,
                language .. ": standalone invented binding identity #" .. i)
            local stripped = vim.deepcopy(fact)
            stripped.metadata.pointer_binding_member_id = nil
            stripped.metadata.pointer_target_member_id = nil
            stripped.metadata.pointer_predecessor_canonical_status = bare_canonical
            assert(vim.deep_equal(stripped, legacy[i]), language .. ": legacy fact drift #" .. i)
        end
        local index = model.index_bindings(source)
        for i, col in ipairs(cols) do
            local expected = expected_ids[i + 1]
            expect(expected ~= nil and model.resolve_binding_at(index, "ptr", 4, col) == expected,
                language .. ": declaration lookup #" .. i)
        end
        for cursor = 1, #lines do
            local prefix, visible = memory.collect(buffer, root, language, cursor, source), {}
            for _, fact in ipairs(all) do
                if fact.source_line <= cursor then visible[#visible + 1] = fact end
            end
            assert(vim.deep_equal(prefix, visible), language .. ": prefix parity @" .. cursor)
        end
        vim.api.nvim_buf_delete(buffer, { force = true })
    end
    assert(#defects == 0, "same-line binding identity mismatches=" .. #defects
        .. " first=" .. tostring(defects[1]))
    print("PASS Tracker_HUD C/C++ same-line binding identity smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL C/C++ same-line binding identity smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
