-- CH330 first tranche: extend the accepted CH317 source oracle to actual
-- expanded Register/Stack panel targets and decoded Recorder evidence.
-- Source-order inference only. No assembly, execution or external providers.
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
    local register_tree=require("tracker_hud.sections.low_level.register_tree")
    local stack_tree=require("tracker_hud.sections.low_level.stack_tree")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local inspect=require("tracker_hud.inspect_mode")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=52,visual_language={mode="plain"}}
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    local source={
        "bits 64",
        "mov ah, 0x3C",
        "mov rax, 0x123456789ABCDEF0",
        "inc rax",
        "mov rbx, 18446744073709551615",
        "mov rcx, 42",
        "push rcx",
        "pop rdx",
        "mov eax, esi",
        "mov rbp, 0x1000",
        "mov rdi, [rbp + 8]",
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
    local function reg(records,name)
        local found
        for _,r in ipairs(records) do
            if r.name==name then assert(not found,"duplicate register "..name);found=r end
        end
        return assert(found,"missing register "..name)
    end
    local function stack(records,kind,line)
        local found
        for _,r in ipairs(records) do
            if r.kind==kind and r.source_line==line then
                assert(not found,"duplicate stack fact");found=r
            end
        end
        return assert(found,"missing "..kind.." @"..line)
    end
    local function partial(r,mask,value)
        assert(r.resolved==false and r.value==nil and r.metadata.partial_value
            and r.metadata.partial_value.known_mask==mask
            and r.metadata.partial_value.known_value==value,
            "wrong partial state "..r.name)
    end
    local function known(r,value)
        assert(r.resolved==true and tostring(r.value)==value,
            "wrong known state "..r.name..": "..tostring(r.value))
    end
    local function truth(regs,before,entries,operands,line,carried)
        if line==2 then
            partial(reg(regs,"rax"),"0x000000000000FF00","0x0000000000003C00")
            assert(reg(before,"rax").source=="adapter" and reg(before,"rax").value==nil)
        elseif line==4 then
            known(reg(regs,"rax"),"1311768467463790321")
            known(reg(before,"rax"),"1311768467463790320")
        elseif line==5 then
            known(reg(regs,"rbx"),"18446744073709551615")
        elseif line>=7 then
            local push=stack(entries,"stack_push",7)
            known(push,carried)
            assert(push.stack_depth_before==0 and push.stack_depth_after==-8
                and push.stack_depth_delta==-8 and push.metadata.value_source_kind=="register"
                and push.metadata.value_source_text=="rcx")
            if line>=8 then
                local pop=stack(entries,"stack_pop",8)
                known(pop,carried)
                assert(pop.destination_register=="rdx" and pop.stack_depth_before==-8
                    and pop.stack_depth_after==0 and pop.stack_depth_delta==8)
                known(reg(regs,"rdx"),carried)
            end
            if line>=9 then
                partial(reg(regs,"rax"),"0xFFFFFFFF00000000","0x0000000000000000")
            end
            if line==11 then
                local operand
                for _,m in ipairs(operands) do
                    if m.source_line==11 then assert(not operand);operand=m end
                end
                assert(operand and operand.effective_address.status=="known"
                    and operand.effective_address.value=="4104"
                    and operand.metadata.execution_status=="not_observed")
                known(reg(regs,"rbx"),"18446744073709551615")
            end
        end
        for _,m in ipairs(operands) do assert(m.source_line<=line,"future operand") end
        for _,m in ipairs(entries) do
            if m.source_line then assert(m.source_line<=line,"future stack entry") end
        end
    end
    local positions=0
    local function check(line,carried)
        api.nvim_win_set_cursor(win,{line,0})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
        local ctx=assert(state.source_context)
        assert(not ctx.unavailable and ctx.cursor.line==line and state.source_bufnr==buf
            and state.source_winid==win and api.nvim_get_current_win()==win)
        truth(ctx.registers,ctx.registers_before_current_line,ctx.stack,
            ctx.source_memory_operands,line,carried)
        for _,id in ipairs({"registers","stack"}) do
            if not sections.is_expanded(id) then assert(sections.toggle(id)) end
        end
        for _,root in ipairs(register_tree.build(ctx.registers,ctx,{config=config})) do
            nodes.expand_tree(root)
        end
        for _,root in ipairs(stack_tree.build(ctx.stack,ctx)) do nodes.expand_tree(root) end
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
        local function panel_fact(m)
            local entry=assert(targets[m.id],"missing actual panel target "..m.id)
            assert(entry.target.source_line==m.source_line,"wrong panel source "..m.id)
            return entry.row
        end
        for _,name in ipairs({"rax","rbx","rcx","rdx","rbp","rdi"}) do
            local m=reg(ctx.registers,name)
            if m.source_line then
                assert(panel_fact(m):find(name,1,true),"wrong register row "..name)
            end
        end
        if line>=7 then
            local function detail(m,id,expected)
                local entry=assert(targets[m.id..":"..id],"missing expanded detail "..id)
                assert(entry.target.source_line==m.source_line and entry.row:find(expected,1,true),
                    "wrong actual stack detail "..id..": "..entry.row)
            end
            local push=stack(ctx.stack,"stack_push",7)
            panel_fact(push)
            detail(push,"value",carried)
            detail(push,"stack_depth","0 -> -8")
            if line>=8 then
                local pop=stack(ctx.stack,"stack_pop",8)
                panel_fact(pop)
                detail(pop,"value",carried)
                detail(pop,"stack_depth","-8 -> 0")
            end
        end
        local tick=api.nvim_buf_get_changedtick(buf)
        local s=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
            include_scope=true,include_low_level=true,include_rendered_text=true,
            panel_width=api.nvim_win_get_width(panelwin),inspect_mode=inspect.get_mode()})))))
        truth(group(s,"registers"),group(s,"registers_before_current_line"),group(s,"stack"),
            group(s,"source_memory_operands"),line,carried)
        local function parity(actual,recorded)
            assert(#actual==#recorded,"record count mismatch")
            for i,m in ipairs(actual) do
                local other=recorded[i]
                assert(m.id==other.id and m.value==other.value and m.resolved==other.resolved
                    and m.source_line==other.source_line
                    and vim.deep_equal((m.metadata or {}).partial_value,(other.metadata or {}).partial_value),
                    "live/recorded evidence drift "..tostring(m.id))
            end
        end
        parity(ctx.registers,group(s,"registers"))
        parity(ctx.registers_before_current_line,group(s,"registers_before_current_line"))
        parity(ctx.stack,group(s,"stack"))
        assert(vim.deep_equal(ctx.source_memory_operands,group(s,"source_memory_operands")))
        assert(s.source.buffer_id==buf and s.source.changedtick==tick and s.cursor.line==line
            and state.source_context==ctx and api.nvim_get_current_win()==win
            and api.nvim_buf_get_changedtick(buf)==tick
            and vim.deep_equal(rows,api.nvim_buf_get_lines(panelbuf,0,-1,false)))
        positions=positions+1
        print("OBSERVED ASM live register/stack line="..line.." carried="..carried
            .." registers="..#ctx.registers.." stack="..#ctx.stack
            .." operands="..#ctx.source_memory_operands.." panel=exact recorder=exact")
        return s.sections
    end
    local early=check(2,"42")
    for _,line in ipairs({4,5,7,8,9}) do check(line,"42") end
    local final=check(11,"42")
    assert(vim.deep_equal(check(2,"42"),early),"backward source evidence parity")
    api.nvim_buf_set_lines(buf,5,6,false,{"mov rcx, 43"})
    check(11,"43")
    api.nvim_buf_set_lines(buf,5,6,false,{source[6]})
    assert(vim.deep_equal(check(11,"42"),final),"restored source evidence parity")
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source))
    assert(positions==10)
    print("PASS Tracker_HUD ASM live register/stack diagnostic smoke: positions="..positions)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL ASM live register/stack diagnostic: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
