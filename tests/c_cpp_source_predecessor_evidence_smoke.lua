-- Checkpoint 307: source predecessor explanation is additive evidence.
-- Pure shared contract plus real C/C++ parser, ordinary context and cache paths.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local relation = require("tracker_hud.source_relation_evidence")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
    local context = require("tracker_hud.context")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    local function check(present, kind, target, candidate, status, canonical)
        local s, c = relation.classify(present, kind, target, candidate)
        assert(s == status and c == canonical, "shared relation evidence contract")
    end
    check(false, "observation", "a", "a", "target_not_observed", "not_applicable")
    check(true, nil, "a", nil, "no_visible_predecessor", "not_applicable")
    check(true, "invalid", "a", "a", "unresolved_candidate", "not_applicable")
    for _, kind in ipairs({"observation", "barrier"}) do
        local status = kind == "observation" and "direct_source_predecessor" or "blocked_by_source_entry"
        check(true, kind, "a", "a", status, "agreement")
        check(true, kind, "a", "b", status, "conflict")
        check(true, kind, "a", nil, status, "incomplete")
        check(true, kind, nil, "b", status, "incomplete")
        check(true, kind, nil, nil, status, "unavailable")
        check(true, kind, "", false, status, "unavailable")
    end
    print("PASS shared source relation evidence outcomes and canonical independence")
    for _, language in ipairs({"c", "cpp"}) do
        local adapter = require("tracker_hud.adapters." .. language .. ".init")
        assert(registry.register(adapter))
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local null = cpp and "nullptr" or "0"
        local release = cpp and "delete ptr;" or "free(ptr);"
        local unbound = cpp and "delete (ptr + 1);" or "free(0);"
        -- First twelve lines are the accepted 301/304/305 multiline fixture.
        -- Additional callable tests no predecessor and a non-direct target.
        local lines = {
            "// predecessor evidence fixture",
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
            "void other(" .. ptr .. ") {",
            "    " .. release,
            "    " .. unbound,
            "}",
        }
        local buf = vim.api.nvim_create_buf(false,true)
        vim.api.nvim_buf_set_lines(buf,0,-1,false,lines)
        vim.bo[buf].filetype = language
        vim.api.nvim_set_current_buf(buf)
        local config = {}
        assert(registry.configure_adapter_for_buffer(language,buf,config))
        local root = vim.treesitter.get_parser(buf,language):parse()[1]:root()
        assert(not root:has_error(), language .. ": grammar")
        local source = members.collect(buf,root,adapter,{})
        local session = memory.new_discovery_session()
        local snapshots = {}
        local function refresh(line)
            vim.api.nvim_win_set_cursor(0,{line,0})
            local ctx = context.get_cursor_context(buf,config)
            local expected = memory.collect(buf,root,language,line,ctx.all_scope_members)
            local direct = memory.collect(buf,root,language,line,source,{discovery_session=session})
            assert(vim.deep_equal(expected,ctx.source_memory_facts)
                and vim.deep_equal(expected,direct), language .. ": context/discovery parity @" .. line)
            local heap, events = {}, {}
            for _, f in ipairs(ctx.heap) do heap[f.id]=f end
            for _, f in ipairs(ctx.events) do events[f.id]=f end
            for _, fact in ipairs(expected) do
                local m = fact.metadata
                assert(m.allocation_success=="unknown" and m.ownership=="unknown"
                    and m.live_pointer=="unknown" and m.leak_status=="not analyzed",
                    language .. ": invented runtime state")
                for _, key in ipairs({"pointer_predecessor_status","pointer_predecessor_canonical_status",
                    "pointer_predecessor_barrier_origin","pointer_predecessor_barrier_line",
                    "pointer_predecessor_barrier_column","pointer_predecessor_id"}) do
                    assert(heap[fact.id].metadata[key]==m[key]
                        and events["event:"..fact.id].metadata[key]==m[key],
                        language .. ": projection " .. key)
                end
            end
            return expected
        end
        for line=1,#lines do snapshots[line]=vim.deepcopy(refresh(line)) end
        local facts=snapshots[#lines]
        assert(#facts==9, language .. ": fact count")
        local function expect(i,status,canonical,prior,origin,barrier_line)
            local m=facts[i].metadata
            assert(m.pointer_predecessor_status==status and m.pointer_predecessor_canonical_status==canonical,
                language .. ": status @" .. i .. " got " .. tostring(m.pointer_predecessor_status)
                    .. "/" .. tostring(m.pointer_predecessor_canonical_status))
            assert(m.pointer_predecessor_id==(prior and facts[prior].id or nil)
                and m.pointer_predecessor_barrier_origin==origin
                and m.pointer_predecessor_barrier_line==barrier_line,
                language .. ": lineage/barrier @" .. i)
            if origin then
                assert(type(m.pointer_predecessor_barrier_column)=="number", language .. ": barrier column")
            else
                assert(m.pointer_predecessor_barrier_column==nil, language .. ": fabricated barrier")
            end
        end
        expect(1,nil,nil)
        expect(2,"direct_source_predecessor","agreement",1)
        expect(3,"blocked_by_source_entry","agreement",nil,"declaration",6)
        expect(4,"direct_source_predecessor","agreement",1)
        expect(5,"blocked_by_source_entry","agreement",nil,"assignment",8)
        expect(6,nil,nil)
        expect(7,"direct_source_predecessor","agreement",6)
        expect(8,"no_visible_predecessor","not_applicable")
        expect(9,"target_not_observed","not_applicable")
        local no_evidence=memory.collect(buf,root,language,#lines)
        assert(no_evidence[2].metadata.pointer_predecessor_canonical_status=="unavailable"
            and no_evidence[2].metadata.pointer_predecessor_id==no_evidence[1].id,
            language .. ": standalone source relationship")
        for line=#lines,1,-1 do
            assert(vim.deep_equal(refresh(line),snapshots[line]), language .. ": backward parity")
        end
        local consumer=refresh(#lines)
        consumer[3].metadata.pointer_predecessor_barrier_line=-1
        assert(vim.deep_equal(refresh(#lines),facts), language .. ": consumer mutation")
        -- Rebuild source evidence after a revision; the former barrier becomes
        -- a producer. Restore the original and require exact public parity.
        vim.api.nvim_buf_set_lines(buf,7,8,false,{"        " .. alloc .. ";"})
        root=vim.treesitter.get_parser(buf,language):parse()[1]:root()
        assert(not root:has_error())
        source=members.collect(buf,root,adapter,{})
        local edited=refresh(#lines)
        assert(#edited==10 and edited[6].metadata.pointer_predecessor_id==edited[5].id
            and edited[6].metadata.pointer_predecessor_status=="direct_source_predecessor"
            and edited[6].metadata.pointer_predecessor_barrier_line==nil, language .. ": edited evidence")
        vim.api.nvim_buf_set_lines(buf,7,8,false,{lines[8]})
        root=vim.treesitter.get_parser(buf,language):parse()[1]:root()
        source=members.collect(buf,root,adapter,{})
        assert(vim.deep_equal(refresh(#lines),facts), language .. ": restored evidence")
        print("PASS " .. language .. " predecessor evidence: direct, declaration/assignment barrier, missing, non-direct target, backward and revision")
        vim.api.nvim_buf_delete(buf,{force=true})
    end
    print("PASS Tracker_HUD C/C++ source predecessor evidence smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL source predecessor evidence smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
