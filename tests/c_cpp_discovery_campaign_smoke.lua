-- Checkpoint 306: integrated campaign acceptance, including the largest
-- accepted fixture in ordinary HUD context. All production optimizations
-- must coexist with exact fresh-collector parity and prefix isolation.
-- Timed collector sweeps compare fresh vs all optimizations, not HUD latency.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local context = require("tracker_hud.context")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local profile = require("tracker_hud.analysis_profile")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    local prefix = "context.source_memory.c_family."
    local clock = (vim.uv or vim.loop).hrtime
    -- Fresh inspections, actual inspections, reused inspections,
    -- fresh dispatches, optimized dispatches.
    local expected = {
        c = { [8] = {1240,281,959,1268,323}, [24] = {10248,841,9407,10524,1163},
            [96] = {158496,3361,155135,163056,8111} },
        cpp = { [8] = {1168,265,903,1196,307}, [24] = {9648,793,8855,9924,1115},
            [96] = {149184,3169,146015,153744,7919} },
    }
    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = require("tracker_hud.adapters." .. language .. ".init")
        assert(registry.register(adapter))
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local release = cpp and "delete ptr;" or "free(ptr);"
        for _, count in ipairs({ 8, 24, 96 }) do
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
            local totals = { fresh = 0, inspected = 0, reused = 0, identities = 0,
                fresh_dispatch = 0, dispatch = 0, future = 0, fresh_future = 0,
                copies = 0, shared = 0, replay = 0, raw = 0, fresh_identities = 0 }
            local retained, saved
            local expected_facts = {}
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
                    for _, name in ipairs({ "nodes_visited", "discovery_nodes_reused",
                        "discovery_dispatches", "discovery_snapshot_entries",
                        "discovery_snapshot_record_copies", "discovery_replay_record_copies",
                        "predecessor_queries" }) do
                        assert(work(name) == nil, where .. ": covered prefix performed " .. name)
                    end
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
                    local copies = work("discovery_snapshot_record_copies")
                    local shared = work("discovery_snapshot_records_shared")
                    local replay = work("discovery_replay_record_copies")
                    local raw = work("discovery_snapshot_entries")
                    assert(raw == expected_count and copies + shared == raw
                        and shared == replay and shared == work("discovery_entries_reused"),
                        where .. ": immutable record accounting")
                    assert(copies == (status == "miss" and expected_count or 2),
                        where .. ": redundant snapshot copies")
                    local dispatch, future = work("discovery_dispatches"), work("discovery_future_rejected")
                    assert(dispatch == inspected + future + work("discovery_subtree_hits"),
                        where .. ": visitor partition")
                    assert(future == (line < #lines and 1 or 0), where .. ": future boundary")
                    totals.fresh_dispatch = totals.fresh_dispatch + fresh["reference.discovery_dispatches"]
                    totals.dispatch = totals.dispatch + dispatch
                    totals.fresh_future = totals.fresh_future + fresh["reference.discovery_future_rejected"]
                    totals.future = totals.future + future
                    totals.copies = totals.copies + copies
                    totals.shared = totals.shared + shared
                    totals.replay = totals.replay + replay
                    totals.raw = totals.raw + raw
                    totals.fresh_identities = totals.fresh_identities + fresh["reference.identity_requests"]
                end
                if retained then
                    assert(vim.deep_equal(retained.source_memory_facts, saved),
                        where .. ": retained context mutation")
                end
                return ctx
            end
            for i = 1, count do
                local ctx = refresh(1 + 4*i, i == 1 and "miss" or "expand", 2*i)
                expected_facts[i] = vim.deepcopy(ctx.source_memory_facts)
                if i == 1 then retained, saved = ctx, vim.deepcopy(ctx.source_memory_facts) end
                -- Return to a covered position, then advance again. The hit
                -- must not reset the raw discovery session's high-water mark.
                if i < count then refresh(1, "hit", 0) end
            end
            local e = expected[language][count]
            assert(totals.fresh == e[1] and totals.inspected == e[2]
                and totals.reused == e[3] and totals.identities == 2*count
                and totals.fresh_dispatch == e[4] and totals.dispatch == e[5]
                and totals.fresh_future == count*(count-1)/2 and totals.future == count-1
                and totals.raw == count*(count+1) and totals.copies == 2*count
                and totals.shared == count*(count-1) and totals.replay == totals.shared
                and totals.fresh_identities == totals.raw,
                language .. ": integrated context workload mismatch")
            print(string.format("OBSERVED campaign context %s callables=%d fresh_nodes=%d inspected_nodes=%d reused_nodes=%d fresh_dispatches=%d actual_dispatches=%d fresh_future=%d actual_future=%d fresh_identities=%d actual_identities=%d raw_snapshot_entries=%d snapshot_copies=%d snapshot_shared=%d replay_copies=%d",
                language,count,totals.fresh,totals.inspected,totals.reused,totals.fresh_dispatch,
                totals.dispatch,totals.fresh_future,totals.future,totals.fresh_identities,
                totals.identities,totals.raw,totals.copies,totals.shared,totals.replay))
            local final = refresh(#lines, "hit", 2*count)

            -- Same fixture, same parser root and immutable evidence for
            -- both timed modes. Exclude context construction and parity
            -- checks from timings. Each sweep starts with a fresh session.
            local root = vim.treesitter.get_parser(buf, language):parse()[1]:root()
            local source = final.all_scope_members
            local original = vim.deepcopy(source)
            local function sweep(incremental)
                local session = incremental and memory.new_discovery_session() or nil
                local elapsed = 0
                for i = 1, count do
                    local started = clock()
                    local facts = memory.collect(buf,root,language,1+4*i,source,
                        {discovery_session=session})
                    elapsed = elapsed + (clock()-started)/1e6
                    assert(vim.deep_equal(facts, expected_facts[i]), language .. ": campaign timed parity")
                end
                assert(vim.deep_equal(source,original), language .. ": source evidence mutation")
                return elapsed
            end
            sweep(false); sweep(true)
            local timings = {{},{}}
            for trial = 1,3 do
                for _, mode in ipairs(trial%2 == 1 and {1,2} or {2,1}) do
                    collectgarbage("collect")
                    timings[mode][trial] = sweep(mode==2)
                end
            end
            table.sort(timings[1]); table.sort(timings[2])
            print(string.format("OBSERVED campaign timing %s callables=%d fresh_median_ms=%.3f optimized_median_ms=%.3f fresh_min_ms=%.3f fresh_max_ms=%.3f optimized_min_ms=%.3f optimized_max_ms=%.3f trials=3",
                language,count,timings[1][2],timings[2][2],timings[1][1],timings[1][3],timings[2][1],timings[2][3]))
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
    print("PASS Tracker_HUD C/C++ integrated discovery campaign smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL integrated discovery campaign smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
