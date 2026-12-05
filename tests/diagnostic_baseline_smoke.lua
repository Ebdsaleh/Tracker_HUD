-- CH327 diagnostic baseline, after the accepted reliability repair.
-- Ordinary headless regression: real refreshes, real panel rows and frozen
-- recorder evidence. Timings are observational, never a wall-clock gate.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root)==1 then vim.opt.runtimepath:append(parser_root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local context=require("tracker_hud.context")
    local hud=require("tracker_hud.hud")
    local state=require("tracker_hud.state")
    local inspect=require("tracker_hud.inspect_mode")
    local profile=require("tracker_hud.analysis_profile")
    local capture=require("tracker_hud.analysis_capture")
    local exporter=require("tracker_hud.analysis_export")
    local core={"scope","scope_members","warnings"}
    local extended={"scope","scope_members","registers","events","stack","heap","warnings"}
    local fixtures={
        {lang="lua",order=core,comment="-- tail",block=function(i)
            return {"local function example"..i.."(value)",
                "    local result = value + 1","    return result","end",
                "-- outside","-- next","-- comment","-- boundary"}
        end},
        {lang="python",order={"scope","scope_members","events","warnings"},
            comment="# tail",block=function(i)
            return {"def example"..i.."(value):","    result = value + 1",
                "    return result","# outside","# next","# comment","# boundary",""}
        end},
        {lang="c",order=extended,comment="// tail",block=function(i)
            return {"void example"..i.."(void *ptr) {","    ptr=malloc(16);",
                "    free(ptr);","}","// outside","// next","// comment","// boundary"}
        end},
        {lang="cpp",order=extended,comment="// tail",block=function(i)
            return {"void example"..i.."(int *ptr) {","    ptr = new int(7);",
                "    delete ptr;","}","// outside","// next","// comment","// boundary"}
        end},
        {lang="asm",order=extended,comment="; tail",block=function(i)
            return {"mov rax, 42","push rax","pop rdx","mov rbp, 0x1000",
                "mov rdi, [rbp + 8]","mov ah, 0x3C","mov eax, esi","; boundary"}
        end},
    }
    vim.o.hidden=true
    tracker.setup({namespace={prefix="Hud"},keymaps={enabled=false},
        display="panel",panel_position="right",panel_size=52,
        visual_language={mode="plain"},presentation={mode="standard"},
        analysis={profile={enabled=true,max_samples=128,large_jump_lines=50}}})
    local win=api.nvim_get_current_win()
    local original_context,original_render=context.get_cursor_context,hud.render
    local calls,active_config=0,nil
    context.get_cursor_context=function(...)
        calls=calls+1
        return original_context(...)
    end
    hud.render=function(ctx,config,source_win)
        active_config=config
        return original_render(ctx,config,source_win)
    end
    print("OBSERVED diagnostic setup source: "..debug.getinfo(tracker.setup,"S").source)
    print("OBSERVED diagnostic settings: 3 fresh buffers per adapter; one persistent process; plain/standard; review default; requested width=52")
    local function panel()
        for _,w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then
                return w,api.nvim_buf_get_lines(api.nvim_win_get_buf(w),0,-1,false)
            end
        end
        error("diagnostic panel missing")
    end
    local function stats(values)
        local sorted=vim.deepcopy(values)
        table.sort(sorted)
        local n=#sorted
        local median=n%2==1 and sorted[(n+1)/2]
            or (sorted[n/2]+sorted[n/2+1])/2
        return string.format("n=%d min_ms=%.3f median_ms=%.3f p95_ms=%.3f max_ms=%.3f",
            n,sorted[1],median,sorted[math.ceil(n*.95)],sorted[n])
    end
    local function group(snapshot,id)
        for _,g in ipairs(snapshot.sections) do if g.id==id then return g end end
    end
    local combinations,refreshes=0,0
    for _,f in ipairs(fixtures) do
        local source={}
        if f.lang=="asm" then source={"bits 64","; platform=linux;"} end
        for i=1,8 do
            for _,line in ipairs(f.block(i)) do source[#source+1]=line end
        end
        -- A separate supported boundary example after the repeated ASM block.
        if f.lang=="asm" then
            for _,line in ipairs({"mov rax, 1","mov rdi, 1","mov rsi, 4096",
                "mov rdx, 5","syscall"}) do source[#source+1]=line end
        end
        source[#source+1]=f.comment
        local near=f.lang=="asm" and 3 or 2
        local far=#source-1
        assert(far-near>=50,"fixture no longer provides a large jump")
        local order={"initial_buffer","warm_step","first_forward_jump","covered_jump","edit","revert"}
        local aggregate={}
        for _,name in ipairs(order) do aggregate[name]={} end
        for trial=1,3 do
            local before=calls
            local buf=api.nvim_create_buf(false,false)
            api.nvim_buf_set_lines(buf,0,-1,false,source)
            vim.bo[buf].filetype=f.lang
            api.nvim_set_current_win(win)
            -- Prevent automatic BufWinEnter from warming this new buffer
            -- before the measured first ordinary refresh. Never clear caches.
            vim.cmd("noautocmd hide buffer "..buf)
            vim.wo[win].foldenable=false
            vim.wo[win].scrolloff=0
            assert(calls==before,"new buffer was analyzed before measurement")
            profile.reset()
            local labels={}
            local function refresh(label,line,event)
                api.nvim_win_set_cursor(win,{line,0})
                local n=calls
                api.nvim_exec_autocmds(event or "CursorMoved",
                    {group="CodeBlockHUD",buffer=buf,modeline=false})
                assert(calls==n+1,"expected one context refresh: "..f.lang.." "..label)
                local ctx=state.source_context
                assert(state.source_bufnr==buf and state.source_winid==win
                    and ctx and not ctx.unavailable and ctx.cursor.line==line
                    and ctx.cursor.column==1,"stale/unavailable context: "..f.lang.." "..label)
                assert(api.nvim_get_current_win()==win and api.nvim_get_current_buf()==buf
                    and vim.deep_equal(api.nvim_win_get_cursor(win),{line,0}),
                    "source position changed: "..f.lang.." "..label)
                labels[#labels+1]=label
            end
            refresh("initial_buffer",near)
            for i=1,40 do refresh("warm_step",near+i%2) end
            refresh("first_forward_jump",far)
            for i=1,10 do refresh("covered_jump",i%2==1 and near or far) end
            for i=1,2 do
                local tick=api.nvim_buf_get_changedtick(buf)
                api.nvim_buf_set_lines(buf,#source-1,#source,false,{f.comment.." edited"})
                assert(api.nvim_buf_get_changedtick(buf)~=tick)
                refresh("edit",far,"TextChanged")
                api.nvim_buf_set_lines(buf,#source-1,#source,false,{f.comment})
                refresh("revert",far,"TextChanged")
            end
            local p=profile.snapshot()
            assert(p.refresh_count==#labels and #p.samples==#labels and #labels==56,
                "profile sample mismatch: "..f.lang)
            local values={}
            for _,name in ipairs(order) do values[name]={} end
            for i,sample in ipairs(p.samples) do
                assert(sample.bufnr==buf and sample.updated and not sample.failed
                    and type(sample.phases.context)=="number"
                    and type(sample.phases.render)=="number",
                    "failed/incomplete measured refresh: "..f.lang.." "..i)
                local label=labels[i]
                values[label][#values[label]+1]=sample.total_ms
                aggregate[label][#aggregate[label]+1]=sample.total_ms
                print(string.format("OBSERVED diagnostic sample %s trial=%d index=%d class=%s line=%d reason=%s total_ms=%.3f context_ms=%.3f render_ms=%.3f scope_hits=%s scope_misses=%s",
                    f.lang,trial,i,label,sample.cursor_line,sample.reason,
                    sample.total_ms,sample.phases.context,sample.phases.render,
                    tostring(sample.counters["context.scope_members.cross_refresh_reuse_applied"] or 0),
                    tostring(sample.counters["context.scope_members.cross_refresh_reuse_miss"] or 0)))
            end
            refreshes=refreshes+#labels
            for _,name in ipairs(order) do
                print("OBSERVED diagnostic timing "..f.lang.." trial="..trial.." class="..name.." "..stats(values[name]))
            end
            assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source),"fixture not restored")
            -- Capture is intentionally outside all measured workloads.
            if trial==1 then
                profile.set_enabled(false)
                local function audit(line,all)
                    api.nvim_win_set_cursor(win,{line,0})
                    api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf})
                    local ctx=assert(state.source_context)
                    assert(ctx.cursor.line==line and ctx.cursor.column==1)
                    assert(vim.deep_equal(ctx.section_layout.order,f.order),
                        "section declaration order changed: "..f.lang)
                    assert(vim.deep_equal(inspect.get_modes(),f.order),"Inspect order changed")
                    local w,rows=panel()
                    assert(table.concat(rows,"\n"):find("Current Line: ["..line.."]",1,true))
                    local actual={}
                    for i=1,#rows do
                        api.nvim_win_set_cursor(w,{i,0})
                        local target=hud.get_target_at_panel_cursor()
                        if target and target.kind=="section" then
                            actual[#actual+1]=target.id
                        end
                    end
                    assert(vim.deep_equal(actual,f.order),"published root order changed: "..f.lang)
                    local tick=api.nvim_buf_get_changedtick(buf)
                    local view=vim.fn.winsaveview()
                    local s,err=capture.capture_current(active_config,{include_scope=true,
                        include_low_level=true,include_rendered_text=true,
                        panel_width=api.nvim_win_get_width(w),inspect_mode=inspect.get_mode()})
                    assert(s,err)
                    assert(s.source.buffer_id==buf and s.source.changedtick==tick
                        and s.source.adapter==f.lang and s.cursor.line==line
                        and s.cursor.byte_column==0,"recorder identity mismatch")
                    local observed={}
                    local counts={}
                    for _,g in ipairs(s.sections) do
                        if g.rendered_lines then
                            observed[#observed+1]=g.id
                            counts[#counts+1]=g.id.."="..#g.records
                        end
                    end
                    assert(vim.deep_equal(observed,f.order),"recorded section order mismatch")
                    assert(group(s,"scope_members_selection").records[1].show_all==all)
                    if f.lang=="c" or f.lang=="cpp" then
                        assert(#group(s,"registers").records==0 and #group(s,"stack").records==0,
                            "unexpected C-family machine-state evidence")
                    end
                    local bytes,why=exporter.encode(s)
                    assert(bytes,why)
                    local _,after=panel()
                    assert(vim.deep_equal(rows,after) and state.source_context==ctx
                        and api.nvim_get_current_win()==win and api.nvim_get_current_buf()==buf
                        and api.nvim_buf_get_changedtick(buf)==tick
                        and vim.deep_equal(vim.fn.winsaveview(),view),"capture changed live publication")
                    print("OBSERVED diagnostic sections "..f.lang.." line="..line
                        .." all="..tostring(all).." "..table.concat(counts,",")
                        .." bytes="..#bytes.." width="..api.nvim_win_get_width(w))
                    print("OBSERVED diagnostic panel "..f.lang.." line="..line
                        .." all="..tostring(all).." "..vim.json.encode(rows))
                    return s
                end
                local first=audit(near,false)
                local later=audit(near+1,false)
                local backward=audit(near,false)
                assert(vim.deep_equal(first,backward),"backward snapshot mismatch: "..f.lang)
                if f.lang=="c" or f.lang=="cpp" then
                    assert(#group(first,"source_memory").records==1
                        and #group(later,"source_memory").records==2,
                        "source observation prefix mismatch: "..f.lang)
                end
                local controls=require("tracker_hud.hud_controls")
                assert(controls.toggle("show_all_scope_members"))
                audit(near,true)
                assert(controls.toggle("show_all_scope_members"))
                if f.lang=="asm" then audit(far,false) end
                combinations=combinations+#f.order
                profile.set_enabled(true)
                print("PASS diagnostic recorder and live panel root coverage: "..f.lang)
            end
        end
        for _,name in ipairs(order) do
            print("OBSERVED diagnostic aggregate "..f.lang.." class="..name.." "..stats(aggregate[name]))
        end
        print("PASS diagnostic persistent-session workload: "..f.lang)
    end
    assert(combinations==28 and refreshes==840,"diagnostic coverage changed")
    print("OBSERVED diagnostic totals: adapters=5 exposed_sections="..combinations
        .." measured_refreshes="..refreshes.." fresh_buffers=15")
    print("PASS Tracker_HUD cross-adapter diagnostic baseline smoke")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL diagnostic baseline: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
