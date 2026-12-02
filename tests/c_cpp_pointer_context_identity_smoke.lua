-- Checkpoint 294: the ordinary cursor context must consume canonical
-- all-source binding evidence and preserve it through Heap and Events.
-- Source-only semantics; no execution, alias, ownership or leak inference.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local context = require("tracker_hud.context")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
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

    local defects = {}
    local function expect(ok, message)
        if not ok then
            defects[#defects + 1] = message
            print("OBSERVED pointer context mismatch " .. message)
        end
    end

    for _, language in ipairs({ "c", "cpp" }) do
        local cpp = language == "cpp"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local ptr = cpp and "int *" or "void *"
        local null = cpp and "nullptr" or "0"
        local function release(name)
            return cpp and ("delete " .. name .. ";") or ("free(" .. name .. ");")
        end
        local lines = {
            "// canonical pointer context",
            "void example(" .. ptr .. "ptr) {",
            "    ptr = " .. alloc .. ";",
            "    " .. release("ptr"),
            "    {",
            "        " .. ptr .. "ptr = " .. alloc .. ";",
            "        " .. release("ptr"),
            "    }",
            "    " .. release("ptr"),
            "    ptr = " .. null .. ";",
            "    " .. release("ptr"),
            "}",
        }
        local buffer = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
        vim.bo[buffer].filetype = language
        vim.api.nvim_set_current_buf(buffer)
        local expected = {
            { line = 3, binding = 2 },
            { line = 4, target = 2, predecessor = 1 },
            { line = 6, binding = 6 },
            { line = 7, target = 6, predecessor = 3 },
            { line = 9, target = 2, predecessor = 1 },
            { line = 11, target = 2 },
        }
        local retained, retained_copy
        for revision = 1, 2 do
            local name = revision == 1 and "ptr" or "renamed"
            if revision == 2 then
                local edited = {}
                for i, line in ipairs(lines) do
                    edited[i] = line:gsub("ptr", name)
                end
                vim.api.nvim_buf_set_lines(buffer, 0, -1, false, edited)
            end
            local root = vim.treesitter.get_parser(buffer, language):parse()[1]:root()
            assert(not root:has_error(), language .. ": fixture grammar ERROR")
            local ok, err = registry.configure_adapter_for_buffer(language, buffer, {})
            assert(ok, tostring(err))
            local source = members.collect(buffer, root, adapters[language], {})
            local by_line = {}
            for _, member in ipairs(source) do
                if member.is_binding and member.name == name then
                    assert(not by_line[member.line], "duplicate canonical binding")
                    by_line[member.line] = member.id
                end
            end
            assert(vim.tbl_count(by_line) == 2 and by_line[2] and by_line[6],
                language .. ": canonical source bindings missing")
            local all = memory.collect(buffer, root, language, #lines, source)
            assert(#all == #expected, language .. ": direct observation count")
            for i, record in ipairs(expected) do
                local fact = all[i]
                assert(fact.source_line == record.line
                    and fact.metadata.pointer_binding_member_id == by_line[record.binding]
                    and fact.metadata.pointer_target_member_id == by_line[record.target]
                    and fact.metadata.pointer_predecessor_id ==
                        (record.predecessor and all[record.predecessor].id or nil),
                    language .. ": certified direct control @" .. record.line)
            end
            -- Forward, backward and revisited cursor positions; all-source
            -- records must retain historical bindings outside the current view.
            for _, cursor in ipairs({ 2, 3, 4, 6, 7, 9, 11, 7, 2, 11 }) do
                vim.api.nvim_win_set_cursor(0, { cursor, 4 })
                local ctx = context.get_cursor_context(buffer, {})
                local where = language .. " revision=" .. revision .. " cursor=" .. cursor
                assert(ctx.cursor and ctx.cursor.line == cursor, where .. ": context cursor drift")
                assert(vim.deep_equal(ctx.all_scope_members, source), where .. ": all-source drift")
                local visible = {}
                for _, fact in ipairs(all) do
                    if fact.source_line <= cursor then visible[#visible + 1] = fact end
                end
                local facts = ctx.source_memory_facts
                assert(type(facts) == "table" and #facts == #visible, where .. ": fact count drift")
                assert(#ctx.heap == #visible and #ctx.events == #visible, where .. ": projection count drift")
                for i, fact in ipairs(visible) do
                    local actual = facts[i]
                    local heap, event = ctx.heap[i], ctx.events[i]
                    assert(actual.id == fact.id and heap.id == fact.id
                        and event.id == "event:" .. fact.id, where .. ": source ID drift")
                    for _, field in ipairs({ "pointer_binding_member_id", "pointer_target_member_id" }) do
                        expect(actual.metadata[field] == fact.metadata[field], where .. ": context " .. field)
                        expect(heap.metadata[field] == fact.metadata[field], where .. ": Heap " .. field)
                        expect(event.metadata[field] == fact.metadata[field], where .. ": Events " .. field)
                    end
                    local legacy = vim.deepcopy(actual)
                    legacy.metadata.pointer_binding_member_id = fact.metadata.pointer_binding_member_id
                    legacy.metadata.pointer_target_member_id = fact.metadata.pointer_target_member_id
                    assert(vim.deep_equal(legacy, fact), where .. ": nonidentity fact drift")
                    assert(actual.metadata.ownership == "unknown"
                        and actual.metadata.live_pointer == "unknown"
                        and actual.metadata.leak_status == "not analyzed", where .. ": invented runtime state")
                end
                print("OBSERVED pointer context " .. where .. " facts=" .. #visible)
                if revision == 1 and cursor == 11 and not retained then
                    retained, retained_copy = ctx, vim.deepcopy(ctx.source_memory_facts)
                end
            end
        end
        assert(retained and vim.deep_equal(retained.source_memory_facts, retained_copy),
            language .. ": edit mutated historical context facts")
        vim.api.nvim_buf_delete(buffer, { force = true })
    end
    assert(#defects == 0, "pointer context identity mismatches=" .. #defects
        .. " first=" .. tostring(defects[1]))
    print("PASS Tracker_HUD C/C++ pointer context identity smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL C/C++ pointer context identity smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
