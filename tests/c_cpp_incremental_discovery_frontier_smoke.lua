-- Checkpoint 301: opt-in incremental discovery, with fresh reduction.
-- No change to ordinary context policy until real-parser parity is accepted.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    local session = memory.new_discovery_session()
    local prefix = "probe."
    local function collect(buf, root, language, line, source, reuse)
        local work = {}
        local facts = memory.collect(buf, root, language, line, source, {
            discovery_session = reuse and session or nil,
            profile_prefix = "probe",
            profile_counter = function(name, value)
                assert(work[name] == nil, "duplicate counter " .. name)
                work[name] = value
            end,
        })
        return facts, work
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
        local function check(buf, root, line, source, where)
            local expected, fresh = collect(buf, root, language, line, source, false)
            local actual, work = collect(buf, root, language, line, source, true)
            assert(vim.deep_equal(actual, expected), where .. ": fresh/discovery parity")
            for _, field in ipairs({ "entries", "facts", "barriers", "predecessor_queries",
                "predecessor_candidates", "predecessor_expired_pruned",
                "canonical_agreements", "canonical_conflicts" }) do
                assert(work[prefix .. field] == fresh[prefix .. field],
                    where .. ": semantic work " .. field)
            end
            local reused = work[prefix .. "discovery_nodes_reused"] or 0
            assert(work[prefix .. "nodes_visited"] + reused == fresh[prefix .. "nodes_visited"],
                where .. ": fresh/reused node conservation")
            for _, field in ipairs({ "identity_requests", "identity_resolved" }) do
                assert(work[prefix .. field] <= fresh[prefix .. field],
                    where .. ": identity work increased " .. field)
            end
            for _, fact in ipairs(actual) do
                local m = fact.metadata
                assert(m.allocation_success == "unknown" and m.ownership == "unknown"
                    and m.live_pointer == "unknown" and m.leak_status == "not analyzed",
                    where .. ": invented runtime state")
            end
            return actual, work, fresh
        end
        for _, count in ipairs({ 8, 24 }) do
            local lines = { "// callable discovery workload" }
            for i = 1, count do
                lines[#lines+1] = "void example_" .. i .. "(" .. ptr .. ") {"
                lines[#lines+1] = "    ptr = " .. alloc .. ";"
                lines[#lines+1] = "    " .. release
                lines[#lines+1] = "}"
            end
            local buf, root, source = make(lines)
            local original = vim.deepcopy(source)
            local total_fresh, total_actual, total_reused = 0, 0, 0
            local retained, saved
            for i = 1, count do
                local line = 1 + 4*i
                local where = language .. " callables=" .. count .. " step=" .. i
                local facts, work, fresh = check(buf, root, line, source, where)
                assert(#facts == 2*i, where .. ": fact count")
                assert(work[prefix .. "identity_requests"] == 2
                    and work[prefix .. "identity_resolved"] == 2,
                    where .. ": rediscovered canonical identities")
                assert(work[prefix .. "discovery_entries_reused"] == 2*(i-1),
                    where .. ": completed callable entry reuse")
                total_fresh = total_fresh + fresh[prefix .. "nodes_visited"]
                total_actual = total_actual + work[prefix .. "nodes_visited"]
                total_reused = total_reused + work[prefix .. "discovery_nodes_reused"]
                if i == 1 then retained, saved = facts, vim.deepcopy(facts) end
                assert(vim.deep_equal(retained, saved) and vim.deep_equal(source, original),
                    where .. ": previous facts/source changed")
            end
            assert(total_actual + total_reused == total_fresh and total_actual * 2 < total_fresh,
                language .. ": no substantial discovery-work reduction")
            print("OBSERVED incremental discovery " .. language .. " callables=" .. count
                .. " fresh_nodes=" .. total_fresh .. " inspected_nodes=" .. total_actual
                .. " reused_nodes=" .. total_reused .. " identity_requests=" .. 2*count)
            vim.api.nvim_buf_delete(buf, { force = true })
        end
        -- Use the accepted 300 fixture, including an assignment whose RHS
        -- starts on the next line and same-line shadow/outer releases.
        local lines = {
            "// incremental frontier fixture",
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
        local all, snapshots = nil, {}
        for line = 1, #lines do
            all = check(buf, root, line, source, language .. " multiline @" .. line)
            snapshots[line] = vim.deepcopy(all)
        end
        assert(#all == 7 and all[2].metadata.pointer_predecessor_id == all[1].id
            and not all[3].metadata.pointer_predecessor_id
            and all[4].metadata.pointer_predecessor_id == all[1].id
            and not all[5].metadata.pointer_predecessor_id
            and all[7].metadata.pointer_predecessor_id == all[6].id,
            language .. ": independent barrier/restore expectation")
        local retained = vim.deepcopy(all)
        all[1].metadata.pointer_binding_member_id = "mutated consumer"
        for line = #lines, 1, -1 do
            local facts = check(buf, root, line, source, language .. " backward @" .. line)
            assert(vim.deep_equal(facts, snapshots[line]), language .. ": backward drift")
        end
        assert(vim.deep_equal(retained, memory.collect(buf, root, language, #lines, source,
            { discovery_session = session })), language .. ": unprofiled reuse or cache mutation")
        -- A changed evidence identity and a changedtick both force a fresh
        -- discovery even when a previous prefix covered the requested line.
        local _, work = check(buf, root, #lines, {}, language .. " empty evidence")
        assert(work[prefix .. "discovery_nodes_reused"] == 0, language .. ": stale evidence reuse")
        _, work = check(buf, root, #lines, source, language .. " evidence restored")
        assert(work[prefix .. "discovery_nodes_reused"] == 0, language .. ": restored evidence reused")
        vim.api.nvim_buf_set_lines(buf, 7, 8, false, { "        " .. alloc .. ";" })
        local newroot = vim.treesitter.get_parser(buf, language):parse()[1]:root()
        assert(not newroot:has_error(), language .. ": edited grammar ERROR")
        local edited
        edited, work = check(buf, newroot, #lines, members.collect(buf, newroot, adapter, {}),
            language .. " edited")
        assert(#edited == 8 and work[prefix .. "discovery_nodes_reused"] == 0,
            language .. ": stale revision reuse")
        vim.api.nvim_buf_set_lines(buf, 7, 8, false, { lines[8] })
        newroot = vim.treesitter.get_parser(buf, language):parse()[1]:root()
        local restored
        restored, work = check(buf, newroot, #lines, members.collect(buf, newroot, adapter, {}),
            language .. " restored")
        assert(vim.deep_equal(restored, retained) and work[prefix .. "discovery_nodes_reused"] == 0,
            language .. ": restore drift")
        print("PASS " .. language .. " incremental multiline, backward, mutation and revision/evidence controls")
        vim.api.nvim_buf_delete(buf, { force = true })
    end
    print("PASS Tracker_HUD C/C++ incremental discovery frontier smoke")
end

local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL incremental discovery frontier smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
