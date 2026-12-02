-- Checkpoint 291: source allocation sites and direct producer identity differ.
-- A nested call/conditional remains an observed allocation site, but cannot
-- prove that its enclosing initializer receives that allocation's result.
-- No alias, return-value, ownership, path or runtime-state inference.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local observations = require("tracker_hud.adapters.c.memory_facts")
    local defects = {}
    local function expect(ok, message)
        if not ok then
            defects[#defects + 1] = message
            print("OBSERVED producer expression mismatch " .. message)
        end
    end
    for _, language in ipairs({ "c", "cpp" }) do
        local cpp = language == "cpp"
        local ptr = cpp and "int *" or "void *"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local null = cpp and "nullptr" or "0"
        local function release(name)
            return cpp and ("delete " .. name .. ";") or ("free(" .. name .. ");")
        end
        local lines = {
            cpp and "" or "#include <stdlib.h>",
            ptr .. "wrap(" .. ptr .. "value);",
            "void example(int flag) {",
            "    " .. ptr .. "direct = " .. alloc .. ";",
            "    " .. release("direct"),
            "    " .. ptr .. "wrapped = wrap(" .. alloc .. ");",
            "    " .. release("wrapped"),
            "    " .. ptr .. "conditional = flag ? " .. alloc .. " : " .. null .. ";",
            "    " .. release("conditional"),
            "    " .. ptr .. "assigned = " .. null .. ";",
            "    " .. ptr .. "other = (assigned = " .. alloc .. ");",
            "    " .. release("other"),
            "    " .. release("assigned"),
            "    assigned = " .. alloc .. ";",
            "    " .. release("assigned"),
            "}",
        }
        local expected = {
            { line = 4, allocation = true, binding = "direct", origin = "declaration" },
            { line = 5, target = "direct", predecessor = 1 },
            { line = 6, allocation = true },
            { line = 7, target = "wrapped" },
            { line = 8, allocation = true },
            { line = 9, target = "conditional" },
            { line = 11, allocation = true, binding = "assigned", origin = "assignment" },
            { line = 12, target = "other" },
            { line = 13, target = "assigned", predecessor = 7 },
            { line = 14, allocation = true, binding = "assigned", origin = "assignment" },
            { line = 15, target = "assigned", predecessor = 10 },
        }
        local buffer = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
        vim.bo[buffer].filetype = language
        local tree = vim.treesitter.get_parser(buffer, language):parse()[1]
        assert(tree, language .. ": parser unavailable")
        local root = tree:root()
        print("OBSERVED producer expression grammar " .. language .. ": " .. root:sexpr())
        assert(not root:has_error(), language .. ": fixture grammar ERROR")
        local all = observations.collect(buffer, root, language, #lines)
        assert(#all == #expected, language .. ": source observation count drift")
        local ids = {}
        for i, record in ipairs(expected) do
            local fact, m = all[i], all[i].metadata
            local where = language .. " @" .. record.line
            assert(fact.source_line == record.line and type(fact.id) == "string"
                and not ids[fact.id], where .. ": source identity drift")
            ids[fact.id] = true
            assert(fact.name == (record.allocation and (cpp and "new" or "malloc")
                or (cpp and "delete" or "free")), where .. ": operation drift")
            assert(fact.kind == (record.allocation and "heap_allocation_site" or "heap_release_site"),
                where .. ": operation kind drift")
            assert(m.pointer_target == record.target, where .. ": direct target drift")
            local predecessor = record.predecessor and all[record.predecessor].id or nil
            print("OBSERVED producer expression member " .. where
                .. " binding=" .. tostring(m.pointer_binding)
                .. " origin=" .. tostring(m.pointer_binding_origin)
                .. " predecessor=" .. tostring(m.pointer_predecessor_id))
            expect(m.pointer_binding == record.binding, where .. ": direct producer binding")
            expect(m.pointer_binding_origin == record.origin, where .. ": direct producer origin")
            expect(m.pointer_predecessor_id == predecessor, where .. ": predecessor")
            expect(m.pointer_predecessor_relation == (predecessor and "direct_source_identity" or nil),
                where .. ": relation")
            assert(m.allocation_success == "unknown" and m.ownership == "unknown"
                and m.live_pointer == "unknown" and m.leak_status == "not analyzed",
                where .. ": runtime state fabricated")
        end
        for cursor = 1, #lines do
            local prefix = observations.collect(buffer, root, language, cursor)
            local visible = {}
            for _, fact in ipairs(all) do
                if fact.source_line <= cursor then visible[#visible + 1] = fact end
            end
            assert(vim.deep_equal(prefix, visible), language .. ": cursor prefix drift @" .. cursor)
        end
        vim.api.nvim_buf_delete(buffer, { force = true })
    end
    assert(#defects == 0, "producer expression boundary mismatches=" .. #defects
        .. " first=" .. tostring(defects[1]))
    print("PASS Tracker_HUD C/C++ pointer producer expression boundary smoke")
end

local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL C/C++ pointer producer expression boundary smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
