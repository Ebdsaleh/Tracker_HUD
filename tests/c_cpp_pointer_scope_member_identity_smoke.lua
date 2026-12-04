-- Checkpoint 293: bridge memory provenance to shared Scope Member identities.
-- Proposed optional fifth argument: immutable all-source Scope Member records.
-- IDs name source bindings, not runtime addresses, alias sets or ownership.
-- Standalone collection without supplied evidence retains its existing contract.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local observations = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
    local member_model = require("tracker_hud.scope_member_model")
    local registry = require("tracker_hud.adapters.registry")
    local c = require("tracker_hud.adapters.c.init")
    local cpp = require("tracker_hud.adapters.cpp.init")
    registry.clear()
    for _, adapter in ipairs({ c, cpp }) do
        local ok, err = registry.register(adapter)
        assert(ok, tostring(err))
    end

    local defects = {}
    local function expect(ok, message)
        if not ok then
            defects[#defects + 1] = message
            print("OBSERVED pointer member identity mismatch " .. message)
        end
    end
    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = language == "cpp" and cpp or c
        local is_cpp = language == "cpp"
        local ptr = is_cpp and "int *ptr" or "void *ptr"
        local alloc = is_cpp and "new int(1)" or "malloc(16)"
        local null = is_cpp and "nullptr" or "0"
        local function release(name)
            return is_cpp and ("delete " .. name .. ";") or ("free(" .. name .. ");")
        end
        local lines = {
            is_cpp and "" or "#include <stdlib.h>",
            "void example(" .. ptr .. ") {",
            "    ptr = " .. alloc .. ";",
            "    " .. release("ptr"),
            "    {",
            "        " .. ptr .. " = " .. alloc .. ";",
            "        " .. release("ptr"),
            "        ptr = " .. alloc .. ";",
            "        " .. release("ptr"),
            "    }",
            "    " .. release("ptr"),
            "    for (" .. ptr .. " = " .. alloc .. "; ptr != " .. null .. "; ) {",
            "        " .. release("ptr"),
            "    }",
            "    " .. release("ptr"),
            "    ptr = " .. null .. ";",
            "    " .. release("ptr"),
            "    " .. release("unresolved"),
            "    wrap(" .. alloc .. ");",
            "}",
        }
        local expected = {
            { line = 3, binding = 2, origin = "assignment" },
            { line = 4, target = 2, predecessor = 1 },
            { line = 6, binding = 6, origin = "declaration" },
            { line = 7, target = 6, predecessor = 3 },
            { line = 8, binding = 6, origin = "assignment" },
            { line = 9, target = 6, predecessor = 5 },
            { line = 11, target = 2, predecessor = 1 },
            { line = 12, binding = 12, origin = "declaration" },
            { line = 13, target = 12, predecessor = 8 },
            { line = 15, target = 2, predecessor = 1 },
            { line = 17, target = 2 },
            { line = 18, unresolved = true },
            { line = 19, unbound = true },
        }
        local buffer = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
        vim.bo[buffer].filetype = language
        local tree = vim.treesitter.get_parser(buffer, language):parse()[1]
        assert(tree, language .. ": parser unavailable")
        local root = tree:root()
        print("OBSERVED pointer member identity grammar " .. language .. ": " .. root:sexpr())
        assert(not root:has_error(), language .. ": fixture grammar ERROR")
        local ok, err = registry.configure_adapter_for_buffer(language, buffer, {})
        assert(ok, tostring(err))
        local discovery = members.discover(buffer, root, adapter)
        local source = members.select(discovery, {})
        assert(vim.deep_equal(source, members.collect(buffer, root, adapter, {})),
            language .. ": direct/shared member parity")
        local by_line, used = {}, {}
        for _, member in ipairs(source) do
            if member.kind == "variable" or member.kind == "parameter" then
                print("OBSERVED pointer identity candidate " .. language .. " @" .. member.line
                    .. " name=" .. tostring(member.name) .. " kind=" .. member.kind
                    .. " binding=" .. tostring(member.is_binding)
                    .. " owner=" .. tostring(member.scope_start_line) .. "-" .. tostring(member.scope_end_line)
                    .. " visible=" .. tostring(member.visibility_start_line) .. "-" .. tostring(member.visibility_end_line))
            end
            if member.is_binding and member.name == "ptr" then
                assert((member.line == 2 or member.line == 6 or member.line == 12)
                    and not by_line[member.line] and type(member.id) == "string"
                    and not used[member.id], language .. ": canonical binding identity drift")
                by_line[member.line], used[member.id] = member, true
                print("OBSERVED pointer binding member " .. language .. " @" .. member.line
                    .. ": " .. member.id)
            end
        end
        assert(vim.tbl_count(by_line) == 3 and by_line[2].kind == "parameter"
            and by_line[6].kind == "variable" and by_line[12].kind == "variable",
            language .. ": expected three canonical source bindings")
        assert(by_line[6].shadows_member_id == by_line[2].id
            and by_line[12].shadows_member_id == by_line[2].id
            and by_line[12].visibility_start_line == 12 and by_line[12].visibility_end_line == 14,
            language .. ": canonical shadow/lifetime control")
        local snapshot = vim.deepcopy(source)
        local standalone = observations.collect(buffer, root, language, #lines)
        local all = observations.collect(buffer, root, language, #lines, source)
        assert(#all == #expected and #standalone == #expected, language .. ": memory count drift")
        local ids = {}
        for i, record in ipairs(expected) do
            local fact, m = all[i], all[i].metadata
            local where = language .. " @" .. record.line
            assert(fact.source_line == record.line and type(fact.id) == "string"
                and not ids[fact.id], where .. ": fact identity drift")
            ids[fact.id] = true
            assert(m.pointer_binding == (record.binding and "ptr" or nil)
                and m.pointer_binding_origin == record.origin
                and m.pointer_target == (record.target and "ptr" or record.unresolved and "unresolved" or nil),
                where .. ": existing name/origin contract drift")
            local predecessor = record.predecessor and all[record.predecessor].id or nil
            assert(m.pointer_predecessor_id == predecessor
                and m.pointer_predecessor_relation == (predecessor and "direct_source_identity" or nil),
                where .. ": existing predecessor contract drift")
            local binding_id = record.binding and by_line[record.binding].id or nil
            local target_id = record.target and by_line[record.target].id or nil
            print("OBSERVED pointer member identity " .. where .. " binding="
                .. tostring(m.pointer_binding_member_id) .. " target=" .. tostring(m.pointer_target_member_id)
                .. " expected_binding=" .. tostring(binding_id) .. " expected_target=" .. tostring(target_id))
            expect(m.pointer_binding_member_id == binding_id, where .. ": binding member ID")
            expect(m.pointer_target_member_id == target_id, where .. ": target member ID")
            -- 307 adds a canonical comparison result that depends on
            -- supplied evidence. Assert both outcomes before comparing all
            -- other fields exactly (including the source relation/barrier).
            local bare = standalone[i].metadata
            local canonical = record.target and "agreement"
                or record.unresolved and "not_applicable" or nil
            local bare_canonical = record.target and "unavailable"
                or record.unresolved and "not_applicable" or nil
            assert(m.pointer_predecessor_canonical_status == canonical
                and bare.pointer_predecessor_canonical_status == bare_canonical,
                where .. ": canonical evidence status drift")
            assert(bare.pointer_binding_member_id == nil and bare.pointer_target_member_id == nil,
                where .. ": standalone invented binding identity")
            local legacy = vim.deepcopy(fact)
            legacy.metadata.pointer_binding_member_id = nil
            legacy.metadata.pointer_target_member_id = nil
            legacy.metadata.pointer_predecessor_canonical_status = bare_canonical
            assert(vim.deep_equal(legacy, standalone[i]), where .. ": additive evidence changed legacy fact")
            assert(m.allocation_success == "unknown" and m.ownership == "unknown"
                and m.live_pointer == "unknown" and m.leak_status == "not analyzed",
                where .. ": runtime state fabricated")
        end
        for cursor = 1, #lines do
            local prefix = observations.collect(buffer, root, language, cursor, source)
            local visible = {}
            for _, fact in ipairs(all) do
                if fact.source_line <= cursor then visible[#visible + 1] = fact end
            end
            assert(vim.deep_equal(prefix, visible), language .. ": cursor prefix drift @" .. cursor)
        end
        -- Evidence is optional, order-independent, and not allowed to fall
        -- back to an unrelated outer binding when an inner record is absent.
        assert(vim.deep_equal(observations.collect(buffer, root, language, #lines, {}), standalone),
            language .. ": empty evidence changed legacy facts")
        local reversed, incomplete = {}, {}
        for i = #source, 1, -1 do
            reversed[#reversed + 1] = source[i]
            if source[i].id ~= by_line[6].id then
                incomplete[#incomplete + 1] = source[i]
            end
        end
        assert(vim.deep_equal(observations.collect(buffer, root, language, #lines, reversed), all),
            language .. ": evidence order changed identity")
        local missing_index = member_model.index_bindings(incomplete)
        local missing = observations.collect(buffer, root, language, #lines, incomplete)
        assert(#missing == #expected, language .. ": incomplete evidence fact count")
        for i, record in ipairs(expected) do
            local metadata = missing[i].metadata
            if record.binding == 6 or record.target == 6 then
                assert(metadata.pointer_binding_member_id == nil
                    and metadata.pointer_target_member_id == nil,
                    language .. ": incomplete evidence invented outer binding @" .. record.line)
                -- The exact declaration lookup cannot resolve the absent
                -- inner record. A use lookup can still propose the outer
                -- parameter. The reducer compares BEFORE suppressing this
                -- unsafe candidate; the published IDs must remain absent.
                local canonical, bare_canonical
                if record.target == 6 then
                    local col = assert(lines[record.line]:find("ptr", 1, true)) - 1
                    local candidate = member_model.resolve_binding_at(
                        missing_index, "ptr", record.line, col)
                    assert(candidate == by_line[2].id,
                        language .. ": expected provisional outer candidate @" .. record.line)
                    canonical, bare_canonical = "incomplete", "unavailable"
                    assert(metadata.pointer_predecessor_status == "direct_source_predecessor"
                        and metadata.pointer_predecessor_id == missing[record.predecessor].id,
                        language .. ": incomplete source predecessor drift @" .. record.line)
                end
                local actual = metadata.pointer_predecessor_canonical_status
                print("OBSERVED incomplete inner canonical " .. language .. " @" .. record.line
                    .. " actual=" .. tostring(actual) .. " expected=" .. tostring(canonical)
                    .. " published_binding=" .. tostring(metadata.pointer_binding_member_id)
                    .. " published_target=" .. tostring(metadata.pointer_target_member_id))
                assert(actual == canonical,
                    language .. ": incomplete inner canonical status @" .. record.line
                        .. " expected=" .. tostring(canonical) .. " actual=" .. tostring(actual))
                assert(standalone[i].metadata.pointer_predecessor_canonical_status == bare_canonical,
                    language .. ": standalone canonical control @" .. record.line)
                local normalized = vim.deepcopy(missing[i])
                normalized.metadata.pointer_predecessor_canonical_status = bare_canonical
                assert(vim.deep_equal(normalized, standalone[i]),
                    language .. ": incomplete inner nonidentity drift @" .. record.line)
            else
                assert(vim.deep_equal(missing[i], all[i]),
                    language .. ": unrelated incomplete evidence drift @" .. record.line)
            end
        end
        assert(vim.deep_equal(source, snapshot), language .. ": shared evidence mutated")
        print("PASS " .. language .. " optional, reordered and incomplete pointer identity evidence")
        vim.api.nvim_buf_delete(buffer, { force = true })
    end
    assert(#defects == 0, "pointer Scope Member identity mismatches=" .. #defects
        .. " first=" .. tostring(defects[1]))
    print("PASS Tracker_HUD C/C++ pointer Scope Member identity smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL C/C++ pointer Scope Member identity smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
