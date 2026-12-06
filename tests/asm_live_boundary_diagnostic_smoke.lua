-- CH330 second tranche: source-inferred boundary, Heap, warning and memory
-- evidence through actual panel targets and frozen Recorder v1.
-- This fixture is never assembled or executed.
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
    local warning_tree=require("tracker_hud.warning_tree")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local inspect=require("tracker_hud.inspect_mode")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=52,visual_language={mode="plain"}}
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    local source={
        "; platform=linux;",
        "bits 64",
        "mov rbp, 0x1000",
        "mov rax, [rbp + 8]",
        "mov [rbp + 16], rax",
        "lea rsi, [rel msg]",
        "mov rax, 1",
        "mov rdi, 1",
        "mov rsi, 4096",
        "mov rdx, 5",
        "syscall",
        "mov rax, 12",
        "mov rdi, r8",
        "syscall",
        "mov rax, 60",
        "mov rdi, 0",
        "syscall",
        "nop",
    }
    local buf=api.nvim_create_buf(false,false)
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype="asm"
    local win=api.nvim_get_current_win()
    vim.wo[win].foldenable=false
    vim.wo[win].scrolloff=0
    assert(vim.treesitter.get_parser(buf,"asm"):parse()[1])
    local function group(s,id)
        for _,g in ipairs(s.sections) do if g.id==id then return g.records end end
        error("missing group "..id)
    end
    local expected={
        {line=11,name="write",key="1",category="io",reads={rax="1",rdi="1",rsi="4096",rdx="5"}},
        {line=14,name="brk",key="12",category="heap",reads={rax="12"}},
        {line=17,name="exit",key="60",reads={rax="60",rdi="0"}},
    }
    local function boundary(b,e,resolved)
        assert(b.kind=="syscall" and b.source_line==e.line and b.name==e.name
            and tostring(b.effect_key)==e.key and b.known_effect
            and b.known_effect.name==e.name,"wrong boundary @"..e.line)
        if e.category then assert(b.category==e.category) end
        assert(b.metadata.boundary_reads_state=="before_instruction"
            and b.metadata.boundary_writes_state=="after_instruction")
        local reads={}
        for _,r in ipairs(b.reads or {}) do
            if r.register then reads[r.register]=r end
        end
        for name,value in pairs(e.reads) do
            local r=assert(reads[name],"missing boundary read "..name)
            assert(r.resolved==true and tostring(r.value)==value,
                "wrong boundary read "..e.line.." "..name.." "..tostring(r.value))
        end
        if e.line==14 then
            local r=assert(reads.rdi)
            -- Full-width unresolved register copies retain raw operand text.
            -- The certainty flag, not the presence of source text, determines
            -- whether a boundary read has a known value.
            if resolved then
                assert(r.resolved==true and tostring(r.value)=="4096",
                    "corrected brk argument did not resolve")
            else
                assert(r.resolved==false and r.value=="r8",
                    "brk argument must remain unresolved source text r8; resolved="
                        ..tostring(r.resolved).." value="..tostring(r.value))
            end
        end
        if e.line==17 then
            local k=b.known_effect
            assert(k.returns==false or k.no_return==true or k.does_not_return==true
                or k.terminates==true or type(k.terminates)=="string","exit lost no-return declaration")
            assert(#b.writes==0,"exit fabricated a return-register write")
        end
    end
    local function truth(events,heap,warnings,operands,line,resolved)
        local n=0
        for _,e in ipairs(expected) do if e.line<=line then n=n+1 end end
        -- The final NOP is explicitly declared by the x86-64 processor
        -- wait/hint event adapter. It is a source observation, not evidence
        -- of execution after the no-return syscall.
        local total=n+(line>=18 and 1 or 0)
        assert(#events==total,"unexpected event count @"..line
            .." expected="..total.." actual="..#events)
        for i=1,n do
            local event=events[i]
            local e=expected[i]
            assert(event.kind=="syscall_event" and event.source_line==e.line and event.name==e.name
                and event.id=="event:boundary:"..e.line..":"..i..":"..e.name)
            boundary(event.metadata.boundary_effect,e,resolved)
            assert(vim.deep_equal(event.metadata.reads,event.metadata.boundary_effect.reads))
        end
        if line>=18 then
            local nop=events[n+1]
            assert(nop.id=="event:instruction:18:1:nop" and nop.source_line==18
                and nop.kind=="processor_event" and nop.category=="processor_hint"
                and nop.name=="nop" and nop.role=="performs no operation"
                and nop.metadata.mnemonic=="nop" and nop.metadata.boundary_effect==nil
                and nop.metadata.instruction_event.kind=="processor_event"
                and nop.metadata.instruction_event.source_line==18,
                "wrong NOP source event")
        end
        assert(#heap==(line>=14 and 1 or 0),"unexpected heap count @"..line)
        if line>=14 then
            local m=heap[1]
            assert(m.id=="heap:14:brk" and m.name=="brk" and m.kind=="heap_boundary"
                and m.source_line==14 and m.result_register=="rax"
                and tostring(m.effect_key)=="12","wrong heap boundary evidence")
            boundary(m.metadata.boundary_effect,expected[2],resolved)
            assert(m.value==nil and m.metadata.allocation_success~="known"
                and m.metadata.ownership~="known","invented runtime heap result")
        end
        local relevant={}
        for _,w in ipairs(warnings) do
            if w.source_line then assert(w.source_line<=line,"future warning") end
            if (w.metadata or {}).rule_source=="boundary_effects" then
                relevant[#relevant+1]=w
            end
        end
        assert(#relevant==(line>=14 and not resolved and 1 or 0),
            "unexpected boundary warning count @"..line.." "..#relevant)
        if #relevant==1 then
            local w=relevant[1]
            assert(w.source_line==14 and w.category=="boundary" and w.severity=="state"
                and w.metadata.rule_check=="missing_required_reads"
                and w.metadata.register=="rdi" and w.metadata.argument_index==1
                and w.metadata.boundary_name=="brk"
                and w.metadata.resolved==false and w.metadata.value=="r8"
                and w.message:find("has no known value",1,true),"wrong warning evidence")
        end
        local mem={
            {line=4,access="read",value="4104"},
            {line=5,access="write",value="4112"},
            {line=6,access="address_only",reason="relative address basis unresolved"},
        }
        local count=0
        for _,e in ipairs(mem) do if e.line<=line then count=count+1 end end
        assert(#operands==count,"wrong memory operand count @"..line)
        for i,m in ipairs(operands) do
            local e=mem[i]
            assert(m.source_line==e.line and m.access==e.access
                and m.metadata.execution_status=="not_observed","wrong memory evidence")
            local a=m.effective_address
            if e.value then
                assert(a.status=="known" and a.value==e.value,"wrong inferred address")
            else
                assert(a.status=="unknown" and a.value==nil and a.reason==e.reason,
                    "fabricated relative machine address")
            end
        end
        return n,#relevant,total
    end
    local positions=0
    local warning_id
    local function check(line,resolved)
        api.nvim_win_set_cursor(win,{line,0})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
        local ctx=assert(state.source_context)
        assert(not ctx.unavailable and ctx.cursor.line==line and state.source_bufnr==buf
            and state.source_winid==win and api.nvim_get_current_win()==win)
        assert(ctx.targets.platform=="linux" and ctx.targets.abi=="linux_syscall")
        local n,nw,total=truth(ctx.events,ctx.heap,ctx.warnings,ctx.source_memory_operands,line,resolved)
        assert(#ctx.boundary_effects==n)
        for i,b in ipairs(ctx.boundary_effects) do boundary(b,expected[i],resolved) end
        if line==13 or line==14 then
            local rdi
            for _,r in ipairs(line==14 and ctx.registers_before_current_line or ctx.registers) do
                if r.name=="rdi" then assert(not rdi);rdi=r end
            end
            assert(rdi and rdi.source_line==13
                and rdi.resolved==resolved
                and rdi.value==(resolved and "4096" or "r8"),
                "pre-boundary register certainty/source mismatch")
        end
        for _,id in ipairs({"events","heap","warnings"}) do
            if not sections.is_expanded(id) then assert(sections.toggle(id)) end
        end
        for _,root in ipairs(event_tree.build(ctx.events)) do nodes.expand_tree(root) end
        for _,root in ipairs(heap_tree.build_tree(ctx.heap).children) do nodes.expand_tree(root) end
        for _,root in ipairs(warning_tree.build(ctx.warnings)) do nodes.expand_tree(root) end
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
            if target then targets[target.id]={target=target,row=rows[i]} end
        end
        local function panel_fact(m,fragment)
            local entry=assert(targets[m.id],"missing panel target "..tostring(m.id))
            assert(entry.target.source_line==m.source_line and entry.row:find(fragment,1,true),
                "wrong panel row "..entry.row)
        end
        for _,event in ipairs(ctx.events) do panel_fact(event,event.name) end
        for _,m in ipairs(ctx.heap) do panel_fact(m,"brk") end
        for _,w in ipairs(ctx.warnings) do
            if (w.metadata or {}).rule_source=="boundary_effects" then
                panel_fact(w,"brk argument")
                warning_id=w.id
            end
        end
        for i,e in ipairs(expected) do
            local id="event:boundary:"..e.line..":"..i..":"..e.name
            if e.line>line then assert(not targets[id],"future panel event") end
        end
        if line<18 then
            assert(not targets["event:instruction:18:1:nop"],"future NOP panel target")
        end
        if nw==0 and warning_id then
            assert(not targets[warning_id],"stale unresolved-argument panel target")
        end
        local panel_text=table.concat(rows," ")
        if line>=11 then
            assert(panel_text:find("read syscall number: rax = 1",1,true)
                and panel_text:find("rdx = 5",1,true),"write read details missing")
        end
        if line>=14 then
            assert(panel_text:find("read syscall number: rax = 12",1,true)
                and panel_text:find(resolved and "rdi = 4096" or "rdi = <unknown>",1,true),
                "brk input detail missing")
            assert(panel_text:find("result register: rax",1,true),"heap result register missing")
        else assert(not targets["heap:14:brk"],"future heap target") end
        if line>=17 then
            assert(panel_text:find("boundary result:",1,true),"no-return detail missing")
        end
        local tick=api.nvim_buf_get_changedtick(buf)
        local s=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
            include_scope=true,include_low_level=true,include_rendered_text=true,
            panel_width=api.nvim_win_get_width(panelwin),inspect_mode=inspect.get_mode()})))))
        truth(group(s,"events"),group(s,"heap"),group(s,"warnings"),
            group(s,"source_memory_operands"),line,resolved)
        for _,id in ipairs({"events","heap","warnings","source_memory_operands"}) do
            assert(vim.deep_equal(ctx[id],group(s,id)),"live/recorded drift "..id)
        end
        assert(s.source.buffer_id==buf and s.source.changedtick==tick and s.cursor.line==line
            and state.source_context==ctx and api.nvim_get_current_win()==win
            and api.nvim_buf_get_changedtick(buf)==tick
            and vim.deep_equal(rows,api.nvim_buf_get_lines(panelbuf,0,-1,false)))
        positions=positions+1
        if line>=14 then
            local arg
            for _,r in ipairs(ctx.boundary_effects[2].reads) do
                if r.register=="rdi" then arg=r end
            end
            assert(arg)
            print("OBSERVED ASM brk input line="..line.." resolved="..tostring(arg.resolved)
                .." source_value="..tostring(arg.value))
        end
        print("OBSERVED ASM boundary line="..line.." resolved_arg="..tostring(resolved)
            .." events="..total.." boundaries="..n.." heap="..#ctx.heap.." boundary_warnings="..nw
            .." operands="..#ctx.source_memory_operands.." panel=exact recorder=exact")
        return s.sections
    end
    local early=check(3,false)
    for _,line in ipairs({4,5,6,10,11,13,14,17}) do check(line,false) end
    local final=check(18,false)
    assert(vim.deep_equal(check(3,false),early),"backward parity")
    api.nvim_buf_set_lines(buf,12,13,false,{"mov rdi, 4096"})
    check(18,true)
    api.nvim_buf_set_lines(buf,12,13,false,{source[13]})
    assert(vim.deep_equal(check(18,false),final),"restored boundary evidence parity")
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source))
    assert(positions==13)
    print("PASS Tracker_HUD ASM live boundary diagnostic smoke: positions="..positions)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL ASM live boundary diagnostic: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
