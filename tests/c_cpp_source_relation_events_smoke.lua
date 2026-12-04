-- Checkpoint 309: shared Heap/Events detail descriptors, no inference.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local presentation = require("tracker_hud.source_relation_presentation")
    local heap_tree = require("tracker_hud.sections.low_level.heap_tree")
    local event_tree = require("tracker_hud.event_tree")
    local events = require("tracker_hud.events")
    local memory = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
    local context = require("tracker_hud.context")
    local registry = require("tracker_hud.adapters.registry")
    registry.clear()
    local keys = {"source_relation", "canonical_relation", "predecessor_id", "barrier_position"}
    local function relation_rows(node)
        local out, seen = {}, {}
        for _, child in ipairs(node.children) do
            for _, key in ipairs(keys) do
                if child.id == node.id .. ":" .. key then
                    assert(not seen[key], "duplicate relation detail")
                    seen[key] = true
                    out[#out + 1] = child.label
                end
            end
        end
        return out
    end
    local function check(event, heap)
        local before_event, before_heap = vim.deepcopy(event), vim.deepcopy(heap)
        local e = assert(event_tree.build({event})[1])
        local h = assert(heap_tree.build_tree({heap}).children[1])
        local rows = presentation.details(event.metadata)
        local expected = {}
        for _, row in ipairs(rows) do expected[#expected+1] = row.key .. ": " .. row.value end
        assert(vim.deep_equal(relation_rows(e),expected)
            and vim.deep_equal(relation_rows(h),expected), "Heap/Events wording/order parity")
        assert(e.id == event.id and e.default_expanded == false
            and e.source_line == event.source_line and e.source_column == event.source_column,
            "Events identity, source range or expansion drift")
        assert(vim.deep_equal(before_event,event) and vim.deep_equal(before_heap,heap),
            "presentation mutated input")
        if rows[1] then
            rows[1].value = "consumer mutation"
            assert(vim.deep_equal(relation_rows(event_tree.build({event})[1]),expected),
                "descriptor consumer mutation")
        end
        return expected
    end
    local status = "direct_source_predecessor"
    local canonical = {
        agreement="Canonical binding evidence agrees",
        conflict="Canonical binding evidence conflicts",
        incomplete="Canonical binding evidence incomplete",
        unavailable="Canonical binding evidence unavailable",
        not_applicable="Canonical comparison not applicable",
    }
    for code, words in pairs(canonical) do
        local metadata = {pointer_predecessor_status=status,
            pointer_predecessor_canonical_status=code, pointer_predecessor_id="source:1"}
        local e = {id="event:sample",kind="memory_source_observation",name="release",metadata=metadata}
        local h = {id="sample",kind="heap_release_site",name="release",metadata=metadata}
        local expected = check(e,h)
        assert(vim.deep_equal(expected, {
            "source relation: Prior source observation found (source order only)",
            "binding evidence: " .. words, "source predecessor ID: source:1",
        }), "canonical presentation " .. code)
    end
    for _, metadata in ipairs({{}, {pointer_predecessor_status="future_vocabulary"},
        {pointer_predecessor_status={}}}) do
        local e = {id="event:absent",kind="memory_source_observation",name="release",metadata=metadata}
        local h = {id="absent",kind="heap_release_site",name="release",metadata=metadata}
        assert(#check(e,h)==0, "absent or unsupported evidence")
    end
    -- Even metadata with this vocabulary must not affect unrelated Events.
    local unrelated = {
        {id="asm:legacy",kind="instruction_event",category="instruction",name="call",
            role="call observed",source="instruction",metadata={}},
        {id="py:legacy",kind="event",category="data model",name="model",
            source="python_object_model",metadata={}},
    }
    local legacy = event_tree.build(unrelated)
    local injected = vim.deepcopy(unrelated)
    for _, e in ipairs(injected) do
        e.metadata.pointer_predecessor_status = status
        e.metadata.pointer_predecessor_canonical_status = "agreement"
    end
    local actual = event_tree.build(injected)
    assert(#legacy==2 and #actual==2 and actual[2].kind=="event_group",
        "legacy grouping drift")
    assert(vim.deep_equal(legacy[1].children,actual[1].children)
        and vim.deep_equal(legacy[2].children[1].children,actual[2].children[1].children)
        and legacy[1].label==actual[1].label and legacy[2].label==actual[2].label,
        "unrelated Events presentation drift")
    print("PASS shared detail descriptors, canonical wordings, absent evidence and unrelated Events isolation")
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
            local facts = memory.collect(buf,root,language,line,ctx.all_scope_members)
            local direct = memory.collect(buf,root,language,line,source,{discovery_session=session})
            assert(vim.deep_equal(facts,ctx.source_memory_facts)
                and vim.deep_equal(facts,direct), language .. ": fact parity")
            local heap, event, result = {}, {}, {}
            for _, f in ipairs(ctx.heap) do heap[f.id]=f end
            for _, f in ipairs(ctx.events) do event[f.id]=f end
            assert(#ctx.heap==#facts and #ctx.events==#facts, language .. ": projection counts")
            for _, fact in ipairs(facts) do
                local e,h = assert(event["event:"..fact.id]),assert(heap[fact.id])
                assert(vim.deep_equal(e.metadata,fact.metadata)
                    and vim.deep_equal(h.metadata,fact.metadata), language .. ": metadata parity")
                local m = fact.metadata
                assert(m.allocation_success=="unknown" and m.ownership=="unknown"
                    and m.live_pointer=="unknown" and m.leak_status=="not analyzed",
                    language .. ": runtime certainty drift")
                result[fact.id]=check(e,h)
            end
            return result,facts
        end
        for line=1,#lines do snapshots[line]=refresh(line) end
        local final,facts=refresh(#lines)
        assert(#facts==9, language .. ": fact count")
        local expected_counts={0,3,3,3,3,0,3,2,2}
        for i,fact in ipairs(facts) do
            local rows=final[fact.id]
            assert(#rows==expected_counts[i], language .. ": detail count @" .. i)
            if #rows>0 then print("OBSERVED Events relation " .. language .. " @" .. i
                .. ": " .. table.concat(rows," | ")) end
        end
        -- Same-line releases must be joined by ID, never presentation order.
        assert(facts[3].source_line==facts[4].source_line
            and final[facts[3].id][1]=="source relation: Source lineage stopped by a declaration"
            and final[facts[4].id][1]=="source relation: Prior source observation found (source order only)",
            language .. ": same-line detail separation")
        for line=#lines,1,-1 do
            assert(vim.deep_equal(refresh(line),snapshots[line]), language .. ": backward parity")
        end
        local standalone=memory.collect(buf,root,language,#lines)
        local projected=events.collect({source_memory_facts=standalone,cursor={line=#lines}})
        local by_id={}
        for _, e in ipairs(projected) do by_id[e.id]=e end
        local bare=assert(by_id["event:"..standalone[2].id])
        assert(relation_rows(event_tree.build({bare})[1])[2]=="binding evidence: Canonical binding evidence unavailable",
            language .. ": standalone event wording")
        vim.api.nvim_buf_set_lines(buf,7,8,false,{"        " .. alloc .. ";"})
        root=vim.treesitter.get_parser(buf,language):parse()[1]:root()
        assert(not root:has_error())
        source=members.collect(buf,root,adapter,{})
        local changed,edited=refresh(#lines)
        assert(#edited==10 and changed[edited[6].id][1]=="source relation: Prior source observation found (source order only)",
            language .. ": revised Events details")
        vim.api.nvim_buf_set_lines(buf,7,8,false,{lines[8]})
        root=vim.treesitter.get_parser(buf,language):parse()[1]:root()
        source=members.collect(buf,root,adapter,{})
        assert(vim.deep_equal(refresh(#lines),final), language .. ": restored Events details")
        print("PASS " .. language .. " expanded Events/Heap relation parity, same-line IDs and revision controls")
        vim.api.nvim_buf_delete(buf,{force=true})
    end
    print("PASS Tracker_HUD C/C++ source relation Events smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL source relation Events smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
