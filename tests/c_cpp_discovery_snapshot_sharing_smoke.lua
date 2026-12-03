-- Checkpoint 304: compare immutable raw snapshot sharing to the
-- checkpoint 303 full-copy incremental reference. Never share reducer
-- output or discovery wrappers with retained raw snapshots.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local frontier = require("tracker_hud.source_discovery_frontier")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    local clock = (vim.uv or vim.loop).hrtime

    -- Pure shared contract: reordering offsets, empty slots, fresh records,
    -- nested consumer mutation, and independent snapshot wrappers.
    local raw = { id = "old", metadata = { scope = { start_line = 1 } } }
    local first = frontier.begin(nil, vim.deepcopy)
    frontier.remember(first, "root/1", 1, 1, 3, nil)
    frontier.remember(first, "root/2", 2, 1, 1, nil)
    local previous, copied, shared = frontier.finish(first, 1, {
        { record = raw, ordinal = 1 },
    })
    assert(copied == 1 and shared == 0 and previous.entries[1].record ~= raw)
    raw.metadata.scope.start_line = -1
    local second = frontier.begin(previous, vim.deepcopy)
    local entries = {}
    local function append(record)
        entries[#entries+1] = { record = record, ordinal = #entries+1 }
        return #entries
    end
    append({ id = "new", metadata = { scope = { start_line = 2 } } })
    assert(frontier.replay(second, "root/1", append))
    assert(frontier.replay(second, "root/2", append))
    assert(#entries == 2)
    frontier.remember(second, "root/1", 2, 2, 3, nil)
    local next_snapshot
    next_snapshot, copied, shared = frontier.finish(second, 2, entries)
    assert(copied == 1 and shared == 1 and next_snapshot.entries[2].ordinal == 2
        and previous.entries[1].ordinal == 1
        and next_snapshot.entries[2] ~= previous.entries[1]
        and next_snapshot.entries[2].record == previous.entries[1].record
        and next_snapshot.entries[2].record ~= entries[2].record)
    entries[2].record.metadata.scope.start_line = -2
    entries[1].record.metadata.scope.start_line = -3
    assert(previous.entries[1].record.metadata.scope.start_line == 1
        and next_snapshot.entries[2].record.metadata.scope.start_line == 1
        and next_snapshot.entries[1].record.metadata.scope.start_line == 2)
    print("PASS shared raw snapshot isolation and shifted ordinals")

    local function collect(buf, root, language, line, source, session, full, instrument)
        local work, snapshot_ms = {}, 0
        local opts = { discovery_session = session, copy_full_discovery_snapshot = full,
            profile_prefix = "copy", retain_future_dispatches = true }
        if instrument then
            opts.profile_counter = function(name, value)
                work[assert(name:match("^copy%.(.+)$"))] = value
            end
            opts.profile_begin = function() return clock() end
            opts.profile_end = function(name, started)
                if name == "copy.discovery_snapshot" then
                    snapshot_ms = snapshot_ms + (clock() - started)/1e6
                end
            end
        end
        local started = clock()
        local facts = memory.collect(buf, root, language, line, source, opts)
        return facts, work, snapshot_ms, (clock()-started)/1e6
    end
    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = require("tracker_hud.adapters." .. language .. ".init")
        assert(registry.register(adapter))
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local null = cpp and "nullptr" or "0"
        local release = cpp and "delete ptr;" or "free(ptr);"
        local function make(lines)
            local buf = vim.api.nvim_create_buf(false, true)
            vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
            vim.bo[buf].filetype = language
            assert(registry.configure_adapter_for_buffer(language, buf, {}))
            local root = vim.treesitter.get_parser(buf, language):parse()[1]:root()
            assert(not root:has_error(), language .. ": grammar ERROR")
            return buf, root, members.collect(buf, root, adapter, {})
        end
        local function compare(buf, root, line, source, reference, optimized)
            local expected, a, at = collect(buf, root, language, line, source, reference, true, true)
            local actual, b, bt = collect(buf, root, language, line, source, optimized, false, true)
            assert(vim.deep_equal(expected, actual)
                and vim.deep_equal(actual, memory.collect(buf, root, language, line, source)),
                language .. ": source parity @" .. line)
            for name, value in pairs(a) do
                if name ~= "discovery_snapshot_record_copies" and name ~= "discovery_snapshot_records_shared" then
                    assert(b[name] == value, language .. ": work drift " .. name)
                end
            end
            if a.discovery_snapshot_entries then
                assert(a.discovery_snapshot_record_copies == a.discovery_snapshot_entries
                    and a.discovery_snapshot_records_shared == 0
                    and b.discovery_snapshot_records_shared == b.discovery_entries_reused
                    and b.discovery_snapshot_record_copies + b.discovery_snapshot_records_shared
                        == b.discovery_snapshot_entries, language .. ": copy conservation")
            end
            for _, fact in ipairs(actual) do
                local m = fact.metadata
                assert(m.allocation_success == "unknown" and m.ownership == "unknown"
                    and m.live_pointer == "unknown" and m.leak_status == "not analyzed",
                    language .. ": runtime certainty drift")
            end
            return actual, a, b, at, bt
        end
        for _, count in ipairs({ 8, 24, 96 }) do
            local lines = { "// snapshot sharing workload" }
            for i = 1, count do
                lines[#lines+1] = "void example_" .. i .. "(" .. ptr .. ") {"
                lines[#lines+1] = "    ptr = " .. alloc .. ";"
                lines[#lines+1] = "    " .. release
                lines[#lines+1] = "}"
            end
            local buf, root, source = make(lines)
            local original = vim.deepcopy(source)
            local ref, opt = memory.new_discovery_session(), memory.new_discovery_session()
            local full, fresh, shares, replay, ft, ot = 0, 0, 0, 0, 0, 0
            local expected, retained, saved = {}, nil, nil
            for i = 1, count do
                local facts, a, b, at, bt = compare(buf, root, 1+4*i, source, ref, opt)
                assert(#facts == 2*i and b.discovery_snapshot_record_copies == 2
                    and b.discovery_snapshot_records_shared == 2*(i-1),
                    language .. ": exact snapshot work")
                full = full + a.discovery_snapshot_record_copies
                fresh = fresh + b.discovery_snapshot_record_copies
                shares = shares + b.discovery_snapshot_records_shared
                replay = replay + b.discovery_replay_record_copies
                ft, ot = ft+at, ot+bt
                expected[i] = facts
                if i == 1 then
                    retained, saved = opt.snapshot, vim.deepcopy(opt.snapshot)
                end
                assert(vim.deep_equal(retained, saved), language .. ": prior raw snapshot changed")
            end
            assert(full == count*(count+1) and fresh == 2*count
                and shares == count*(count-1) and replay == shares
                and #opt.snapshot.entries == 2*count
                and vim.deep_equal(source, original), language .. ": total copy work")
            print(string.format("OBSERVED snapshot sharing %s callables=%d reference_copies=%d optimized_copies=%d shared_records=%d replay_copies=%d reference_snapshot_ms=%.3f optimized_snapshot_ms=%.3f",
                language, count, full, fresh, shares, replay, ft, ot))
            -- Same workload, three alternating-order uninstrumented sweeps.
            local timings = { {}, {} }
            for trial = 1, 3 do
                for _, mode in ipairs(trial%2 == 1 and {1,2} or {2,1}) do
                    collectgarbage("collect")
                    local session = memory.new_discovery_session()
                    local elapsed = 0
                    for i = 1, count do
                        local facts, _, _, ms = collect(buf, root, language, 1+4*i, source,
                            session, mode == 1, false)
                        elapsed = elapsed + ms
                        assert(vim.deep_equal(facts, expected[i]), language .. ": timed parity")
                    end
                    timings[mode][trial] = elapsed
                end
            end
            table.sort(timings[1]); table.sort(timings[2])
            print(string.format("OBSERVED snapshot timing %s callables=%d full_median_ms=%.3f shared_median_ms=%.3f full_min_ms=%.3f full_max_ms=%.3f shared_min_ms=%.3f shared_max_ms=%.3f trials=3",
                language, count, timings[1][2], timings[2][2], timings[1][1], timings[1][3],
                timings[2][1], timings[2][3]))
            vim.api.nvim_buf_delete(buf, { force = true })
        end
        -- Revisit incomplete ancestors and write/declaration barriers. The
        -- old snapshot and its shared nested raw records must remain intact.
        local lines = {
            "// snapshot sharing multiline",
            "void example(" .. ptr .. ") {",
            "    ptr =",
            "        " .. alloc .. ";",
            "    " .. release,
            "    { " .. ptr .. " = " .. null .. "; " .. release .. " } " .. release,
            "    ptr =",
            "        " .. null .. ";",
            "    " .. release,
            "    ptr = (" .. alloc .. ");",
            "    " .. release,
            "}",
        }
        local buf, root, source = make(lines)
        local ref, opt = memory.new_discovery_session(), memory.new_discovery_session()
        local facts
        for line = 1, #lines do
            facts = compare(buf, root, line, source, ref, opt)
        end
        assert(#facts == 7 and facts[2].metadata.pointer_predecessor_id == facts[1].id
            and not facts[3].metadata.pointer_predecessor_id
            and facts[4].metadata.pointer_predecessor_id == facts[1].id
            and not facts[5].metadata.pointer_predecessor_id
            and facts[7].metadata.pointer_predecessor_id == facts[6].id, language .. ": lineage")
        local saved = vim.deepcopy(facts)
        local previous, frozen = opt.snapshot, vim.deepcopy(opt.snapshot)
        facts[1].metadata.pointer_binding_scope = { start_line = -1 }
        for line = #lines, 1, -1 do compare(buf, root, line, source, ref, opt) end
        assert(vim.deep_equal(saved, compare(buf, root, #lines, source, ref, opt))
            and vim.deep_equal(previous, frozen), language .. ": consumer mutation")
        local _, _, work = compare(buf, root, #lines, {}, ref, opt)
        assert(work.discovery_snapshot_records_shared == 0, language .. ": evidence change")
        vim.api.nvim_buf_set_lines(buf, 7, 8, false, { "        " .. alloc .. ";" })
        root = vim.treesitter.get_parser(buf, language):parse()[1]:root()
        source = members.collect(buf, root, adapter, {})
        local edited
        edited, _, work = compare(buf, root, #lines, source, ref, opt)
        assert(#edited == 8 and work.discovery_snapshot_records_shared == 0,
            language .. ": revision change")
        vim.api.nvim_buf_set_lines(buf, 7, 8, false, { lines[8] })
        root = vim.treesitter.get_parser(buf, language):parse()[1]:root()
        source = members.collect(buf, root, adapter, {})
        local restored
        restored, _, work = compare(buf, root, #lines, source, ref, opt)
        assert(vim.deep_equal(restored, saved) and work.discovery_snapshot_records_shared == 0
            and vim.deep_equal(previous, frozen), language .. ": revision restore")
        print("PASS " .. language .. " snapshot sharing multiline, backward, mutation and invalidation")
        vim.api.nvim_buf_delete(buf, { force = true })
    end
    print("PASS Tracker_HUD C/C++ immutable discovery snapshot sharing smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL discovery snapshot sharing smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
