-- Checkpoint 290: direct pointer lineage must respect source binding barriers.
-- This is not runtime pointer state, alias tracking, path analysis or leak detection.
-- Non-producing declarations and direct writes must not inherit an unrelated
-- producer solely because the identifier spelling is the same.
local function fixtures(language)
    local cpp = language == "cpp"
    local alloc = cpp and "new int(1)" or "malloc(16)"
    local release = cpp and "delete ptr;" or "free(ptr);"
    local ptr = cpp and "int *ptr" or "void *ptr"
    local null = cpp and "nullptr" or "0"
    local preamble = cpp and "" or "#include <stdlib.h>"
    return {
        {
            label = "nonproducing shadow and outer restoration",
            lines = { preamble, "void example() {", "    " .. ptr .. " = " .. alloc .. ";",
                "    {", "        " .. ptr .. " = " .. null .. ";",
                "        " .. release, "    }", "    " .. release, "}" },
            expected = { { line = 3, binding = "ptr" }, { line = 6, target = "ptr" },
                { line = 8, target = "ptr", predecessor = 1 } },
        },
        {
            label = "shadow then independent allocation assignment",
            lines = { preamble, "void example() {", "    " .. ptr .. " = " .. alloc .. ";",
                "    {", "        " .. ptr .. " = " .. null .. ";",
                "        { ptr = " .. alloc .. "; }", "        " .. release, "    }",
                "    " .. release, "}" },
            expected = { { line = 3, binding = "ptr" }, { line = 6, binding = "ptr" },
                { line = 7, target = "ptr", predecessor = 2 },
                { line = 9, target = "ptr", predecessor = 1 } },
        },
        {
            label = "direct nonproducer assignment barrier and new producer",
            lines = { preamble, "void example() {", "    " .. ptr .. " = " .. alloc .. ";",
                "    ptr = " .. null .. ";", "    " .. release,
                "    ptr = " .. alloc .. ";", "    " .. release, "}" },
            expected = { { line = 3, binding = "ptr" }, { line = 5, target = "ptr" },
                { line = 6, binding = "ptr" }, { line = 7, target = "ptr", predecessor = 3 } },
        },
        {
            label = "unrelated write preserves producer",
            lines = { preamble, "void example() {", "    " .. ptr .. " = " .. alloc .. ";",
                "    int other = 0;", "    other = 1;", "    " .. release, "}" },
            expected = { { line = 3, binding = "ptr" },
                { line = 6, target = "ptr", predecessor = 1 } },
        },
        {
            label = "inner nonproducer write cannot erase outer binding",
            lines = { preamble, "void example() {", "    " .. ptr .. " = " .. alloc .. ";",
                "    {", "        " .. ptr .. " = " .. null .. ";",
                "        ptr = " .. null .. ";", "    }", "    " .. release, "}" },
            expected = { { line = 3, binding = "ptr" },
                { line = 8, target = "ptr", predecessor = 1 } },
        },
    }
end

local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local observations = require("tracker_hud.adapters.c.memory_facts")
    local defects = {}
    local function expect(ok, message)
        if not ok then
            defects[#defects + 1] = message
            print("OBSERVED pointer barrier mismatch " .. message)
        end
    end
    for _, language in ipairs({ "c", "cpp" }) do
        for _, fixture in ipairs(fixtures(language)) do
            local label = language .. " " .. fixture.label
            local buffer = vim.api.nvim_create_buf(false, true)
            vim.api.nvim_buf_set_lines(buffer, 0, -1, false, fixture.lines)
            vim.bo[buffer].filetype = language
            local tree = vim.treesitter.get_parser(buffer, language):parse()[1]
            assert(tree, label .. ": parser unavailable")
            local root = tree:root()
            print("OBSERVED pointer barrier grammar " .. label .. ": " .. root:sexpr())
            assert(not root:has_error(), label .. ": fixture grammar ERROR")
            local all = observations.collect(buffer, root, language, #fixture.lines)
            assert(#all == #fixture.expected, label .. ": source observation count drift")
            local ids = {}
            for i, record in ipairs(fixture.expected) do
                local fact, m = all[i], all[i].metadata
                assert(fact.source_line == record.line and type(fact.id) == "string"
                    and not ids[fact.id], label .. ": source identity drift")
                ids[fact.id] = true
                assert(fact.name == (record.binding and (language == "cpp" and "new" or "malloc")
                    or (language == "cpp" and "delete" or "free")), label .. ": operation drift")
                assert(m.pointer_binding == record.binding and m.pointer_target == record.target,
                    label .. ": binding/target observation drift")
                local predecessor = record.predecessor and all[record.predecessor].id or nil
                print("OBSERVED pointer barrier member " .. label .. " @" .. record.line
                    .. " predecessor=" .. tostring(m.pointer_predecessor_id)
                    .. " expected=" .. tostring(predecessor))
                expect(m.pointer_predecessor_id == predecessor,
                    label .. ": predecessor @" .. record.line)
                expect(m.pointer_predecessor_relation == (predecessor and "direct_source_identity" or nil),
                    label .. ": relation @" .. record.line)
                assert(m.allocation_success == "unknown" and m.ownership == "unknown"
                    and m.live_pointer == "unknown" and m.leak_status == "not analyzed",
                    label .. ": runtime state fabricated")
            end
            for cursor = 1, #fixture.lines do
                local prefix = observations.collect(buffer, root, language, cursor)
                local expected = {}
                for _, fact in ipairs(all) do
                    if fact.source_line <= cursor then expected[#expected + 1] = fact end
                end
                assert(vim.deep_equal(prefix, expected), label .. ": cursor prefix drift @" .. cursor)
            end
            vim.api.nvim_buf_delete(buffer, { force = true })
        end
    end
    assert(#defects == 0, "pointer lineage barrier mismatches=" .. #defects
        .. " first=" .. tostring(defects[1]))
    print("PASS Tracker_HUD C/C++ pointer lineage barrier smoke")
end

local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL C/C++ pointer lineage barrier smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
