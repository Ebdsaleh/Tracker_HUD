-- Checkpoint 298: measure same-name predecessor work before optimization.
-- Source-only fixture: the loops and releases are never executed.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local members = require("tracker_hud.scope_members")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = require("tracker_hud.adapters." .. language .. ".init")
        local ok, err = registry.register(adapter)
        assert(ok, tostring(err))
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local null = cpp and "nullptr" or "0"
        local release = cpp and "delete ptr;" or "free(ptr);"
        for _, count in ipairs({ 8, 24 }) do
            local lines = {
                "// expired sibling binding predecessor workload",
                "void example(" .. ptr .. ") {",
                "    ptr = " .. alloc .. ";",
            }
            for i = 1, count do
                lines[#lines + 1] = "    for (" .. ptr .. " = " .. alloc
                    .. "; ptr != " .. null .. "; ) { " .. release .. " } " .. release
            end
            lines[#lines + 1] = "}"
            local buffer = vim.api.nvim_create_buf(false, true)
            vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
            vim.bo[buffer].filetype = language
            local root = vim.treesitter.get_parser(buffer, language):parse()[1]:root()
            assert(not root:has_error(), language .. ": fixture grammar ERROR")
            local ok, err = registry.configure_adapter_for_buffer(language, buffer, {})
            assert(ok, tostring(err))
            local source = members.select(members.discover(buffer, root, adapter), {})
            local original = vim.deepcopy(source)
            local by_line, seen = {}, {}
            for _, member in ipairs(source) do
                if member.is_binding and member.name == "ptr" then
                    assert(not by_line[member.line] and not seen[member.id],
                        language .. ": binding collision")
                    by_line[member.line] = member
                    seen[member.id] = true
                end
            end
            assert(vim.tbl_count(seen) == count + 1 and by_line[2].kind == "parameter",
                language .. ": binding count")
            local work, phases, active = {}, {}, {}
            local opts = {
                profile_prefix = "probe",
                retain_expired_predecessors = true,
                profile_counter = function(name, delta)
                    assert(work[name] == nil, "counter emitted twice: " .. name)
                    work[name] = delta
                end,
                profile_begin = function(name)
                    assert(not active[name] and not phases[name], "duplicate phase " .. name)
                    active[name] = true
                    return 1
                end,
                profile_end = function(name, started)
                    assert(active[name] and started == 1, "phase pairing " .. name)
                    active[name] = nil
                    phases[name] = true
                end,
            }
            local all = memory.collect(buffer, root, language, #lines, source, opts)
            local optimized_work = {}
            local optimized = memory.collect(buffer, root, language, #lines, source, {
                profile_prefix = "probe",
                profile_counter = function(name, delta)
                    assert(optimized_work[name] == nil, "duplicate optimized counter")
                    optimized_work[name] = delta
                end,
            })
            assert(vim.deep_equal(all, optimized)
                and vim.deep_equal(all, memory.collect(buffer, root, language, #lines, source)),
                language .. ": reference/optimized/unprofiled fact parity")
            -- Missing/incomplete evidence must not authorize a different
            -- predecessor or bypass a legacy declaration/write barrier.
            local incomplete = {}
            for _, member in ipairs(source) do
                if member.id ~= by_line[4].id then incomplete[#incomplete+1] = member end
            end
            for _, evidence in ipairs({ {}, incomplete, source }) do
                assert(vim.deep_equal(
                    memory.collect(buffer, root, language, #lines, evidence),
                    memory.collect(buffer, root, language, #lines, evidence,
                        { retain_expired_predecessors = true })),
                    language .. ": optional evidence parity")
            end
            assert(vim.deep_equal(memory.collect(buffer, root, language, #lines),
                memory.collect(buffer, root, language, #lines, nil,
                    { retain_expired_predecessors = true })), language .. ": legacy parity")
            assert(vim.deep_equal(original, source), language .. ": source mutated")
            assert(#all == 1 + 3 * count, language .. ": fact count")
            local outer = by_line[2].id
            assert(all[1].metadata.pointer_binding_member_id == outer
                and not all[1].metadata.pointer_predecessor_id, language .. ": outer producer")
            for i = 1, count do
                local producer, inner, outside = all[3*i-1], all[3*i], all[3*i+1]
                local member = assert(by_line[i+3])
                assert(member.shadows_member_id == outer and member.visibility_source_range,
                    language .. ": shadow/lifetime " .. i)
                assert(producer.source_line == i+3 and inner.source_line == i+3
                    and outside.source_line == i+3, language .. ": source line " .. i)
                assert(producer.metadata.pointer_binding_member_id == member.id
                    and inner.metadata.pointer_target_member_id == member.id
                    and inner.metadata.pointer_predecessor_id == producer.id
                    and outside.metadata.pointer_target_member_id == outer
                    and outside.metadata.pointer_predecessor_id == all[1].id,
                    language .. ": canonical predecessor " .. i)
            end
            for _, fact in ipairs(all) do
                local m = fact.metadata
                assert(m.allocation_success == "unknown" and m.ownership == "unknown"
                    and m.live_pointer == "unknown" and m.leak_status == "not analyzed",
                    language .. ": fabricated runtime state")
            end
            for _, cursor in ipairs({ 1, 3, 4, #lines-1, #lines }) do
                local expected = {}
                for _, fact in ipairs(all) do
                    if fact.source_line <= cursor then expected[#expected+1] = fact end
                end
                assert(vim.deep_equal(expected, memory.collect(buffer, root, language, cursor, source)),
                    language .. ": prefix parity @" .. cursor)
            end
            assert(vim.tbl_count(phases) == 4 and next(active) == nil, "phase completeness")
            for _, name in ipairs({ "binding_index", "discover", "sort", "reduce" }) do
                assert(phases["probe." .. name], "missing phase " .. name)
            end
            -- Each expired loop contributes a declaration barrier and producer.
            -- For the retained reference scan: inner release checks 1 entry,
            -- outer release checks 2*i expired entries plus the outer producer.
            local expected_work = {
                entries = 1 + 4*count, facts = 1 + 3*count, barriers = count,
                identity_requests = 1 + 4*count, identity_resolved = 1 + 4*count,
                predecessor_queries = 1 + 2*count,
                predecessor_candidates = count*(count+3),
                predecessor_expired_pruned = 0,
                canonical_agreements = 2*count, canonical_conflicts = 0,
            }
            for name, expected in pairs(expected_work) do
                local actual = work["probe." .. name]
                print("OBSERVED predecessor work " .. language .. " loops=" .. count
                    .. " " .. name .. "=" .. tostring(actual) .. " expected=" .. expected)
                assert(actual == expected, language .. ": work mismatch " .. name)
            end
            assert(work["probe.nodes_visited"] > #all, "missing node work")
            for name, expected in pairs(expected_work) do
                if name == "predecessor_candidates" then expected = 4*count end
                if name == "predecessor_expired_pruned" then expected = 2*count end
                local actual = optimized_work["probe." .. name]
                print("OBSERVED optimized predecessor work " .. language .. " loops=" .. count
                    .. " " .. name .. "=" .. tostring(actual) .. " expected=" .. expected)
                assert(actual == expected, language .. ": optimized work mismatch " .. name)
            end
            assert(optimized_work["probe.nodes_visited"] == work["probe.nodes_visited"],
                language .. ": discovery workload changed")
            assert(vim.deep_equal(original, source), language .. ": source mutated")
            vim.api.nvim_buf_delete(buffer, { force = true })
        end
    end
    print("PASS Tracker_HUD C/C++ pointer predecessor workload smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL C/C++ pointer predecessor workload smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
