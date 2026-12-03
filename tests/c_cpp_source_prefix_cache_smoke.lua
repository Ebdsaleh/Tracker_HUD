-- Checkpoint 300: bounded prefix reuse across real cursor movement.
-- Compare against direct collection at every source line, including
-- multiline assignments, declaration barriers and same-line expiry.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local cache = require("tracker_hud.source_prefix_cache")
    local context = require("tracker_hud.context")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local profile = require("tracker_hud.analysis_profile")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()

    -- Generic contract: no parser dependency, no work beyond requested line,
    -- no stale reuse when semantic revision identity changes.
    local token, second = {}, {}
    local calls = 0
    local function collect(line)
        calls = calls + 1
        local facts = {}
        for i = 1, line or 0 do
            facts[i] = { source_line = i, metadata = { value = i } }
        end
        return facts
    end
    local facts, saved, status = cache.select(nil, token, 2, collect, vim.deepcopy)
    assert(status == "miss" and calls == 1 and saved.coverage == 2)
    facts[1].metadata.value = -1
    facts, saved, status = cache.select(saved, token, 1, collect, vim.deepcopy)
    assert(status == "hit" and calls == 1 and facts[1].metadata.value == 1)
    facts[1].metadata.value = -2
    facts, saved, status = cache.select(saved, token, 3, collect, vim.deepcopy)
    assert(status == "expand" and calls == 2 and #facts == 3 and saved.coverage == 3)
    facts, saved, status = cache.select(saved, second, 1, collect, vim.deepcopy)
    assert(status == "miss" and calls == 3 and #facts == 1)
    facts, saved, status = cache.select(saved, nil, 1, collect, vim.deepcopy)
    assert(status == "bypass" and calls == 4 and saved == nil)
    print("PASS shared source prefix cache: bounded coverage, identity invalidation and isolated records")

    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = require("tracker_hud.adapters." .. language .. ".init")
        assert(registry.register(adapter))
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local null = cpp and "nullptr" or "0"
        local release = cpp and "delete ptr;" or "free(ptr);"
        local lines = {
            "// prefix cache fixture",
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
        local function make_buffer()
            local buf = vim.api.nvim_create_buf(false, true)
            vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
            vim.bo[buf].filetype = language
            return buf
        end
        local buffer, other = make_buffer(), make_buffer()
        local config = { targets = cpp and { standard = "cpp17" } or {} }
        local prefix = "context.source_memory.c_family.prefix_cache_"
        local checks = 0
        local function refresh(buf, line, expected)
            vim.api.nvim_set_current_buf(buf)
            vim.api.nvim_win_set_cursor(0, { line, 0 })
            profile.reset()
            local token = assert(profile.begin_refresh("CursorMoved", buf, { line, 0 }))
            local ctx = context.get_cursor_context(buf, config, { profile_token = token })
            profile.finish_refresh(token, { updated = true })
            local counters = profile.snapshot().counters
            local got = counters[prefix .. expected]
            assert(got and got.total == 1, language .. ": expected " .. expected .. " @" .. line)
            local discovery_work = counters["context.source_memory.c_family.discovery_nodes_reused"]
            if expected == "hit" then
                assert(not discovery_work and not counters["context.source_memory.c_family.nodes_visited"],
                    language .. ": covered prefix performed discovery")
            elseif expected == "miss" then
                assert(discovery_work and discovery_work.total == 0,
                    language .. ": cross-revision raw discovery reuse @" .. line)
            elseif expected == "expand" then
                assert(discovery_work and discovery_work.total > 0,
                    language .. ": no forward subtree reuse @" .. line)
            end
            local root = vim.treesitter.get_parser(buf, language):parse()[1]:root()
            assert(not root:has_error(), language .. ": grammar ERROR")
            local direct = memory.collect(buf, root, language, line, ctx.all_scope_members)
            assert(vim.deep_equal(ctx.source_memory_facts, direct), language .. ": prefix parity @" .. line)
            local where = language .. " cursor=" .. line .. " cache=" .. expected
            assert(#ctx.heap == #direct and #ctx.events == #direct, where .. ": projection count")
            -- Heap and Events have independent presentation sorts. Same-line
            -- observations can have equal labels/names but different columns
            -- and lineage. Join by stable fact identity, not array position.
            local function index_projection(records, label)
                local index = {}
                for _, record in ipairs(records) do
                    assert(type(record.id) == "string" and not index[record.id],
                        where .. ": duplicate/missing " .. label .. " identity")
                    index[record.id] = record
                end
                return index
            end
            local heap_by_id = index_projection(ctx.heap, "Heap")
            local event_by_id = index_projection(ctx.events, "Events")
            local direct_ids = {}
            for _, fact in ipairs(direct) do
                local m = fact.metadata
                assert(type(fact.id) == "string" and not direct_ids[fact.id],
                    where .. ": duplicate/missing direct identity")
                direct_ids[fact.id] = true
                assert(m.allocation_success == "unknown" and m.ownership == "unknown"
                    and m.live_pointer == "unknown" and m.leak_status == "not analyzed",
                    where .. ": runtime inference")
                local heap_record = assert(heap_by_id[fact.id], where .. ": missing Heap " .. fact.id)
                local event_record = assert(event_by_id["event:" .. fact.id],
                    where .. ": missing Events " .. fact.id)
                for _, record in ipairs({ heap_record, event_record }) do
                    assert(record.source_line == fact.source_line
                        and record.source_column == fact.source_column,
                        where .. ": projection source position " .. fact.id)
                    for _, field in ipairs({ "pointer_binding_member_id", "pointer_target_member_id",
                        "pointer_predecessor_id", "pointer_predecessor_relation",
                        "allocation_success", "ownership", "live_pointer", "leak_status" }) do
                        assert(record.metadata[field] == m[field],
                            where .. ": projection " .. record.id .. " " .. field
                            .. " expected=" .. tostring(m[field])
                            .. " actual=" .. tostring(record.metadata[field]))
                    end
                end
            end
            print("OBSERVED prefix cache parity " .. where .. " facts=" .. #direct)
            checks = checks + 1
            return ctx
        end
        profile.configure({ enabled = true, max_samples = 16 })
        refresh(buffer, 3, "miss")
        local retained = refresh(buffer, #lines, "expand")
        local old = vim.deepcopy(retained.source_memory_facts)
        assert(#old == 7, language .. ": fixture observation count")
        assert(old[3].source_line == 6 and old[4].source_line == 6
            and old[3].source_column < old[4].source_column
            and old[3].id ~= old[4].id, language .. ": same-line observation control")
        assert(old[2].metadata.pointer_predecessor_id == old[1].id
            and not old[3].metadata.pointer_predecessor_id
            and old[4].metadata.pointer_predecessor_id == old[1].id
            and not old[5].metadata.pointer_predecessor_id
            and old[7].metadata.pointer_predecessor_id == old[6].id,
            language .. ": barrier / restoration expectation")
        for line = #lines, 1, -1 do refresh(buffer, line, "hit") end
        local hit = refresh(buffer, #lines, "hit")
        hit.source_memory_facts[1].metadata.pointer_binding_member_id = "mutated-consumer"
        refresh(buffer, #lines, "hit")
        assert(vim.deep_equal(old, retained.source_memory_facts), language .. ": retained context mutation")
        -- A semantic edit changes the multiline nonproducer into a producer.
        vim.api.nvim_buf_set_lines(buffer, 7, 8, false, { "        " .. alloc .. ";" })
        local changed = refresh(buffer, #lines, "miss")
        assert(#changed.source_memory_facts == #old + 1, language .. ": edit not reflected")
        vim.api.nvim_buf_set_lines(buffer, 7, 8, false, { lines[8] })
        refresh(buffer, #lines, "miss")
        if cpp then
            config.targets.standard = "cpp98"
            refresh(buffer, #lines, "miss")
            config.targets.standard = " C++98 "
            refresh(buffer, #lines, "hit")
            config.targets.standard = "cpp17"
            refresh(buffer, #lines, "miss")
        end
        refresh(other, #lines, "miss")
        refresh(buffer, #lines, "miss")
        assert(vim.deep_equal(old, retained.source_memory_facts), language .. ": revision mutated old snapshot")
        print("OBSERVED source prefix cache " .. language .. " checks=" .. checks)
        profile.set_enabled(false)
        vim.api.nvim_buf_delete(other, { force = true })
        vim.api.nvim_buf_delete(buffer, { force = true })
    end
    print("PASS Tracker_HUD C/C++ source prefix cache smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL source prefix cache smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
