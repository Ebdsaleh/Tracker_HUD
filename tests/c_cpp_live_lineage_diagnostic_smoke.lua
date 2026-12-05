-- CH329 first tranche: source-order pointer evidence through the actual
-- expanded Heap and Events panel and frozen Recorder v1. No runtime claims.
-- Reuse the accepted CH307 source fixture; independently assert its facts.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root)==1 then vim.opt.runtimepath:append(parser_root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local hud=require("tracker_hud.hud")
    local sections=require("tracker_hud.hud_sections")
    local nodes=require("tracker_hud.hud_nodes")
    local event_tree=require("tracker_hud.event_tree")
    local heap_tree=require("tracker_hud.sections.low_level.heap_tree")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local inspect=require("tracker_hud.inspect_mode")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=52,visual_language={mode="plain"}}
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    vim.o.hidden=true
    local win=api.nvim_get_current_win()
    local positions=0
    local function group(s,id)
        for _,g in ipairs(s.sections) do if g.id==id then return g end end
        error("missing group "..id)
    end
    for _,lang in ipairs({"c","cpp"}) do
        nodes.reset()
        local cpp=lang=="cpp"
        local ptr=cpp and "int *ptr" or "void *ptr"
        local alloc=cpp and "new int(1)" or "malloc(16)"
        local null=cpp and "nullptr" or "0"
        local release=cpp and "delete ptr;" or "free(ptr);"
        local source={
            "// predecessor evidence fixture",
            "void example("..ptr..") {",
            "    ptr =",
            "        "..alloc..";",
            "    "..release,
            "    { "..ptr.." = "..null.."; "..release.." } "..release,
            "    ptr =",
            "        "..null..";",
            "    "..release,
            "    ptr = ("..alloc..");",
            "    "..release,
            "}",
            "void other("..ptr..") {",
            "    "..release,
            cpp and "    delete (ptr + 1);" or "    free(0);",
            "}",
        }
        local a=cpp and "new" or "malloc"
        local d=cpp and "delete" or "free"
        local direct="direct_source_predecessor"
        local blocked="blocked_by_source_entry"
        local expected={
            {line=4,name=a},
            {line=5,name=d,status=direct,canonical="agreement",prior=1},
            {line=6,name=d,status=blocked,canonical="agreement",origin="declaration",barrier=6},
            {line=6,name=d,status=direct,canonical="agreement",prior=1},
            {line=9,name=d,status=blocked,canonical="agreement",origin="assignment",barrier=8},
            {line=10,name=a},
            {line=11,name=d,status=direct,canonical="agreement",prior=6},
            {line=14,name=d,status="no_visible_predecessor",canonical="not_applicable"},
            {line=15,name=d,status="target_not_observed",canonical="not_applicable"},
        }
        local buf=api.nvim_create_buf(false,false)
        api.nvim_buf_set_lines(buf,0,-1,false,source)
        api.nvim_set_current_win(win)
        api.nvim_win_set_buf(win,buf)
        vim.bo[buf].filetype=lang
        vim.wo[win].foldenable=false
        vim.wo[win].scrolloff=0
        assert(not vim.treesitter.get_parser(buf,lang):parse()[1]:root():has_error())
        local function check(line,truth)
            api.nvim_win_set_cursor(win,{line,0})
            api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
            local ctx=assert(state.source_context)
            assert(not ctx.unavailable and ctx.cursor.line==line and state.source_bufnr==buf
                and state.source_winid==win and api.nvim_get_current_win()==win)
            local facts=ctx.source_memory_facts
            local n=0
            for _,e in ipairs(truth) do if e.line<=line then n=n+1 end end
            assert(#facts==n and #ctx.heap==n and #ctx.events==n,
                lang.." source/Heap/Events count at "..line)
            local ids,heaps,events={},{},{}
            for _,m in ipairs(ctx.heap) do assert(not heaps[m.id]);heaps[m.id]=m end
            for _,m in ipairs(ctx.events) do assert(not events[m.id]);events[m.id]=m end
            local function evidence(m,e,prior)
                assert(m.allocation_success=="unknown" and m.ownership=="unknown"
                    and m.live_pointer=="unknown" and m.leak_status=="not analyzed",
                    "invented runtime state")
                assert(m.pointer_predecessor_status==e.status
                    and m.pointer_predecessor_canonical_status==e.canonical
                    and m.pointer_predecessor_id==prior
                    and m.pointer_predecessor_barrier_origin==e.origin
                    and m.pointer_predecessor_barrier_line==e.barrier,
                    lang.." wrong lineage "..e.line.." "..tostring(m.pointer_predecessor_status))
                if e.barrier then assert(type(m.pointer_predecessor_barrier_column)=="number")
                else assert(m.pointer_predecessor_barrier_column==nil) end
            end
            for i,f in ipairs(facts) do
                local e=truth[i]
                assert(f.source_line==e.line and f.name==e.name and f.id and not ids[f.id],
                    "wrong/duplicate observation "..i)
                ids[f.id]=true
                local prior=e.prior and facts[e.prior].id or nil
                evidence(f.metadata,e,prior)
                local heap=assert(heaps[f.id])
                local event=assert(events["event:"..f.id])
                assert(heap.source_line==e.line and event.source_line==e.line
                    and heap.name==e.name and event.name==e.name
                    and event.kind=="memory_source_observation")
                evidence(heap.metadata,e,prior)
                evidence(event.metadata,e,prior)
            end
            for _,id in ipairs({"heap","events"}) do
                if not sections.is_expanded(id) then assert(sections.toggle(id)) end
            end
            for _,root in ipairs(heap_tree.build_tree(ctx.heap).children) do nodes.expand_tree(root) end
            for _,root in ipairs(event_tree.build(ctx.events)) do nodes.expand_tree(root) end
            assert(hud.update_panel())
            local panelwin
            for _,w in ipairs(api.nvim_list_wins()) do if hud.is_panel_window(w) then panelwin=w end end
            assert(panelwin)
            local panelbuf=api.nvim_win_get_buf(panelwin)
            local rows=api.nvim_buf_get_lines(panelbuf,0,-1,false)
            local targets={}
            for i=1,#rows do
                api.nvim_win_set_cursor(panelwin,{i,0})
                local target=hud.get_target_at_panel_cursor()
                if target then targets[target.id]=target end
            end
            for _,f in ipairs(facts) do
                for _,id in ipairs({f.id,"event:"..f.id}) do
                    assert(targets[id] and targets[id].source_line==f.source_line,
                        "missing/wrong actual panel target "..id)
                end
            end
            -- Actual panel detail text: do not equate Recorder model text with
            -- the physical panel. The identity check above is independent.
            local panel_text=table.concat(rows," ")
            if n>=2 then
                assert(panel_text:find("Prior source observation",1,true),
                    "direct predecessor evidence absent from expanded panel")
            end
            if n>=3 then
                assert(panel_text:find("Source lineage stopped",1,true),
                    "barrier evidence absent from expanded panel")
            end
            local tick=api.nvim_buf_get_changedtick(buf)
            local s=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
                include_scope=true,include_low_level=true,include_rendered_text=true,
                panel_width=api.nvim_win_get_width(panelwin),inspect_mode=inspect.get_mode()})))))
            local recorded=group(s,"source_memory").records
            assert(vim.deep_equal(recorded,facts),"source record parity")
            for _,id in ipairs({"heap","events"}) do
                local by_id={}
                for _,m in ipairs(group(s,id).records) do assert(not by_id[m.id]);by_id[m.id]=m end
                assert(#group(s,id).records==n)
                for i,f in ipairs(facts) do
                    local m=assert(by_id[id=="heap" and f.id or "event:"..f.id])
                    evidence(m.metadata,truth[i],truth[i].prior and facts[truth[i].prior].id or nil)
                    assert(m.source_line==f.source_line)
                end
            end
            assert(#group(s,"registers").records==0 and #group(s,"stack").records==0,
                "C-family source observations acquired machine state")
            assert(s.source.buffer_id==buf and s.source.changedtick==tick and s.cursor.line==line
                and state.source_context==ctx and api.nvim_get_current_win()==win
                and api.nvim_buf_get_changedtick(buf)==tick
                and vim.deep_equal(rows,api.nvim_buf_get_lines(panelbuf,0,-1,false)))
            positions=positions+1
            print("OBSERVED live lineage "..lang.." line="..line.." facts="..n
                .." panel_targets=exact recorder=exact runtime=unknown")
            return vim.deepcopy(recorded)
        end
        local early=check(3,expected)
        check(4,expected)
        check(5,expected)
        check(6,expected)
        check(9,expected)
        check(11,expected)
        local final=check(15,expected)
        assert(vim.deep_equal(check(3,expected),early),"backward prefix parity")
        -- Replace an assignment barrier with a real source allocation site.
        api.nvim_buf_set_lines(buf,7,8,false,{"        "..alloc..";"})
        local edited=vim.deepcopy(expected)
        table.insert(edited,5,{line=8,name=a})
        edited[6]={line=9,name=d,status=direct,canonical="agreement",prior=5}
        edited[8].prior=7
        check(15,edited)
        api.nvim_buf_set_lines(buf,7,8,false,{source[8]})
        assert(vim.deep_equal(check(15,expected),final),"restored source lineage parity")
        assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source))
        print("PASS "..lang.." live direct lineage, barriers, callable isolation and revision restoration")
    end
    assert(positions==20)
    print("PASS Tracker_HUD C/C++ live lineage diagnostic smoke: positions="..positions)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL C/C++ live lineage diagnostic: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
