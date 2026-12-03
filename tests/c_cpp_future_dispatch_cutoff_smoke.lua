-- Checkpoint 305: stop dispatch at the first future sibling on a valid
-- source-ordered tree. Preserve raw replay, reduction and public facts.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    local clock = (vim.uv or vim.loop).hrtime

    local function collect(buf, root, language, line, source, session, exhaustive, instrument)
        local work = {}
        local opts = { discovery_session = session, retain_future_dispatches = exhaustive,
            profile_prefix = "cutoff" }
        if instrument then
            opts.profile_counter = function(name, value)
                work[assert(name:match("^cutoff%.(.+)$"))] = value
            end
        end
        local started = clock()
        local facts = memory.collect(buf, root, language, line, source, opts)
        return facts, work, (clock()-started)/1e6
    end
    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = require("tracker_hud.adapters." .. language .. ".init")
        assert(registry.register(adapter))
        local cpp = language == "cpp"
        local ptr = cpp and "int *ptr" or "void *ptr"
        local alloc = cpp and "new int(1)" or "malloc(16)"
        local null = cpp and "nullptr" or "0"
        local release = cpp and "delete ptr;" or "free(ptr);"
        local function make(lines, malformed)
            local buf = vim.api.nvim_create_buf(false, true)
            vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
            vim.bo[buf].filetype = language
            assert(registry.configure_adapter_for_buffer(language, buf, {}))
            local root = vim.treesitter.get_parser(buf, language):parse()[1]:root()
            assert(root:has_error() == (malformed == true), language .. ": grammar shape")
            return buf, root, members.collect(buf, root, adapter, {})
        end
        local function compare(buf, root, line, source, ref, opt)
            local expected, a = collect(buf, root, language, line, source, ref, true, true)
            local actual, b = collect(buf, root, language, line, source, opt, false, true)
            local where = language .. " line=" .. line
            assert(vim.deep_equal(expected, actual)
                and vim.deep_equal(actual, memory.collect(buf, root, language, line, source)),
                where .. ": source parity")
            for name, value in pairs(a) do
                if name ~= "discovery_dispatches" and name ~= "discovery_future_rejected" then
                    assert(b[name] == value, where .. ": work drift " .. name)
                end
            end
            assert(b.discovery_future_rejected <= a.discovery_future_rejected
                and a.discovery_dispatches - b.discovery_dispatches
                    == a.discovery_future_rejected - b.discovery_future_rejected,
                where .. ": dispatch conservation")
            for _, work in ipairs({a,b}) do
                assert(work.discovery_dispatches == work.nodes_visited
                    + work.discovery_future_rejected + (work.discovery_subtree_hits or 0),
                    where .. ": dispatch partition")
            end
            if root:has_error() then
                assert(vim.deep_equal(a,b), where .. ": malformed tree fallback")
            end
            return actual, a, b
        end
        for _, count in ipairs({ 8, 24, 96 }) do
            local lines = { "// future dispatch workload" }
            for i = 1, count do
                lines[#lines+1] = "void example_" .. i .. "(" .. ptr .. ") {"
                lines[#lines+1] = "    ptr = " .. alloc .. ";"
                lines[#lines+1] = "    " .. release
                lines[#lines+1] = "}"
            end
            local buf, root, source = make(lines)
            local original = vim.deepcopy(source)
            local ref, opt = memory.new_discovery_session(), memory.new_discovery_session()
            local ad, bd, af, bf = 0,0,0,0
            local expected, retained, saved = {}, nil, nil
            for i = 1, count do
                local facts, a, b = compare(buf, root, 1+4*i, source, ref, opt)
                assert(#facts == 2*i and a.discovery_future_rejected == count-i
                    and b.discovery_future_rejected == (i < count and 1 or 0),
                    language .. ": exact future boundary")
                assert(b.identity_requests == 2 and b.discovery_entries_reused == 2*(i-1),
                    language .. ": discovery work drift")
                ad,bd = ad+a.discovery_dispatches,bd+b.discovery_dispatches
                af,bf = af+a.discovery_future_rejected,bf+b.discovery_future_rejected
                expected[i] = facts
                if i == 1 then retained,saved = facts,vim.deepcopy(facts) end
                assert(vim.deep_equal(retained,saved), language .. ": historical facts")
            end
            local baseline = (cpp and 33 or 35)*count + 1 + count*(count-1)/2 + count*(count-1)/2 + count-1
            assert(ad == baseline and af == count*(count-1)/2 and bf == count-1
                and bd == ad-af+bf and vim.deep_equal(source,original),
                language .. ": cumulative dispatch count")
            print(string.format("OBSERVED future cutoff %s callables=%d reference_dispatches=%d optimized_dispatches=%d reference_future=%d optimized_future=%d avoided=%d",
                language,count,ad,bd,af,bf,ad-bd))
            local timings = {{},{}}
            for trial = 1,3 do
                for _, mode in ipairs(trial%2 == 1 and {1,2} or {2,1}) do
                    collectgarbage("collect")
                    local session = memory.new_discovery_session()
                    local elapsed = 0
                    for i = 1,count do
                        local facts, _, ms = collect(buf,root,language,1+4*i,source,session,mode==1,false)
                        elapsed = elapsed+ms
                        assert(vim.deep_equal(facts,expected[i]), language .. ": timed parity")
                    end
                    timings[mode][trial] = elapsed
                end
            end
            table.sort(timings[1]); table.sort(timings[2])
            print(string.format("OBSERVED cutoff timing %s callables=%d exhaustive_median_ms=%.3f cutoff_median_ms=%.3f exhaustive_min_ms=%.3f exhaustive_max_ms=%.3f cutoff_min_ms=%.3f cutoff_max_ms=%.3f trials=3",
                language,count,timings[1][2],timings[2][2],timings[1][1],timings[1][3],timings[2][1],timings[2][3]))
            vim.api.nvim_buf_delete(buf,{force=true})
        end
        local lines = {
            "// cutoff multiline fixture",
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
        local buf,root,source = make(lines)
        local ref,opt = memory.new_discovery_session(),memory.new_discovery_session()
        local facts
        for line=1,#lines do facts=compare(buf,root,line,source,ref,opt) end
        assert(#facts==7 and facts[2].metadata.pointer_predecessor_id==facts[1].id
            and not facts[3].metadata.pointer_predecessor_id
            and facts[4].metadata.pointer_predecessor_id==facts[1].id
            and not facts[5].metadata.pointer_predecessor_id
            and facts[7].metadata.pointer_predecessor_id==facts[6].id,
            language .. ": barrier/lineage expectations")
        local saved=vim.deepcopy(facts)
        for line=#lines,1,-1 do compare(buf,root,line,source,ref,opt) end
        vim.api.nvim_buf_set_lines(buf,7,8,false,{"        " .. alloc .. ";"})
        root=vim.treesitter.get_parser(buf,language):parse()[1]:root()
        source=members.collect(buf,root,adapter,{})
        local edited,_,work=compare(buf,root,#lines,source,ref,opt)
        assert(#edited==8 and work.discovery_nodes_reused==0, language .. ": revision")
        vim.api.nvim_buf_set_lines(buf,7,8,false,{lines[8]})
        root=vim.treesitter.get_parser(buf,language):parse()[1]:root()
        source=members.collect(buf,root,adapter,{})
        local restored
        restored,_,work=compare(buf,root,#lines,source,ref,opt)
        assert(vim.deep_equal(restored,saved) and work.discovery_nodes_reused==0,
            language .. ": restored revision")
        vim.api.nvim_buf_delete(buf,{force=true})
        -- Broken syntax must keep the exhaustive reference walk.
        lines[#lines+1]="void broken( {"
        buf,root,source=make(lines,true)
        ref,opt=memory.new_discovery_session(),memory.new_discovery_session()
        for line=1,#lines do compare(buf,root,line,source,ref,opt) end
        vim.api.nvim_buf_delete(buf,{force=true})
        print("PASS " .. language .. " future cutoff multiline, backward, revision and malformed fallback")
    end
    print("PASS Tracker_HUD C/C++ future dispatch cutoff smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL future dispatch cutoff smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
