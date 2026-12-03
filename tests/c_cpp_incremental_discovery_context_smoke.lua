-- Checkpoint 302: ordinary HUD context advances the accepted discovery
-- session. No direct session supplied by this test. Preserve the 300 cache
-- hit path and compare all source facts against standalone fresh collection.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local context = require("tracker_hud.context")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local profile = require("tracker_hud.analysis_profile")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    local prefix = "context.source_memory.c_family."
    local expected = {
        c = { [8] = { 1240, 281, 959 }, [24] = { 10248, 841, 9407 } },
        cpp = { [8] = { 1168, 265, 903 }, [24] = { 9648, 793, 8855 } },
    }
    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = require("tracker_hud.adapters." .. language .. ".init")
        assert(registry.register(adapter))
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local release = cpp and "delete ptr;" or "free(ptr);"
        for _, count in ipairs({ 8, 24 }) do
            local lines = { "// callable discovery workload" }
            for i = 1, count do
                lines[#lines + 1] = "void example_" .. i .. "(" .. ptr .. ") {"
                lines[#lines + 1] = "    ptr = " .. alloc .. ";"
                lines[#lines + 1] = "    " .. release
                lines[#lines + 1] = "}"
            end
            local buf = vim.api.nvim_create_buf(false, true)
            vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
            vim.bo[buf].filetype = language
            vim.api.nvim_set_current_buf(buf)
            local config = {}
            profile.configure({ enabled = true, max_samples = 32 })
            local totals = { fresh = 0, inspected = 0, reused = 0, identities = 0 }
            local retained, saved
            local function refresh(line, status, expected_count)
                vim.api.nvim_win_set_cursor(0, { line, 0 })
                profile.reset()
                local token = assert(profile.begin_refresh("CursorMoved", buf, { line, 0 }))
                local ctx = context.get_cursor_context(buf, config, { profile_token = token })
                profile.finish_refresh(token, { updated = true })
                local counters = profile.snapshot().counters
                local function work(name)
                    local value = counters[prefix .. name]
                    return value and value.total
                end
                local where = language .. " callables=" .. count .. " line=" .. line
                assert(work("prefix_cache_" .. status) == 1, where .. ": expected " .. status)
                local root = vim.treesitter.get_parser(buf, language):parse()[1]:root()
                assert(not root:has_error(), where .. ": grammar ERROR")
                local fresh = {}
                local facts = memory.collect(buf, root, language, line, ctx.all_scope_members, {
                    profile_prefix = "reference",
                    profile_counter = function(name, value) fresh[name] = value end,
                })
                assert(vim.deep_equal(ctx.source_memory_facts, facts)
                    and #facts == expected_count and #ctx.heap == expected_count
                    and #ctx.events == expected_count, where .. ": context parity")
                for i, fact in ipairs(facts) do
                    assert(ctx.heap[i].id == fact.id and ctx.events[i].id == "event:" .. fact.id,
                        where .. ": projection identity")
                    assert(ctx.heap[i].metadata.pointer_predecessor_id == fact.metadata.pointer_predecessor_id
                        and ctx.events[i].metadata.pointer_predecessor_id == fact.metadata.pointer_predecessor_id,
                        where .. ": projection lineage")
                    local m = fact.metadata
                    assert(m.allocation_success == "unknown" and m.ownership == "unknown"
                        and m.live_pointer == "unknown" and m.leak_status == "not analyzed",
                        where .. ": invented runtime state")
                end
                if status == "hit" then
                    assert(work("nodes_visited") == nil and work("discovery_nodes_reused") == nil,
                        where .. ": covered prefix performed discovery")
                else
                    local inspected, reused = work("nodes_visited"), work("discovery_nodes_reused")
                    assert(inspected and reused and inspected + reused == fresh["reference.nodes_visited"],
                        where .. ": conservation")
                    assert(work("identity_requests") == (status == "miss" and expected_count or 2)
                        and work("identity_resolved") == work("identity_requests"),
                        where .. ": canonical identity work")
                    assert(work("discovery_entries_reused") == (status == "miss" and 0 or expected_count - 2),
                        where .. ": raw entry reuse")
                    for _, field in ipairs({ "facts", "entries", "barriers", "predecessor_queries",
                        "predecessor_candidates", "predecessor_expired_pruned",
                        "canonical_agreements", "canonical_conflicts" }) do
                        assert(work(field) == fresh["reference." .. field], where .. ": " .. field)
                    end
                    totals.fresh = totals.fresh + fresh["reference.nodes_visited"]
                    totals.inspected = totals.inspected + inspected
                    totals.reused = totals.reused + reused
                    totals.identities = totals.identities + work("identity_requests")
                end
                if retained then
                    assert(vim.deep_equal(retained.source_memory_facts, saved),
                        where .. ": retained context mutation")
                end
                return ctx
            end
            for i = 1, count do
                local ctx = refresh(1 + 4*i, i == 1 and "miss" or "expand", 2*i)
                if i == 1 then retained, saved = ctx, vim.deepcopy(ctx.source_memory_facts) end
                -- Return to a covered position, then advance again. The hit
                -- must not reset the raw discovery session's high-water mark.
                if i < count then refresh(1, "hit", 0) end
            end
            local e = expected[language][count]
            assert(totals.fresh == e[1] and totals.inspected == e[2]
                and totals.reused == e[3] and totals.identities == 2*count,
                language .. ": ordinary context workload mismatch")
            print("OBSERVED incremental context " .. language .. " callables=" .. count
                .. " fresh_nodes=" .. totals.fresh .. " inspected_nodes=" .. totals.inspected
                .. " reused_nodes=" .. totals.reused .. " identity_requests=" .. totals.identities)
            refresh(#lines, "hit", 2*count)
            -- New revision must rebuild the raw frontier, not reuse stale
            -- evidence. Same-length comment edits isolate semantic parity.
            vim.api.nvim_buf_set_lines(buf, 0, 1, false, { "// revised discovery workload" })
            refresh(#lines, "miss", 2*count)
            vim.api.nvim_buf_set_lines(buf, 0, 1, false, { lines[1] })
            refresh(#lines, "miss", 2*count)
            assert(vim.deep_equal(retained.source_memory_facts, saved), language .. ": historical facts")
            profile.set_enabled(false)
            vim.api.nvim_buf_delete(buf, { force = true })
        end
    end
    print("PASS Tracker_HUD C/C++ incremental discovery context smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL incremental discovery context smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
