-- Checkpoint 297: dedicated reproducible C/C++ context baseline.
-- Context only, no renderer, no machine-independent latency threshold.
-- Profile normal context collection; direct parity checks run outside timing.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local context = require("tracker_hud.context")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local profile = require("tracker_hud.analysis_profile")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = require("tracker_hud.adapters." .. language .. ".init")
        local ok, err = registry.register(adapter)
        assert(ok, tostring(err))
    end
    for _, language in ipairs({ "c", "cpp" }) do
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local release = cpp and "delete ptr;" or "free(ptr);"
        local lines = { "// memory context profile baseline" }
        local expected_lines = {}
        for i = 1, 24 do
            lines[#lines + 1] = "void example_" .. i .. "(" .. ptr .. ") {"
            lines[#lines + 1] = "    ptr = " .. alloc .. ";"
            expected_lines[#expected_lines + 1] = #lines
            lines[#lines + 1] = "    " .. release
            expected_lines[#expected_lines + 1] = #lines
            lines[#lines + 1] = "}"
        end
        local buffer = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
        vim.bo[buffer].filetype = language
        vim.api.nvim_set_current_buf(buffer)
        local config = {}
        profile.configure({ enabled = true, max_samples = 16, large_jump_lines = 50 })
        profile.reset()
        local retained, retained_copy
        local workload = {
            { line = 3, event = "CursorMoved", count = 1 },
            { line = 4, event = "CursorMoved", count = 2 },
            { line = #lines - 1, event = "CursorMoved", count = 48 },
            { line = 2, event = "CursorMoved", count = 0 },
            { line = #lines - 1, event = "CursorMoved", count = 48 },
            { line = #lines - 1, event = "TextChanged", count = 48, edit = "// edited baseline" },
            { line = #lines - 1, event = "TextChanged", count = 48, edit = lines[1] },
        }
        for i, step in ipairs(workload) do
            if step.edit then
                vim.api.nvim_buf_set_lines(buffer, 0, 1, false, { step.edit })
            end
            vim.api.nvim_win_set_cursor(0, { step.line, 0 })
            local token = assert(profile.begin_refresh(step.event, buffer, { step.line, 0 }))
            local ctx = context.get_cursor_context(buffer, config, { profile_token = token })
            profile.finish_refresh(token, { updated = true })
            local where = language .. " profile step " .. i
            assert(ctx.cursor and ctx.cursor.line == step.line, where .. ": cursor drift")
            local facts = ctx.source_memory_facts
            assert(type(facts) == "table" and #facts == step.count
                and #ctx.heap == step.count and #ctx.events == step.count,
                where .. ": visible observation count")
            local ids = {}
            for _, member in ipairs(ctx.all_scope_members) do
                if member.is_binding and member.kind == "parameter" and member.name == "ptr" then
                    assert(not ids[member.id], where .. ": duplicate parameter identity")
                    ids[member.id] = true
                end
            end
            assert(vim.tbl_count(ids) == 24, where .. ": all-source binding count")
            local root = vim.treesitter.get_parser(buffer, language):parse()[1]:root()
            assert(not root:has_error(), where .. ": grammar ERROR")
            assert(vim.deep_equal(facts, memory.collect(buffer, root, language,
                step.line, ctx.all_scope_members)), where .. ": direct/context parity")
            for j, fact in ipairs(facts) do
                local m = fact.metadata
                assert(fact.source_line == expected_lines[j], where .. ": source order")
                if j % 2 == 1 then
                    assert(ids[m.pointer_binding_member_id], where .. ": producer identity")
                else
                    assert(m.pointer_target_member_id == facts[j - 1].metadata.pointer_binding_member_id
                        and m.pointer_predecessor_id == facts[j - 1].id,
                        where .. ": release predecessor")
                end
                for _, field in ipairs({ "pointer_binding_member_id", "pointer_target_member_id" }) do
                    assert(ctx.heap[j].metadata[field] == m[field]
                        and ctx.events[j].metadata[field] == m[field], where .. ": projection drift")
                end
                assert(m.ownership == "unknown" and m.live_pointer == "unknown"
                    and m.leak_status == "not analyzed", where .. ": fabricated runtime state")
            end
            if i == 3 then
                retained, retained_copy = ctx, vim.deepcopy(facts)
            end
            if retained then
                assert(vim.deep_equal(retained.source_memory_facts, retained_copy),
                    where .. ": retained snapshot mutated")
            end
            print("OBSERVED C-family context profile " .. where .. " facts=" .. #facts)
        end
        local snapshot = profile.snapshot()
        assert(snapshot.refresh_count == #workload, language .. ": refresh count")
        for _, name in ipairs({ "total", "context.parser", "context.configure",
            "context.scope_members", "context.scope_members_all", "context.source_memory",
            "context.heap", "context.events" }) do
            local phase = snapshot.phases[name]
            assert(phase and phase.count == #workload and phase.total_ms >= 0,
                language .. ": missing profile phase " .. name)
        end
        local prefix = "context.source_memory.c_family."
        for _, name in ipairs({ "binding_index", "discover", "sort", "reduce" }) do
            local phase = snapshot.phases[prefix .. name]
            assert(phase and phase.count == 5 and phase.total_ms >= 0,
                language .. ": missing C-family phase " .. name)
        end
        local counters = snapshot.counters
        local expected_work = {
            entries = 147, facts = 147, barriers = 0,
            identity_requests = 144, identity_resolved = 144,
            predecessor_queries = 147, predecessor_candidates = 73,
            predecessor_expired_pruned = 0,
            canonical_agreements = 73, canonical_conflicts = 0,
        }
        for name, total in pairs(expected_work) do
            local work = counters[prefix .. name]
            assert(work and work.count == 5 and work.total == total,
                language .. ": profile work " .. name .. " expected=" .. total
                    .. " actual=" .. tostring(work and work.total))
        end
        local visited = counters[prefix .. "nodes_visited"]
        -- Checkpoint 300/301 fresh discovery baseline after prefix hits:
        -- 2513/2368 node inspections. Forward extension must conserve that
        -- logical workload while avoiding inspection of completed subtrees.
        local reused = counters[prefix .. "discovery_nodes_reused"]
        local reused_entries = counters[prefix .. "discovery_entries_reused"]
        local subtree_hits = counters[prefix .. "discovery_subtree_hits"]
        assert(visited and visited.count == 5 and visited.total > 144
            and reused and reused.count == 5 and reused.total > 0
            and visited.total + reused.total == (cpp and 2368 or 2513),
            language .. ": discovery node conservation")
        assert(reused_entries and reused_entries.count == 5 and reused_entries.total == 3,
            language .. ": forward entry reuse")
        assert(subtree_hits and subtree_hits.count == 5 and subtree_hits.total > 0,
            language .. ": missing completed-subtree hits")
        for name, total in pairs({ hit = 2, expand = 2, miss = 3 }) do
            local work = counters[prefix .. "prefix_cache_" .. name]
            assert(work and work.count == total and work.total == total,
                language .. ": prefix cache " .. name)
        end
        local selected = counters[prefix .. "prefix_selected_facts"]
        assert(selected and selected.count == 7 and selected.total == 195,
            language .. ": visible workload drift")
        local hits = counters["context.scope_members.cross_refresh_reuse_applied"]
        local misses = counters["context.scope_members.cross_refresh_reuse_miss"]
        assert(hits and hits.total == 4 and misses and misses.total == 3,
            language .. ": discovery reuse workload drift")
        print("BEGIN C-family context baseline " .. language .. " lines=" .. #lines
            .. " callables=24 observations=48")
        for _, line in ipairs(profile.format_report({ recent = 7 })) do print(line) end
        print("END C-family context baseline " .. language)
        profile.set_enabled(false)
        vim.api.nvim_buf_delete(buffer, { force = true })
    end
    print("PASS Tracker_HUD C/C++ memory context profile smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL C/C++ memory context profile smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
