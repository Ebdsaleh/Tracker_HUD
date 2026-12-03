-- Checkpoint 303: quantify the remaining cost of incremental discovery.
-- Timings describe this machine/run only; deterministic work is the gate.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    local uv = vim.uv or vim.loop
    local clock = uv.hrtime
    local function add(t, k, v) t[k] = (t[k] or 0) + v end
    local function median(values)
        table.sort(values)
        return values[math.floor((#values + 1) / 2)]
    end
    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = require("tracker_hud.adapters." .. language .. ".init")
        assert(registry.register(adapter))
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local release = cpp and "delete ptr;" or "free(ptr);"
        for _, count in ipairs({ 8, 24, 96 }) do
            local lines = { "// callable discovery cost workload" }
            for i = 1, count do
                lines[#lines+1] = "void example_" .. i .. "(" .. ptr .. ") {"
                lines[#lines+1] = "    ptr = " .. alloc .. ";"
                lines[#lines+1] = "    " .. release
                lines[#lines+1] = "}"
            end
            local buf = vim.api.nvim_create_buf(false, true)
            vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
            vim.bo[buf].filetype = language
            assert(registry.configure_adapter_for_buffer(language, buf, {}))
            local root = vim.treesitter.get_parser(buf, language):parse()[1]:root()
            assert(not root:has_error(), language .. ": grammar ERROR")
            local source = members.collect(buf, root, adapter, {})
            local original = vim.deepcopy(source)
            local where = language .. " callables=" .. count
            local expected = {}
            local function sweep(incremental, instrument)
                local session = incremental and memory.new_discovery_session() or nil
                local totals, phases, max_snapshot, max_slots = {}, {}, 0, 0
                local elapsed = 0
                for i = 1, count do
                    -- Keep the checkpoint 303 full-copy incremental path
                    -- reproducible after the 304 snapshot optimization.
                    local opts = { discovery_session = session, profile_prefix = "cost",
                        copy_full_discovery_snapshot = true, retain_future_dispatches = true }
                    local work = {}
                    if instrument then
                        opts.profile_counter = function(name, value)
                            local key = assert(name:match("^cost%.(.+)$"))
                            assert(work[key] == nil, "duplicate counter " .. key)
                            work[key] = value
                        end
                        opts.profile_begin = function() return clock() end
                        opts.profile_end = function(name, started)
                            add(phases, name:sub(6), (clock() - started) / 1e6)
                        end
                    end
                    local started = clock()
                    local facts = memory.collect(buf, root, language, 1 + 4*i, source, opts)
                    elapsed = elapsed + (clock() - started) / 1e6
                    assert(#facts == 2*i, where .. ": fact count")
                    if instrument and not incremental then
                        expected[i] = facts
                    else
                        assert(vim.deep_equal(facts, expected[i]), where .. ": fact parity @" .. i)
                    end
                    if instrument then
                        local hits = work.discovery_subtree_hits or 0
                        assert(work.discovery_dispatches == work.nodes_visited
                            + work.discovery_future_rejected + hits,
                            where .. ": dispatch partition @" .. i)
                        assert(work.entries == 2*i and work.facts == 2*i and work.barriers == 0
                            and work.predecessor_queries == 2*i and work.canonical_conflicts == 0,
                            where .. ": semantic work @" .. i)
                        if incremental then
                            assert(work.discovery_snapshot_record_copies == 2*i
                                and work.discovery_snapshot_records_shared == 0
                                and work.discovery_snapshot_entries == 2*i
                                and work.discovery_entries_reused == 2*(i-1)
                                and work.discovery_replay_record_copies == 2*(i-1)
                                and work.identity_requests == 2 and work.identity_resolved == 2,
                                where .. ": copy/identity work @" .. i)
                            assert(work.discovery_snapshot_slots > 0
                                and work.discovery_snapshot_slots <= i + 1,
                                where .. ": maximal subtree slots @" .. i)
                            max_snapshot = math.max(max_snapshot, work.discovery_snapshot_entries)
                            max_slots = math.max(max_slots, work.discovery_snapshot_slots)
                        else
                            assert(work.discovery_snapshot_entries == nil
                                and work.identity_requests == 2*i,
                                where .. ": fresh work @" .. i)
                        end
                        for key, value in pairs(work) do add(totals, key, value) end
                    end
                end
                assert(vim.deep_equal(source, original), where .. ": source evidence mutated")
                return elapsed, totals, phases, max_snapshot, max_slots
            end
            local _, fresh, fp = sweep(false, true)
            local _, inc, ip, max_snapshot, max_slots = sweep(true, true)
            assert(inc.nodes_visited + inc.discovery_nodes_reused == fresh.nodes_visited
                and inc.nodes_visited * 2 < fresh.nodes_visited,
                where .. ": inspection conservation")
            assert(inc.discovery_snapshot_entries == count*(count+1)
                and inc.discovery_replay_record_copies == count*(count-1)
                and inc.identity_requests == 2*count and max_snapshot == 2*count,
                where .. ": cumulative copy workload")
            assert(ip.discovery_snapshot and ip.discovery_snapshot >= 0
                and not fp.discovery_snapshot, where .. ": snapshot phase")
            print(string.format("OBSERVED discovery cost %s fresh_nodes=%d inspected_nodes=%d reused_nodes=%d fresh_dispatches=%d incremental_dispatches=%d fresh_future=%d incremental_future=%d subtree_hits=%d snapshot_entries=%d replay_copies=%d max_snapshot_entries=%d max_slots=%d",
                where, fresh.nodes_visited, inc.nodes_visited, inc.discovery_nodes_reused,
                fresh.discovery_dispatches, inc.discovery_dispatches,
                fresh.discovery_future_rejected, inc.discovery_future_rejected,
                inc.discovery_subtree_hits, inc.discovery_snapshot_entries,
                inc.discovery_replay_record_copies, max_snapshot, max_slots))
            print(string.format("OBSERVED discovery phases %s fresh_index=%.3f fresh_discover=%.3f fresh_sort=%.3f fresh_reduce=%.3f incremental_index=%.3f incremental_discover=%.3f incremental_snapshot=%.3f incremental_sort=%.3f incremental_reduce=%.3f ms",
                where, fp.binding_index, fp.discover, fp.sort, fp.reduce,
                ip.binding_index, ip.discover, ip.discovery_snapshot, ip.sort, ip.reduce))
            -- Warm both paths above; alternate order across three timed
            -- sweeps. No callbacks during timed collection. Parity and GC
            -- occur outside measured calls; no forced GC between calls.
            local fresh_times, inc_times = {}, {}
            for trial = 1, 3 do
                for _, incremental in ipairs(trial % 2 == 1 and { false, true } or { true, false }) do
                    collectgarbage("collect")
                    local elapsed = sweep(incremental, false)
                    assert(elapsed >= 0, where .. ": clock")
                    local times = incremental and inc_times or fresh_times
                    times[#times+1] = elapsed
                end
            end
            local fm, im = median(fresh_times), median(inc_times)
            print(string.format("OBSERVED discovery timing %s fresh_median_ms=%.3f incremental_median_ms=%.3f fresh_min_ms=%.3f fresh_max_ms=%.3f incremental_min_ms=%.3f incremental_max_ms=%.3f trials=3",
                where, fm, im, fresh_times[1], fresh_times[3], inc_times[1], inc_times[3]))
            vim.api.nvim_buf_delete(buf, { force = true })
        end
    end
    print("PASS Tracker_HUD C/C++ incremental discovery cost smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL incremental discovery cost smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
